import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

import "../config" as Config
import "externallink.js" as ExtLink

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

    // The keys, the history of sent lines, the shortcodes and the length limit
    // are shared with the classic layout (ChatInput). Several ChatBoxes of the
    // same chat channel (e.g. the lobby compact/wide + GameWait) can bind THE
    // SAME array to historyStore and thereby share the history.
    property alias historyStore: chatInput.historyStore
    readonly property alias emote: chatInput.emote
    property ChatInput _chatInput: ChatInput {
        id: chatInput
        input: inputField
        nickList: root.nickList
        historyEdit: root.msgText
    }
    // The link under the point that was right-clicked last (for the context menu).
    property string _menuLink: ""

    function _send() {
        var line = chatInput.take()
        if (line !== "")
            root.sendRequested(line)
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
            onLinkActivated: (link) => ExtLink.open(link)
            onContextMenuRequested: (link) => { root._menuLink = link; ctxMenu.popup() }
        }

        // ── The emoji picker inline (above the input line) ──
        EmojiPicker {
            Layout.fillWidth: true
            Layout.preferredHeight: root.pickerInlineHeight
            visible: root.showEmojiPicker && !root.emojiPickerAsPopup
            onPicked: (emoji) => {
                chatInput.insert(emoji)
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
                Keys.onPressed: (event) => chatInput.handleKey(event)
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
                chatInput.insert(emoji)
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
            onTriggered: ExtLink.open(root._menuLink)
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
