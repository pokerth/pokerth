import QtQuick
import QtQuick.Controls.Fusion

import "classic.js" as C
import "../widgets"
import "qrc:/components" as Shared
import "qrc:/components/externallink.js" as ExtLink

// QTextBrowser of the widget table with setChatLogStyle(): rich text,
// ChatLogTextSize px, ChatLogBgColor, a green 15 px scroll bar.
//
// The logic (scrolling, translate hover, links, line by line) is the modern
// ChatBox's message history: components/ChatHistory.qml. Only the look is set here.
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
    // the game log (GameTable.gameLog) instead of text
    property var logModel: null
    // the table chat (GameTable) instead of text; lineFilter turns a line
    // into what is shown (the nick colour), a change of reloadKey loads the
    // history anew
    property var chatSource: null
    property var lineFilter: function(html) { return html }
    property var reloadKey
    readonly property real k: renderScale > 0 ? renderScale : 1
    readonly property alias textEdit: view.textEdit
    // the fixed sizes of the chat HTML (emoji spans) at the render scale
    function scaled(html) {
        if (k === 1) return html
        return html.replace(/font-size:\s*(\d+(?:\.\d+)?)px/g, function(m, n) {
            return "font-size:" + Math.round(n * box.k) + "px"
        })
    }
    onKChanged: view.reload()
    onReloadKeyChanged: view.reload()
    onLineFilterChanged: view.reload()

    readonly property var st: ClassicStyle.table

    Rectangle {
        width: box.width * box.k; height: box.height * box.k
        scale: 1 / box.k
        transformOrigin: Item.TopLeft
        color: box.st.ChatLogBgColor || "#1D3B00"

        Shared.ChatHistory {
            id: view
            anchors.fill: parent
            chatSource: box.chatSource
            logModel: box.logModel
            text: box.text
            chatTranslator: box.chatTranslator
            lineFor: function(i) { return box.lineFilter(box.chatSource.chatLine(i)) }
            documentLines: function() { return box.chatSource.chatLog.map(function(l) { return box.lineFilter(l) }) }
            htmlFilter: function(html) { return box.scaled(html) }
            // the game log stays where it was scrolled to, a chat returns
            returnToEnd: !!box.chatTranslator
            endTolerance: 4 * box.k
            scrollGutter: bar.width
            contextMenuTap: false
            onContextMenuRequested: (link) => menuArea.popupFor(link)
            onLinkActivated: (link) => ExtLink.open(link)

            textEdit.renderType: ClassicMode.tableTextRender
            textEdit.topPadding: 4 * box.k
            textEdit.bottomPadding: 4 * box.k
            textEdit.rightPadding: 4 * box.k
            textEdit.font.family: C.tf.font1
            textEdit.font.pixelSize: (box.st.ChatLogTextSize || 11) * box.k
            textEdit.color: box.st.ChatLogTextColor || "#F0F0F0"

            scrollBar: ScrollBar {
                id: bar
                width: 15 * box.k
                policy: ScrollBar.AsNeeded
                visible: size < 1.0
                contentItem: Rectangle {
                    radius: box.k
                    border.width: box.k
                    color: box.st.ChatLogScrollBarHandleBgColor || "#176400"
                    border.color: box.st.ChatLogScrollBarHandleBorderColor || "#1B7200"
                    implicitHeight: 20 * box.k
                }
                background: Rectangle {
                    color: box.st.ChatLogScrollBarBgColor || "#135000"
                    border.color: box.st.ChatLogScrollBarBorderColor || "#104600"
                    border.width: box.k
                }
            }
        }
        // QTextBrowser's context menu (copy / select all, link actions)
        WTextMenuArea { id: menuArea; target: view.textEdit; takesPress: false }
    }
}
