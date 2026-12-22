import QtQuick
import QtQuick.Controls.Fusion

import "qrc:/components" as Shared

// QTextBrowser (Fusion): sunken frame on the base colour, rich text with the
// document margin of 4 px, a vertical scroll bar while the text overflows.
// autoScroll keeps the end in view when text is added (chat displays).
Rectangle {
    id: tb
    property string text
    property int textFormat: TextEdit.RichText
    property bool autoScroll: true
    // a chat display: the handler's ChatTranslator (Lobby.chatTranslator); the
    // globe symbol then follows the mouse and translates the line on a click
    property var chatTranslator: null
    signal linkActivated(string link)

    readonly property var translateHover: Shared.ChatTranslateHover {
        translator: tb.chatTranslator
        textEdit: edit
    }
    onVisibleChanged: if (!visible) translateHover.clear()
    Component.onDestruction: translateHover.clear()

    color: enabled ? palette.base : palette.window
    border.color: Qt.darker(palette.window, 1.3)
    clip: true

    // the vertical bar takes 14 px from the text width: decided after the
    // text has its height (a direct binding would loop: width ↔ height)
    property bool vbar: false
    function updateBar() { vbar = edit.implicitHeight > flick.height }

    // QTextBrowser keeps the end in view only while it is scrolled to the end:
    // a reader who scrolled back is not pulled down by every new line.
    property bool _follow: true
    property bool _scrolling: false
    function scrollToEnd() {
        if (!tb._follow) return
        tb._scrolling = true
        flick.contentY = Math.max(0, flick.contentHeight - flick.height)
        tb._scrolling = false
    }

    Flickable {
        id: flick
        x: 1; y: 1
        width: tb.width - 2; height: tb.height - 2
        contentWidth: width
        contentHeight: edit.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: WScrollBar { policy: tb.vbar ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        onHeightChanged: Qt.callLater(tb.updateBar)
        onContentYChanged: if (!tb._scrolling)
            tb._follow = contentY >= contentHeight - height - 2

        TextEdit {
            id: edit
            width: flick.width - (tb.vbar ? 14 : 0)
            onImplicitHeightChanged: Qt.callLater(tb.updateBar)
            padding: 4
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.Wrap
            textFormat: tb.textFormat
            text: tb.text
            font: tb.Window.window ? tb.Window.window.font : Qt.application.font
            color: tb.enabled ? tb.palette.text : tb.palette.disabled.text
            onLinkActivated: function(link) {
                if (tb.translateHover.handleLink(link)) { edit.deselect(); return }
                tb.linkActivated(link)
            }
            onTextChanged: tb.translateHover.reset()
            HoverHandler {
                cursorShape: edit.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
                onPointChanged: tb.translateHover.update(point.position.x, point.position.y)
                onHoveredChanged: if (!hovered && edit.selectedText.length === 0) tb.translateHover.clear()
            }
        }
    }
    onTextChanged: if (autoScroll) Qt.callLater(scrollToEnd)
}
