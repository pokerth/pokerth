import QtQuick
import QtQuick.Controls.Fusion

import "qrc:/components" as Shared
import "qrc:/components/linedocument.js" as Doc

// QTextBrowser (Fusion): sunken frame on the base colour, rich text with the
// document margin of 4 px, a vertical scroll bar while the text overflows.
// autoScroll keeps the end in view when text is added (chat displays).
//
// A chat display (chatTranslator set) works exactly like the message history
// of the modern ChatBox (components/ChatBox.qml, msgFlick/msgText) - only the
// look is the widget one. Keep the two in step.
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
    // colours of chatDark) - the document is kept line by line as in the
    // ChatBox (linedocument.js): appended, the oldest removed, a changed line
    // (globe symbol, translation) replaced
    property var chatSource: null
    property bool chatDark: false
    signal linkActivated(string link)

    function _applyText() {
        if (chatSource) { _reloadChat(); return }
        edit.text = !chatMode || visible ? text : ""
    }
    function _reloadChat() {
        translateHover.reset()
        edit.text = visible ? Doc.documentFor(chatSource.chatLogFor(chatDark)) : ""
        Qt.callLater(_keep)
    }
    onTextChanged: _applyText()
    onChatSourceChanged: _applyText()
    onChatDarkChanged: if (chatSource) _reloadChat()
    Component.onCompleted: _applyText()
    Connections {
        target: tb.chatSource
        function onChatReset() { tb._reloadChat() }
        function onChatLineAppended(index) {
            if (tb.visible) Doc.appendLine(edit, tb.chatSource.chatLineFor(index, tb.chatDark))
        }
        function onChatLinesRemoved(count) {
            if (!tb.visible) return
            var h0 = edit.contentHeight
            Doc.removeLines(edit, count)
            // scrolled back: the text stays where the reader is
            if (!tb._follow) {
                tb._savedY = Math.max(0, tb._savedY - (h0 - edit.contentHeight))
                tb._keep()
            }
        }
        function onChatLineChanged(index) {
            if (!tb.visible) return
            if (!Doc.replaceLine(edit, index, tb.chatSource.chatLineFor(index, tb.chatDark)))
                tb._reloadChat()
        }
    }

    readonly property var translateHover: Shared.ChatTranslateHover {
        translator: tb.chatTranslator
        textEdit: edit
    }
    onVisibleChanged: { if (!visible) translateHover.clear(); if (chatSource || chatMode) _applyText() }
    Component.onDestruction: translateHover.clear()

    color: enabled ? palette.base : palette.window
    border.color: Qt.darker(palette.window, 1.3)
    clip: true

    // Not a chat: the vertical bar takes its 14 px only while the text
    // overflows, decided after the text has its height (a direct binding
    // would loop: width <-> height). A chat keeps the 14 px all the time, as
    // the ChatBox's scrollGutter: its text width must not hang off its own
    // height (the translate symbol re-wraps lines while the mouse moves).
    property bool vbar: false
    function updateBar() { vbar = edit.implicitHeight > flick.height }
    readonly property int gutter: chatMode || vbar ? 14 : 0

    // ChatBox msgFlick: following the end is decided by the reader's own
    // gestures only; every height change (a new line, the text replaced
    // completely, a line wrapping for the translate symbol) re-pins the end
    // or restores the reading position. A chat scrolled back returns to the
    // end after 15 s without a gesture.
    property bool _follow: true
    property real _savedY: 0
    function scrollToEnd() { _follow = true; backTimer.stop(); _pin() }
    function _pin() { if (tb._follow) flick.contentY = Math.max(0, flick.contentHeight - flick.height) }
    function _keep() {
        if (!autoScroll || flick.moving || bar.pressed)
            return
        if (_follow) { _pin(); Qt.callLater(_pin) }    // before and after the polish
        else flick.contentY = Math.min(_savedY, Math.max(0, flick.contentHeight - flick.height))
    }
    function _gestureStarted() { _follow = false; backTimer.stop() }
    function _gestureEnded() {
        _savedY = flick.contentY
        _follow = flick.contentY >= flick.contentHeight - flick.height - 4
        if (_follow) _pin()
        else if (chatMode && autoScroll) backTimer.restart()
    }
    Timer { id: backTimer; interval: 15000; onTriggered: tb.scrollToEnd() }
    // the lines travel under the standing mouse cursor while scrolling: the
    // translate symbol follows (delayed, not per frame of a flick)
    Timer {
        id: hoverRecheck
        interval: 60
        onTriggered: if (hover.hovered) tb.translateHover.update(hover.point.position.x, hover.point.position.y)
    }

    Flickable {
        id: flick
        x: 1; y: 1
        width: tb.width - 2; height: tb.height - 2
        contentWidth: width
        contentHeight: edit.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true
        ScrollBar.vertical: WScrollBar {
            id: bar
            policy: tb.gutter > 0 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            // the handle sets contentY without movementStarted/Ended
            onPressedChanged: pressed ? tb._gestureStarted() : tb._gestureEnded()
        }
        onHeightChanged: { if (!tb.chatMode) Qt.callLater(tb.updateBar); tb._keep() }
        onContentHeightChanged: tb._keep()
        onMovementStarted: tb._gestureStarted()
        onMovementEnded: tb._gestureEnded()
        onContentYChanged: if (tb.chatMode) hoverRecheck.restart()

        TextEdit {
            id: edit
            width: flick.width - tb.gutter
            onImplicitHeightChanged: if (!tb.chatMode) Qt.callLater(tb.updateBar)
            padding: 4
            readOnly: true
            selectByMouse: true
            persistentSelection: tb.chatMode
            wrapMode: TextEdit.Wrap
            textFormat: tb.textFormat
            // the text is set by _applyText(): a chat builds its document only
            // while it is shown (the lobby chat hangs in the lobby and in the
            // waiting room at once)
            font: tb.Window.window ? tb.Window.window.font : Qt.application.font
            color: tb.enabled ? tb.palette.text : tb.palette.disabled.text
            onTextChanged: { tb.translateHover.reset(); Qt.callLater(tb._keep) }
            // QTextBrowser's context menu (copy / select all, link actions)
            WTextMenuArea { target: edit }
            HoverHandler {
                id: hover
                cursorShape: edit.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
                onPointChanged: tb.translateHover.update(point.position.x, point.position.y)
                onHoveredChanged: if (!hovered && edit.selectedText.length === 0) tb.translateHover.clear()
            }
            // ChatBox linkTap: the Flickable filters the press, so the link is
            // taken from the tap position (onLinkActivated is not reliable)
            TapHandler {
                id: linkTap
                acceptedButtons: Qt.LeftButton
                onTapped: {
                    var link = edit.linkAt(linkTap.point.position.x, linkTap.point.position.y)
                    if (link === "") {
                        // no hover on touch: a tap brings out the line's symbol
                        if (tb.chatMode)
                            tb.translateHover.update(linkTap.point.position.x, linkTap.point.position.y)
                        return
                    }
                    if (tb.translateHover.handleLink(link)) { edit.deselect(); Qt.callLater(edit.deselect); return }
                    tb.linkActivated(link)
                }
            }
        }
    }
}
