import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

import "../config" as Config

// A common chat box for ALL chats (lobby compact/wide, game wait,
// the game chat overlay, the docked in-game chat):
//   • a message list (rich text lines) with auto-scroll logic
//     (it pauses when scrolling up, the position is kept on new lines,
//     after 15 s of inactivity it goes back to the end)
//   • an emoji picker – inline above the input line or as a popup above
//     the box (a lack of room, e.g. the docked in-game chat)
//   • an input line with an emoji toggle and a send button
//   • a chat history (arrow up/down, at most 50, as in the Qt widgets client)
//   • Tab nickname completion with iteration (Config.StaticData.nickComplete)
Item {
    id: root

    // ── API ──────────────────────────────────────────────────────────────
    // The handler whose chat history is shown: GameTable or Lobby (chatLog,
    // chatLine(i) and the line signals chatLineAppended / chatLinesRemoved /
    // chatLineChanged / chatReset). The document is kept line by line
    // (linedocument.js): a new message is appended, the oldest ones are
    // removed, a changed line (globe symbol, translation) is replaced.
    property var chatSource: null
    // The nicknames for the Tab completion.
    property var nickList: []
    // The chat translator of the corresponding handler (Lobby.chatTranslator or
    // GameTable.chatTranslator). Taps on the globe symbol are routed here;
    // null = no translation (then the symbols do not appear at all).
    property var chatTranslator: null
    property bool inputEnabled: true
    property string placeholder: qsTr("Message …")
    property int messageFontSize: 14
    // The emoji picker as a popup ABOVE the box instead of inline above the input line.
    property bool emojiPickerAsPopup: false
    property int pickerInlineHeight: 150
    property int inputHeight: 36
    property bool showEmojiPicker: false

    // ── Colour tokens (overridable) ─────────────────────────────────────────
    // The default = the global palette, so that the lobby/game wait keep following the
    // light/dark mode. At the table they are overridden with the colours of the table theme
    // (StyleProvider.chatLog*) – there only the theme counts.
    property color colText:          Config.StaticData.palette.secondary.col100
    property color colTextSecondary: Config.StaticData.palette.secondary.col200
    property color colTextMuted:     Config.StaticData.palette.secondary.col400
    property color colBorder:        Config.StaticData.palette.secondary.col500
    property color colSurface:       Config.StaticData.palette.secondary.col600
    property color colBackground:    Config.StaticData.palette.secondary.col700
    property color colAccent:        Config.Theme.colorAccent
    // Text ON the accent (highlighted text). It has to go along with the accent:
    // if that is dark with a light table theme, the selection needs light
    // text instead of the dark text of the gold variant.
    property color colAccentText:    "#101010"
    // The send symbol (green). At the table from the table theme, otherwise the app mode.
    property color colSend:          Config.Theme.colorChatSend

    signal sendRequested(string text)

    function closeEmojiPicker() { showEmojiPicker = false }
    function scrollToEnd() { history.scrollToEnd() }

    // Opens a link in the external browser. NOT Qt.openUrlExternally directly:
    // in the AppImage/bundle QDesktopServices inherits the bundled LD_LIBRARY_PATH/
    // LD_PRELOAD → xdg-open crashes and nothing opens. LobbyHandler.openExternalUrl
    // starts the host tools (xdg-open/gio/kde-open) with a cleaned environment –
    // exactly like the footer (LobbyStatsBar). Qt.openUrlExternally only as a fallback.
    function _openLink(link) {
        if (!link || link === "")
            return
        var opened = false
        if (typeof Lobby !== "undefined" && Lobby)
            opened = Lobby.openExternalUrl(link)
        if (!opened)
            opened = Qt.openUrlExternally(link)
        if (!opened)
            console.warn("ChatBox: konnte URL nicht öffnen:", link)
    }

    // The message history (scrolling, translate hover, links) is the shared
    // ChatHistory below; the translate hover is reachable as translateHover.
    readonly property var translateHover: history.translateHover
    readonly property Item msgText: history.textEdit


    implicitWidth: 200
    implicitHeight: 160

    // Free space on the right for the vertical scrollbar, so that it never
    // overlaps the content (in the overlay style scrollbars otherwise lie above the text).
    readonly property int scrollGutter: 14

    // When the inline picker unfolds, the list shrinks – scroll to the
    // end, so that the last messages stay visible.
    onShowEmojiPickerChanged: {
        if (showEmojiPicker && !emojiPickerAsPopup)
            Qt.callLater(history.scrollToEnd)
    }

    // ── History + Tab completion ─────────────────────────────────────────
    // The history storage (sent messages, at most 50). The default: an array of
    // its own per instance. Several ChatBoxes of the same chat channel (e.g.
    // the lobby compact/wide + GameWait) can bind THE SAME array here and
    // thereby share the history – the navigation index stays local.
    property var historyStore: []
    property int _historyIndex: 0
    property var _nickState: ({ counter: 0, base: "", matches: [] })
    // The link under the point that was right-clicked last (for the context menu).
    property string _menuLink: ""

    function _showHistory(idx) {
        if (idx > 0 && idx <= historyStore.length)
            inputField.text = historyStore[historyStore.length - idx]
        else
            inputField.text = ""
        inputField.cursorPosition = inputField.text.length
    }

    // The server checks VALIDATE_STRING_SIZE(chattext, 1, MAX_CHAT_TEXT_SIZE=128)
    // and cuts the connection if it is too long. Like the widgets client
    // (ChatTools::checkInputLength) we therefore limit the input to 128
    // UTF-8 bytes – NOT to a fixed number of characters, since umlauts (2 bytes) and
    // emojis (4 bytes) occupy more than one byte. That way only as much can be
    // entered as may really be sent.
    readonly property int maxChatBytes: 128

    // The UTF-8 byte length of a string (JS strings are UTF-16). Surrogate pairs
    // (emojis) count as 4 bytes and are skipped as a unit via i++.
    function _utf8ByteLen(str) {
        var n = 0
        for (var i = 0; i < str.length; ++i) {
            var c = str.charCodeAt(i)
            if (c < 0x80) n += 1
            else if (c < 0x800) n += 2
            else if (c >= 0xD800 && c <= 0xDBFF) { n += 4; ++i }
            else n += 3
        }
        return n
    }

    // Truncates the input character by character until it fits into the server byte limit.
    // It runs on EVERY text change (on pasting/an emoji as well), so that oversized
    // text does not even stay there. Surrogate pairs are removed as a whole,
    // so that no half emoji is left behind.
    function _clampChatInput() {
        var s = inputField.text
        if (_utf8ByteLen(s) <= maxChatBytes)
            return
        while (s.length > 0 && _utf8ByteLen(s) > maxChatBytes) {
            var last = s.charCodeAt(s.length - 1)
            var drop = (last >= 0xDC00 && last <= 0xDFFF) ? 2 : 1
            s = s.slice(0, s.length - drop)
        }
        var pos = s.length
        inputField.text = s
        inputField.cursorPosition = pos
    }

    // ── Shortcode auto-completion (":smi…" → 😄) – shared with the classic
    // layout (EmoteCompleter); the suggestion list is drawn below.
    property EmoteCompleter emote: EmoteCompleter { input: inputField }

    function _send() {
        // Android keyboards keep the word being typed as uncommitted preedit text
        // that is not part of inputField.text yet. The send button takes no
        // focus, so nothing commits it – without this the last word was lost.
        Qt.inputMethod.commit()
        var t = inputField.text.trim()
        if (t === "")
            return
        historyStore.push(inputField.text)
        if (historyStore.length > 50)
            historyStore.shift()
        _historyIndex = 0
        root.sendRequested(t)
        inputField.text = ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 4

        // ── The message history (components/ChatHistory.qml, shared with the
        // classic layout): ONE contiguous rich text document with the
        // auto-scroll, translate hover and link logic.
        ChatHistory {
            id: history
            Layout.fillWidth: true
            Layout.fillHeight: true
            chatSource: root.chatSource
            chatTranslator: root.chatTranslator
            scrollGutter: root.scrollGutter
            textEdit.color: root.colText
            textEdit.selectionColor: root.colAccent
            textEdit.selectedTextColor: root.colAccentText
            textEdit.font.family: Config.StaticData.loadedFont.font.family
            textEdit.font.pixelSize: root.messageFontSize
            onLinkActivated: (link) => root._openLink(link)
            onContextMenuRequested: (link) => { root._menuLink = link; ctxMenu.popup() }
        }

        // ── The emoji picker inline (above the input line) ──
        EmojiPicker {
            Layout.fillWidth: true
            Layout.preferredHeight: root.pickerInlineHeight
            visible: root.showEmojiPicker && !root.emojiPickerAsPopup
            onPicked: (emoji) => {
                inputField.insert(inputField.cursorPosition, emoji)
                inputField.forceActiveFocus()
                root.showEmojiPicker = false
            }
        }

        // ── Eingabezeile: Emoji-Toggle · Eingabefeld · Senden ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Button {
                Layout.preferredWidth: root.inputHeight
                Layout.preferredHeight: root.inputHeight
                // No click focus: the focus has to stay in the input field,
                // otherwise Enter no longer sends after folding it in/out.
                focusPolicy: Qt.NoFocus
                onClicked: root.showEmojiPicker = !root.showEmojiPicker
                // A square box like the input field next to it (the same fill,
                // the same border, the same radius): the emoji is a coloured
                // glyph without a border of its own and would otherwise be lost in the
                // background on light table themes. The resting state stands out via its own
                // surface; unfolded/hovered the box becomes stronger.
                background: Rectangle {
                    radius: 6
                    color: Config.Theme.withAlpha(root.colSurface,
                                                  root.showEmojiPicker ? 0.95
                                                  : (emojiHover.hovered ? 0.8 : 0.6))
                    border.width: 1
                    border.color: root.showEmojiPicker || emojiHover.hovered
                                  ? root.colTextSecondary
                                  : Config.Theme.withAlpha(root.colTextMuted, 0.6)
                }
                HoverHandler { id: emojiHover; cursorShape: Qt.PointingHandCursor }
                contentItem: Text {
                    text: "🙂"
                    font.family: Config.StaticData.emojiFamily
                    font.pixelSize: Math.round(root.inputHeight * 0.55)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            TextField {
                id: inputField
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: root.inputHeight
                enabled: root.inputEnabled
                placeholderText: root.placeholder
                font.family: Config.StaticData.loadedFont.font.family
                font.pixelSize: root.messageFontSize + 1
                color: root.colText
                placeholderTextColor: root.colTextMuted
                background: Rectangle {
                    radius: 6
                    color: Config.Theme.withAlpha(root.colSurface, 0.6)
                    border.color: inputField.activeFocus
                        ? root.colTextSecondary
                        : Config.Theme.withAlpha(root.colTextMuted, 0.6)
                    border.width: 1
                }
                onAccepted: root._send()
                // The limitation to the server byte limit – it fires on
                // pasting and an emoji insert as well (not only on keyboard input).
                // Afterwards update the shortcode suggestions.
                onTextChanged: {
                    root._clampChatInput()
                    root.emote.update()
                }
                // A cursor movement (arrow left/right, a click) can change the token
                // under the cursor → recompute the suggestions.
                onCursorPositionChanged: root.emote.update()
                // If the user types: reset the history navigation + the Tab iteration.
                onTextEdited: {
                    root._historyIndex = 0
                    root._nickState.counter = 0
                    root.emote.resume()
                }
                // An open shortcode popup: up/down = the selection, Tab/Enter =
                // accept, Esc = hide. Otherwise: Tab = nickname
                // completion (it iterates on a repeated Tab), up/down = the history.
                Keys.onPressed: (event) => {
                    // The history never has the focus (activeFocusOnPress: false),
                    // so it would not get a Ctrl+C. If nothing is selected in the input field
                    // itself but something is in the history, Ctrl+C copies the
                    // history selection (otherwise it would do nothing here anyway).
                    if (event.key === Qt.Key_C
                            && (event.modifiers & Qt.ControlModifier)
                            && inputField.selectedText.length === 0
                            && msgText.selectedText.length > 0) {
                        event.accepted = true
                        msgText.copy()
                        return
                    }
                    if (emoteSuggestBox.visible && root.emote.handleKey(event))
                        return
                    if (event.key === Qt.Key_Tab) {
                        event.accepted = true
                        var t = Config.StaticData.nickComplete(root._nickState,
                                                               inputField.text, root.nickList)
                        if (t !== null) {
                            inputField.text = t
                            inputField.cursorPosition = t.length
                        }
                    } else if (event.key === Qt.Key_Up) {
                        event.accepted = true
                        // A token at the end of the history entry that happens to match
                        // should not open the shortcode popup.
                        root.emote.suppress()
                        if (root._historyIndex + 1 <= root.historyStore.length)
                            root._historyIndex++
                        root._showHistory(root._historyIndex)
                    } else if (event.key === Qt.Key_Down) {
                        event.accepted = true
                        root.emote.suppress()
                        if (root._historyIndex - 1 >= 0)
                            root._historyIndex--
                        root._showHistory(root._historyIndex)
                    }
                }
                // A right click → the edit menu (cut/copy/paste/
                // select all). Qt Quick Controls TextFields have no
                // context menu of their own; a passive TapHandler does not disturb the input.
                // Qt ignores acceptedButtons for finger touches: without the device
                // filter the first tap on Android opened this menu (it takes the
                // focus) instead of the keyboard.
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onTapped: editMenu.popup()
                }
            }

            Button {
                Layout.preferredWidth: root.inputHeight
                Layout.preferredHeight: root.inputHeight
                // displayText includes the uncommitted preedit word (Android keyboards),
                // so a single, still underlined word can be sent as well.
                enabled: root.inputEnabled && inputField.displayText.trim().length > 0
                // No click focus: after sending with the mouse the cursor stays
                // in the input field, the next message goes out directly with Enter.
                focusPolicy: Qt.NoFocus
                onClicked: root._send()
                background: Item {}
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                contentItem: Image {
                    anchors.centerIn: parent
                    width: 18; height: 18
                    source: "../resources/send.svg"
                    sourceSize: Qt.size(36, 36)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    antialiasing: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.colSend
                    }
                }
            }
        }
    }

    // ── The emoji picker as a popup above the box (outside the layout) ──
    // Flush with the VISIBLE chat frame, not with the ChatBox: at the table
    // the ChatBox sits with a margin in its dock rectangle – without this compensation
    // the picker looks narrower than the chat box and sits slightly offset.
    Rectangle {
        visible: root.showEmojiPicker && root.emojiPickerAsPopup
        y: -height - 10
        x: root.parent ? -root.x : 0
        width: root.parent ? root.parent.width : root.width
        height: 156
        radius: 10
        z: 50
        color: Config.Theme.withAlpha(root.colBackground, 0.7)
        border.color: root.colBorder
        border.width: 1

        EmojiPicker {
            anchors.fill: parent
            anchors.margins: 3
            // The background/border come from the popup wrapper.
            color: "transparent"
            border.width: 0
            onPicked: (emoji) => {
                inputField.insert(inputField.cursorPosition, emoji)
                inputField.forceActiveFocus()
                root.showEmojiPicker = false
            }
        }
    }

    // ── The shortcode suggestion list (above the input line, outside the
    // layout – like the emoji picker popup). Prefix matches stand before
    // substring matches; the selection is made by mouse or up/down + Tab/Enter.
    Rectangle {
        id: emoteSuggestBox
        visible: inputField.activeFocus && root.emote.active
        width: root.width
        height: Math.min(root.emote.matches.length, 6) * 26 + 8
        y: root.height - root.inputHeight - height - 8
        z: 60
        radius: 8
        color: Config.Theme.withAlpha(root.colBackground, 0.95)
        border.color: root.colBorder
        border.width: 1

        ListView {
            id: emoteSuggestList
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            model: root.emote.matches
            currentIndex: root.emote.index
            // Keep the selection in the visible area during keyboard navigation.
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                width: emoteSuggestList.width
                height: 26
                radius: 5
                color: index === root.emote.index ? root.colSurface : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 8
                    Text {
                        text: modelData.emoji
                        font.family: Config.StaticData.emojiFamily
                        font.pixelSize: 15
                    }
                    Text {
                        Layout.fillWidth: true
                        text: ":" + modelData.code + ":"
                        elide: Text.ElideRight
                        color: index === root.emote.index
                               ? root.colText : root.colTextSecondary
                        font.family: Config.StaticData.loadedFont.font.family
                        font.pixelSize: 13
                    }
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (hovered) root.emote.index = index
                }
                // A TapHandler instead of a MouseArea: it does not take the
                // focus away from the input field.
                TapHandler {
                    onTapped: {
                        root.emote.index = index
                        root.emote.accept()
                        inputField.forceActiveFocus()
                    }
                }
            }
        }
    }

    // ── The right click context menu for the message history ──
    // It works directly on the one msgText document (copy / select all).
    // A uniformly styled entry (it follows the colour tokens of the box).
    component CtxItem: MenuItem {
        height: visible ? implicitHeight : 0
        contentItem: Text {
            text: parent.text
            color: parent.enabled
                   ? (parent.highlighted ? root.colAccent : root.colText)
                   : root.colTextMuted
            font.family: Config.StaticData.loadedFont.font.family
            font.pixelSize: 13
            verticalAlignment: Text.AlignVCenter
            leftPadding: 8
        }
        background: Rectangle {
            color: parent.highlighted ? root.colSurface : "transparent"
        }
    }

    Menu {
        id: ctxMenu
        background: Rectangle {
            implicitWidth: 160
            color: root.colBackground
            border.width: 1
            border.color: root.colBorder
            radius: 6
        }

        CtxItem {
            text: qsTr("Open link")
            visible: root._menuLink !== ""
            onTriggered: root._openLink(root._menuLink)
        }
        CtxItem {
            text: qsTr("Copy link")
            visible: root._menuLink !== ""
            onTriggered: root._copyToClipboard(root._menuLink)
        }
        CtxItem {
            text: qsTr("Copy")
            enabled: msgText.selectedText.length > 0
            onTriggered: msgText.copy()
        }
        CtxItem {
            text: qsTr("Select all")
            onTriggered: msgText.selectAll()
        }
    }

    // Copies arbitrary text into the clipboard. QML has no direct
    // clipboard API – an invisible TextEdit (selectAll + copy) is the
    // usual way.
    function _copyToClipboard(text) {
        clipHelper.text = text
        clipHelper.selectAll()
        clipHelper.copy()
        clipHelper.text = ""
    }
    TextEdit { id: clipHelper; visible: false }

    // ── The edit menu for the input field (right click) ──
    Menu {
        id: editMenu
        background: Rectangle {
            implicitWidth: 160
            color: root.colBackground
            border.width: 1
            border.color: root.colBorder
            radius: 6
        }

        CtxItem {
            text: qsTr("Cut")
            enabled: !inputField.readOnly && inputField.selectedText.length > 0
            onTriggered: inputField.cut()
        }
        CtxItem {
            text: qsTr("Copy")
            enabled: inputField.selectedText.length > 0
            onTriggered: inputField.copy()
        }
        CtxItem {
            text: qsTr("Paste")
            enabled: !inputField.readOnly && inputField.canPaste
            onTriggered: inputField.paste()
        }
        CtxItem {
            text: qsTr("Select all")
            enabled: inputField.length > 0
            onTriggered: inputField.selectAll()
        }
    }
}
