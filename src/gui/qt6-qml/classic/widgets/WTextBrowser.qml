import QtQuick
import QtQuick.Controls.Fusion

import "qrc:/components" as Shared

// QTextBrowser (Fusion): sunken frame on the base colour, rich text with the
// document margin of 4 px, a vertical scroll bar while the text overflows.
// autoScroll keeps the end in view when text is added (chat displays).
//
// The logic (scrolling, translate hover, links, the lobby chat line by line)
// is the modern ChatBox's message history: components/ChatHistory.qml. Only
// the look is the widget one here.
Rectangle {
    id: tb
    property string text
    property int textFormat: TextEdit.RichText
    property bool autoScroll: true
    // a chat display: the handler's ChatTranslator (Lobby.chatTranslator); the
    // globe symbol then follows the mouse and translates the line on a click
    property var chatTranslator: null
    readonly property bool chatMode: !!chatTranslator
    // the lobby chat instead of text: Lobby (chatLogFor / chatLineFor in the
    // colours of chatDark)
    property var chatSource: null
    property bool chatDark: false
    readonly property alias textEdit: view.textEdit
    signal linkActivated(string link)

    function scrollToEnd() { view.scrollToEnd() }
    onChatDarkChanged: if (chatSource) view.reload()

    color: enabled ? palette.base : palette.window
    border.color: Qt.darker(palette.window, 1.3)
    clip: true

    // Not a chat: the vertical bar takes its 14 px only while the text
    // overflows, decided after the text has its height (a direct binding
    // would loop: width <-> height). A chat keeps the 14 px all the time, as
    // the ChatBox's scrollGutter: its text width must not hang off its own
    // height (the translate symbol re-wraps lines while the mouse moves).
    property bool vbar: false
    function updateBar() { vbar = view.textEdit.implicitHeight > view.flickable.height }
    readonly property int gutter: chatMode || vbar ? 14 : 0
    Connections {
        target: view.textEdit
        enabled: !tb.chatMode
        function onImplicitHeightChanged() { Qt.callLater(tb.updateBar) }
    }
    onHeightChanged: if (!chatMode) Qt.callLater(updateBar)

    Shared.ChatHistory {
        id: view
        x: 1; y: 1
        width: tb.width - 2; height: tb.height - 2
        chatSource: tb.chatSource
        lineFor: function(i) { return tb.chatSource.chatLineFor(i, tb.chatDark) }
        documentLines: function() { return tb.chatSource.chatLogFor(tb.chatDark) }
        text: tb.text
        chatTranslator: tb.chatTranslator
        autoScroll: tb.autoScroll
        returnToEnd: tb.chatMode
        scrollGutter: tb.gutter
        contextMenuTap: false
        onContextMenuRequested: (link) => menuArea.popupFor(link)
        onLinkActivated: (link) => tb.linkActivated(link)

        textEdit.padding: 4
        textEdit.textFormat: tb.textFormat
        textEdit.persistentSelection: tb.chatMode
        textEdit.font: tb.Window.window ? tb.Window.window.font : Qt.application.font
        textEdit.color: tb.enabled ? tb.palette.text : tb.palette.disabled.text

        scrollBar: WScrollBar {
            policy: tb.gutter > 0 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }
    }
    // QTextBrowser's context menu (copy / select all, link actions)
    WTextMenuArea { id: menuArea; target: view.textEdit; takesPress: false }
}
