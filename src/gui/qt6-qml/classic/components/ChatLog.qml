import QtQuick
import QtQuick.Controls.Fusion

import "classic.js" as C

// QTextBrowser of the widget table with setChatLogStyle(): rich text,
// ChatLogTextSize px, ChatLogBgColor, a green 15 px scroll bar.
ScrollView {
    id: view
    property alias text: area.text
    readonly property var st: ClassicStyle.table
    clip: true
    background: Rectangle { color: view.st.ChatLogBgColor || "#1D3B00" }
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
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
        font.family: C.fontFamily
        font.pixelSize: view.st.ChatLogTextSize || 11
        color: view.st.ChatLogTextColor || "#F0F0F0"
        background: null
        selectByMouse: true
        // deferred; the view may be gone by then (layout switch)
        onTextChanged: Qt.callLater(function() {
            var sb = view && view.ScrollBar ? view.ScrollBar.vertical : null
            if (sb) sb.position = 1.0 - sb.size
        })
    }
}
