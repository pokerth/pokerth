import QtQuick
import QtQuick.Controls.Fusion

import "classic.js" as C
import "qrc:/components" as Shared
import "qrc:/components/externallink.js" as ExtLink

// QTextBrowser of the widget table with setChatLogStyle(): rich text,
// ChatLogTextSize px, ChatLogBgColor, a green 15 px scroll bar.
ScrollView {
    id: view
    // forwarded to the TextArea under the scroll guard (onTextChanged below):
    // replacing the document resets the scroll position, which must not count
    // as the reader's own scrolling
    property string text
    // the chat tab: GameTable.chatTranslator (globe symbol on the hovered line)
    property var chatTranslator: null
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
    // scrolled to the end; scrolled back, it stays where the reader is
    property bool follow: true
    property bool scrolling: false
    property real readY: 0
    // only the reader's own scrolling decides (the content's growth moves the
    // scroll bar's position, not contentY)
    Connections {
        target: view.contentItem
        function onContentYChanged() {
            if (view.scrolling) return
            var f = view.contentItem
            view.readY = f.contentY
            view.follow = f.contentY >= f.contentHeight - f.height - 2
        }
    }
    Component.onCompleted: area.text = text
    onTextChanged: {
        translateHover.reset()
        scrolling = true
        area.text = text
        scrolling = false
        // deferred (layout first); the view may be gone by then (layout switch)
        Qt.callLater(function() {
            var f = view ? view.contentItem : null
            if (!f) return
            view.scrolling = true
            var end = Math.max(0, f.contentHeight - f.height)
            f.contentY = view.follow ? end : Math.min(view.readY, end)
            view.scrolling = false
        })
    }
    ScrollBar.vertical: ScrollBar {
        parent: view
        x: view.width - width
        height: view.height
        width: 15
        policy: ScrollBar.AsNeeded
        visible: size < 1.0
        contentItem: Rectangle {
            radius: 1
            color: view.st.ChatLogScrollBarHandleBgColor || "#176400"
            border.color: view.st.ChatLogScrollBarHandleBorderColor || "#1B7200"
            implicitHeight: 20
        }
        background: Rectangle {
            color: view.st.ChatLogScrollBarBgColor || "#135000"
            border.color: view.st.ChatLogScrollBarBorderColor || "#104600"
        }
    }

    TextArea {
        renderType: ClassicMode.tableTextRender
        id: area
        readOnly: true
        textFormat: TextEdit.RichText
        wrapMode: TextEdit.Wrap
        padding: 4
        leftPadding: 0
        // QTextBrowser: the scroll bar takes its width from the viewport, the
        // text never runs under it
        rightPadding: 4 + (view.ScrollBar.vertical.visible ? view.ScrollBar.vertical.width : 0)
        font.family: C.tf.font1
        font.pixelSize: view.st.ChatLogTextSize || 11
        color: view.st.ChatLogTextColor || "#F0F0F0"
        background: null
        selectByMouse: true
        onLinkActivated: function(link) {
            if (view.translateHover.handleLink(link)) { area.deselect(); return }
            ExtLink.open(link)
        }
        HoverHandler {
            cursorShape: area.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
            onPointChanged: view.translateHover.update(point.position.x, point.position.y)
            onHoveredChanged: if (!hovered && area.selectedText.length === 0) view.translateHover.clear()
        }
    }
}
