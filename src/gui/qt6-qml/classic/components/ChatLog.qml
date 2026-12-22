import QtQuick
import QtQuick.Controls.Fusion

import "classic.js" as C
import "../widgets"
import "qrc:/components" as Shared
import "qrc:/components/externallink.js" as ExtLink

// QTextBrowser of the widget table with setChatLogStyle(): rich text,
// ChatLogTextSize px, ChatLogBgColor, a green 15 px scroll bar.
//
// renderScale: the scale the table is shown at. The log is laid out at that
// scale (every size times k) and shown at 1/k, so the canvas scaling cancels
// out: colour emojis are bitmap glyphs, scaled up with the table they would
// turn pixelated in a maximised window (the text itself scales cleanly).
Item {
    id: box
    property string text
    // the chat tab: GameTable.chatTranslator (globe symbol on the hovered line)
    property var chatTranslator: null
    property real renderScale: 1
    readonly property real k: renderScale > 0 ? renderScale : 1
    // the fixed sizes of the chat HTML (emoji spans) at the render scale
    function scaled(html) {
        if (k === 1) return html
        return html.replace(/font-size:\s*(\d+(?:\.\d+)?)px/g, function(m, n) {
            return "font-size:" + Math.round(n * box.k) + "px"
        })
    }

ScrollView {
    id: view
    width: box.width * box.k; height: box.height * box.k
    scale: 1 / box.k
    transformOrigin: Item.TopLeft
    // forwarded to the TextArea under the scroll guard (onTextChanged below):
    // replacing the document resets the scroll position, which must not count
    // as the reader's own scrolling
    readonly property string text: box.scaled(box.text)
    readonly property var chatTranslator: box.chatTranslator
    readonly property var translateHover: Shared.ChatTranslateHover {
        translator: view.chatTranslator
        textEdit: area
    }
    onVisibleChanged: if (!visible) translateHover.clear()
    Component.onDestruction: translateHover.clear()
    readonly property var st: ClassicStyle.table
    clip: true
    background: Rectangle { color: view.st.ChatLogBgColor || "#1D3B00" }
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
    // like QTextBrowser: new lines keep the end in view only while the log is
    // scrolled to the end; scrolled back, it stays where the reader is. As
    // WTextBrowser / the modern ChatBox: following is decided by the reader's
    // gestures only, every height change (a new line, a line wrapping for the
    // translate symbol) re-pins the end or restores the reading position.
    property bool follow: true
    property real readY: 0
    readonly property Flickable flick: contentItem
    function pin() { if (follow && flick) flick.contentY = Math.max(0, flick.contentHeight - flick.height) }
    function keep() {
        if (!flick || flick.moving || view.ScrollBar.vertical.pressed)
            return
        if (follow) { pin(); Qt.callLater(pin) }
        else flick.contentY = Math.min(readY, Math.max(0, flick.contentHeight - flick.height))
    }
    function gestureStarted() { follow = false }
    function gestureEnded() {
        if (!flick) return
        readY = flick.contentY
        follow = flick.contentY >= flick.contentHeight - flick.height - 4 * box.k
        if (follow) pin()
    }
    Connections {
        target: view.flick
        function onContentHeightChanged() { view.keep() }
        function onHeightChanged() { view.keep() }
        function onMovementStarted() { view.gestureStarted() }
        function onMovementEnded() { view.gestureEnded() }
    }
    Component.onCompleted: area.text = text
    onTextChanged: {
        translateHover.reset()
        area.text = text
        // deferred (layout first); the view may be gone by then (layout switch)
        Qt.callLater(function() { if (view) view.keep() })
    }
    ScrollBar.vertical: ScrollBar {
        parent: view
        x: view.width - width
        height: view.height
        width: 15 * box.k
        policy: ScrollBar.AsNeeded
        visible: size < 1.0
        onPressedChanged: pressed ? view.gestureStarted() : view.gestureEnded()
        contentItem: Rectangle {
            radius: box.k
            border.width: box.k
            color: view.st.ChatLogScrollBarHandleBgColor || "#176400"
            border.color: view.st.ChatLogScrollBarHandleBorderColor || "#1B7200"
            implicitHeight: 20 * box.k
        }
        background: Rectangle {
            color: view.st.ChatLogScrollBarBgColor || "#135000"
            border.color: view.st.ChatLogScrollBarBorderColor || "#104600"
            border.width: box.k
        }
    }

    TextArea {
        renderType: ClassicMode.tableTextRender
        id: area
        readOnly: true
        textFormat: TextEdit.RichText
        wrapMode: TextEdit.Wrap
        padding: 4 * box.k
        leftPadding: 0
        // QTextBrowser: the scroll bar takes its width from the viewport, the
        // text never runs under it
        rightPadding: 4 * box.k + (view.ScrollBar.vertical.visible ? view.ScrollBar.vertical.width : 0)
        font.family: C.tf.font1
        font.pixelSize: (view.st.ChatLogTextSize || 11) * box.k
        color: view.st.ChatLogTextColor || "#F0F0F0"
        background: null
        selectByMouse: true
        onLinkActivated: function(link) {
            if (view.translateHover.handleLink(link)) { area.deselect(); return }
            ExtLink.open(link)
        }
        // QTextBrowser's context menu (copy / select all, link actions)
        WTextMenuArea { target: area }
        HoverHandler {
            cursorShape: area.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
            onPointChanged: view.translateHover.update(point.position.x, point.position.y)
            onHoveredChanged: if (!hovered && area.selectedText.length === 0) view.translateHover.clear()
        }
    }
}
}
