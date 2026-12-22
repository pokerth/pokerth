import QtQuick
import QtQuick.Controls.Fusion

import "qrc:/components" as Shared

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
            // a chat builds its document only while it is shown (the lobby
            // chat hangs in the lobby and in the waiting room at once)
            text: !tb.chatMode || tb.visible ? tb.text : ""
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
