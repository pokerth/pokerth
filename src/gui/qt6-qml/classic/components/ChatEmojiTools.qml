import QtQuick
import QtQuick.Controls.Fusion

import "qrc:/components" as Shared
import "qrc:/config" as Config
import "../widgets"
import "classic.js" as C

// ChatTools' emoji action and shortcode completer for a classic chat line:
// the 🙂 button at the right end of the input, the emoji picker popup
// (EmojiPicker: 10 columns of 46 px buttons, at most 5 rows) and the
// QCompleter-like suggestion list for ":smi…" shortcodes. The logic and the
// emoji list are the modern client's (EmoteCompleter, EmojiCatalog).
//
// Also the chat line keys of ChatTools / the chat dialogs: Tab = nickname
// completion (repeated Tab iterates), Up/Down = the input history - as the
// modern ChatBox, with the same completion (Config.StaticData.nickComplete).
//
// Put it into the input field, let the field forward its keys and report
// what it sent:
//   Keys.onPressed: (event) => tools.handleKey(event)
//   onAccepted: { ...; tools.sent(text); text = "" }
Item {
    id: tools

    // the input line (TextField); the tools sit at its right end
    required property Item input
    // the scale the input is laid out at (the classic table: see ChatLog)
    property real renderScale: 1
    // ChatTools::setupEmojiPickerAction: 22 px icons, 33 px apart in QLineEdit
    readonly property real iconPx: 22 * renderScale
    // EmojiPicker::emojiPixmap scales the drawn glyph itself to the target
    // size; the glyphs of the bundled font fill about 0.92 of the font size
    function glyphFontPx(px) { return Math.round(px / 0.92) }
    property bool enabled: true
    // nicknames for the Tab completion
    property var nickList: []
    // the game table: the 🎉 reaction action left of the emoji action
    // (gameTableImpl: myReactionAction, EmojiPicker::createReactionPicker)
    property bool reactions: false
    signal reactionPicked(string emoji)
    // room the actions take at the right end of the input (its rightPadding)
    readonly property real actionsWidth: (reactions ? 2 : 1) * width + 3 * renderScale
    // sent lines, newest last (shared with the modern lobby chat where given)
    property var historyStore: []
    property int historyIndex: 0
    property var nickState: ({ counter: 0, base: "", matches: [] })

    readonly property var emote: Shared.EmoteCompleter { input: tools.input }
    // the chat's history display (its TextEdit): it never takes the focus
    // (ChatHistory), so Ctrl+C in the input copies its selection (ChatBox)
    property Item historyEdit: null

    function handleKey(event) {
        if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)
                && input.selectedText.length === 0
                && historyEdit && historyEdit.selectedText.length > 0) {
            event.accepted = true
            historyEdit.copy()
            return
        }
        if (emote.handleKey(event))
            return
        if (event.key === Qt.Key_Tab) {
            event.accepted = true
            var t = Config.StaticData.nickComplete(nickState, input.text, nickList)
            if (t !== null) {
                input.text = t
                input.cursorPosition = t.length
            }
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            event.accepted = true
            // a token at the end of a history line must not open the shortcodes
            emote.suppress()
            if (event.key === Qt.Key_Up) {
                if (historyIndex + 1 <= historyStore.length) historyIndex++
            } else if (historyIndex - 1 >= 0) {
                historyIndex--
            }
            input.text = (historyIndex > 0 && historyIndex <= historyStore.length)
                       ? historyStore[historyStore.length - historyIndex] : ""
            input.cursorPosition = input.text.length
        }
    }
    function sent(text) {
        if (String(text).trim() === "") return
        historyStore.push(text)
        if (historyStore.length > 50) historyStore.shift()
        historyIndex = 0
    }

    anchors.right: parent.right; anchors.rightMargin: 3 * renderScale
    anchors.verticalCenter: parent.verticalCenter
    width: 33 * renderScale; height: iconPx + 4 * renderScale

    Connections {
        target: tools.input
        function onTextChanged() { tools.emote.update() }
        function onCursorPositionChanged() { tools.emote.update() }
        function onTextEdited() {
            tools.historyIndex = 0
            tools.nickState.counter = 0
            tools.emote.resume()
        }
    }

    // the emoji action (QLineEdit::TrailingPosition)
    Text {
        anchors.centerIn: parent
        text: "🙂"
        font.family: Config.StaticData.emojiFamily
        font.pixelSize: tools.glyphFontPx(tools.iconPx)
        opacity: tools.enabled ? 1 : 0.4
    }
    MouseArea {
        anchors.fill: parent
        enabled: tools.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: picker.opened ? picker.close() : picker.open()
    }

    // the reaction action (QLineEdit::TrailingPosition, added after the emoji one)
    Item {
        visible: tools.reactions
        x: -tools.width; width: tools.width; height: tools.height
        Text {
            anchors.centerIn: parent
            text: "🎉"
            font.family: Config.StaticData.emojiFamily
            font.pixelSize: tools.glyphFontPx(tools.iconPx)
            opacity: tools.enabled ? 1 : 0.4
        }
        MouseArea {
            anchors.fill: parent
            enabled: tools.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: reactionPicker.opened ? reactionPicker.close() : reactionPicker.open()
        }
    }

    // ---- the reaction picker: 90 reactions on three pages of 30, 6 columns,
    // a pager (‹ icon n/3 ›) in the header; starts at the page used last
    Popup {
        id: reactionPicker
        readonly property int cell: 48
        readonly property int columns: 6
        readonly property var pages: Config.ReactionCatalog.pages
        property int page: 0
        function setPage(p) {
            page = ((p % pages.length) + pages.length) % pages.length
            SettingsManager.writeConfigInt("ReactionPickerPage", page)
        }
        onAboutToShow: page = Math.max(0, Math.min(pages.length - 1, SettingsManager.readConfigInt("ReactionPickerPage")))
        width: columns * cell + 24 + 8
        height: 5 * cell + 12 + 30 + 8
        x: tools.width - width
        y: -height - tools.y - 2
        margins: 0
        padding: 4
        modal: false
        focus: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        background: Rectangle { color: palette.window; border.color: palette.mid }
        contentItem: Column {
            spacing: 4
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                height: 22; spacing: 6
                component PagerButton: Item {
                    property string glyph
                    signal clicked()
                    width: 22; height: 22
                    Rectangle { anchors.fill: parent; radius: 2; visible: pma.containsMouse
                                color: pma.pressed ? palette.mid : palette.button; border.color: palette.mid }
                    Text { anchors.centerIn: parent; text: parent.glyph; color: palette.buttonText; font.pixelSize: 14 }
                    MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: parent.clicked() }
                }
                PagerButton { glyph: "‹"; onClicked: reactionPicker.setPage(reactionPicker.page - 1) }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Config.ReactionCatalog.pageIcons[reactionPicker.page] || ""
                    font.family: Config.StaticData.emojiFamily
                    font.pixelSize: tools.glyphFontPx(16)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (reactionPicker.page + 1) + "/" + reactionPicker.pages.length
                    color: palette.windowText
                    font.family: C.fontFamily; font.pixelSize: C.fontPx
                }
                PagerButton { glyph: "›"; onClicked: reactionPicker.setPage(reactionPicker.page + 1) }
            }
            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                columns: reactionPicker.columns
                Repeater {
                    model: reactionPicker.pages[reactionPicker.page] || []
                    delegate: Item {
                        required property var modelData
                        width: reactionPicker.cell; height: reactionPicker.cell
                        Rectangle {
                            anchors.centerIn: parent
                            width: 46; height: 46; radius: 2
                            visible: rma.containsMouse
                            color: rma.pressed ? palette.mid : palette.button
                            border.color: palette.mid
                        }
                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            font.family: Config.StaticData.emojiFamily
                            font.pixelSize: tools.glyphFontPx(32)
                        }
                        MouseArea {
                            id: rma
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { reactionPicker.close(); tools.reactionPicked(modelData) }
                        }
                    }
                }
            }
        }
    }

    // ---- EmojiPicker (Qt::Popup below the input, above if there is no room)
    Popup {
        id: picker
        readonly property int cell: 48
        readonly property int columns: 10
        readonly property int rows: Math.ceil(Config.EmojiCatalog.chatEmojis.length / columns)
        width: columns * cell + 24 + 8
        height: Math.min(rows * cell + 12, 5 * cell + 12) + 8
        // right-aligned to the input, above it
        x: tools.width - width
        y: -height - tools.y - 2
        margins: 0
        padding: 4
        modal: false
        focus: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        background: Rectangle { color: palette.window; border.color: palette.mid }
        contentItem: GridView {
            id: grid
            clip: true
            cellWidth: picker.cell; cellHeight: picker.cell
            model: Config.EmojiCatalog.chatEmojis
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: WScrollBar { policy: grid.contentHeight > grid.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
            delegate: Item {
                required property var modelData
                width: picker.cell; height: picker.cell
                // QToolButton with autoRaise: a frame only under the mouse
                Rectangle {
                    anchors.centerIn: parent
                    width: 46; height: 46; radius: 2
                    visible: hover.hovered
                    color: hover.pressed ? palette.mid : palette.button
                    border.color: palette.mid
                }
                Text {
                    anchors.centerIn: parent
                    text: modelData
                    font.family: Config.StaticData.emojiFamily
                    font.pixelSize: tools.glyphFontPx(32)
                }
                MouseArea {
                    id: hover
                    readonly property bool hovered: containsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        tools.input.insert(tools.input.cursorPosition, modelData)
                        picker.close()
                        tools.input.forceActiveFocus()
                    }
                }
            }
        }
    }

    // ---- QCompleter popup (UnfilteredPopupCompletion, 8 visible rows)
    Popup {
        id: suggest
        readonly property int rowH: Math.round(22 * tools.renderScale)
        visible: tools.input.activeFocus && tools.emote.active
        width: tools.input.width
        height: Math.min(tools.emote.matches.length, 8) * rowH + 2
        x: -tools.x
        y: -height - tools.y
        margins: 0
        padding: 1
        modal: false
        focus: false
        closePolicy: Popup.NoAutoClose
        background: Rectangle { color: palette.base; border.color: palette.dark }
        contentItem: ListView {
            id: list
            clip: true
            model: tools.emote.matches
            currentIndex: tools.emote.index
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: WScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width; height: suggest.rowH
                readonly property bool current: index === tools.emote.index
                color: current ? palette.highlight : "transparent"
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 4; spacing: 6
                    Text {
                        text: modelData.emoji
                        font.family: Config.StaticData.emojiFamily
                        font.pixelSize: Math.round(tools.glyphFontPx(16) * tools.renderScale)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ":" + modelData.code + ":"
                        color: current ? palette.highlightedText : palette.text
                        font: tools.input.font
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: tools.emote.index = index
                    onClicked: { tools.emote.accept(index); tools.input.forceActiveFocus() }
                }
            }
        }
    }
}
