import QtQuick
import QtQuick.Controls.Fusion

import "classic.js" as C
import "../widgets"
import "qrc:/components" as Shared
import "qrc:/components/externallink.js" as ExtLink
import "qrc:/components/linedocument.js" as LogView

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
    // the game log (GameTable.gameLog) instead of text: the document grows
    // line by line (linedocument.js), the lines beyond the model's limit are
    // removed at the top; scrolled back, the reading position moves up by
    // their height, so the text stays where the reader is
    property var logModel: null
    // the table chat (GameTable) instead of text, kept line by line the same
    // way (a changed line - globe symbol, translation - is replaced);
    // lineFilter turns a line into what is shown (the nick colour), a change
    // of reloadKey loads the history anew
    property var chatSource: null
    property var lineFilter: function(html) { return html }
    property var reloadKey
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
    // (ChatBox: the document is built only while it is shown)
    readonly property string text: box.visible ? box.scaled(box.text) : ""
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
    function gestureStarted() { follow = false; backTimer.stop() }
    function gestureEnded() {
        if (!flick) return
        readY = flick.contentY
        follow = flick.contentY >= flick.contentHeight - flick.height - 4 * box.k
        if (follow) pin()
        else if (view.chatTranslator) backTimer.restart()
    }
    // ChatBox autoScrollTimer: scrolled back, a chat returns to the end
    Timer { id: backTimer; interval: 15000; onTriggered: { view.follow = true; view.pin() } }
    // ChatBox hoverRecheckTimer: the lines travel under the standing mouse
    // cursor while scrolling, the translate symbol follows
    Timer {
        id: hoverRecheck
        interval: 60
        onTriggered: if (hover.hovered) view.translateHover.update(hover.point.position.x, hover.point.position.y)
    }
    Connections {
        target: view.flick
        function onContentHeightChanged() { view.keep() }
        function onHeightChanged() { view.keep() }
        function onMovementStarted() { view.gestureStarted() }
        function onMovementEnded() { view.gestureEnded() }
        function onContentYChanged() { if (view.chatTranslator) hoverRecheck.restart() }
    }
    // the game log: built only while shown (ChatBox), at the render scale
    function reloadLog() {
        translateHover.reset()
        area.text = box.visible ? box.scaled(box.logModel.html) : ""
        Qt.callLater(function() { if (view) view.keep() })
    }
    Connections {
        target: box.logModel
        function onHtmlChanged() { view.reloadLog() }
        function onLineAppended(html) { if (box.visible) LogView.appendLine(area, box.scaled(html)) }
        function onLinesRemoved(count) {
            if (!box.visible) return
            var h0 = area.contentHeight
            LogView.removeLines(area, count)
            if (view.follow) return
            view.readY = Math.max(0, view.readY - (h0 - area.contentHeight))
            view.keep()
        }
    }
    // the table chat: the same, line by line through lineFilter
    function chatLine(i) { return box.scaled(box.lineFilter(box.chatSource.chatLine(i))) }
    function reloadChat() {
        translateHover.reset()
        area.text = box.visible && box.chatSource
                  ? box.scaled(LogView.documentFor(box.chatSource.chatLog.map(function(l) { return box.lineFilter(l) }))) : ""
        Qt.callLater(function() { if (view) view.keep() })
    }
    Connections {
        target: box.chatSource
        function onChatReset() { view.reloadChat() }
        function onChatLineAppended(index) {
            if (!box.visible) return
            view.translateHover.reset()
            LogView.appendLine(area, view.chatLine(index))
        }
        function onChatLinesRemoved(count) {
            if (!box.visible) return
            view.translateHover.reset()
            var h0 = area.contentHeight
            LogView.removeLines(area, count)
            if (view.follow) return
            view.readY = Math.max(0, view.readY - (h0 - area.contentHeight))
            view.keep()
        }
        function onChatLineChanged(index) {
            if (!box.visible) return
            view.translateHover.reset()
            if (!LogView.replaceLine(area, index, view.chatLine(index)))
                view.reloadChat()
        }
    }
    function reloadAll() { if (box.logModel) reloadLog(); else if (box.chatSource) reloadChat(); else area.text = text }
    Connections {
        target: box
        function onVisibleChanged() { view.reloadAll() }
        function onKChanged() { view.reloadAll() }
        function onChatSourceChanged() { view.reloadAll() }
        function onReloadKeyChanged() { view.reloadAll() }
    }
    Component.onCompleted: reloadAll()
    onTextChanged: {
        if (box.logModel || box.chatSource) return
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
        // the scroll bar's width is always kept free (ChatBox scrollGutter):
        // the text width must not hang off the text height, the translate
        // symbol re-wraps lines while the mouse moves
        rightPadding: 4 * box.k + view.ScrollBar.vertical.width
        font.family: C.tf.font1
        font.pixelSize: (view.st.ChatLogTextSize || 11) * box.k
        color: view.st.ChatLogTextColor || "#F0F0F0"
        background: null
        selectByMouse: true
        persistentSelection: true
        // QTextBrowser's context menu (copy / select all, link actions)
        WTextMenuArea { target: area }
        HoverHandler {
            id: hover
            cursorShape: area.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
            onPointChanged: view.translateHover.update(point.position.x, point.position.y)
            onHoveredChanged: if (!hovered && area.selectedText.length === 0) view.translateHover.clear()
        }
        // ChatBox linkTap: the link from the tap position (the Flickable
        // filters the press, onLinkActivated is not reliable)
        TapHandler {
            id: linkTap
            acceptedButtons: Qt.LeftButton
            onTapped: {
                var link = area.linkAt(linkTap.point.position.x, linkTap.point.position.y)
                if (link === "") {
                    // no hover on touch: a tap brings out the line's symbol
                    view.translateHover.update(linkTap.point.position.x, linkTap.point.position.y)
                    return
                }
                if (view.translateHover.handleLink(link)) { area.deselect(); Qt.callLater(area.deselect); return }
                ExtLink.open(link)
            }
        }
    }
}
}
