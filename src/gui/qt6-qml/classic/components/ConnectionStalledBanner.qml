import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"

// The server has been silent for a while (connection watchdog): the notice of
// the modern layout (connectionStalledBanner in pokerth.qml), the widget client
// has none. Same condition and texts, drawn like a small message box. Not
// modal, the window below stays usable; it disappears by itself as soon as the
// server answers or the connection is dropped.
Popup {
    id: banner
    objectName: "connectionStalledBanner"
    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: 8
    width: parent ? Math.min(parent.width - 32, Math.ceil(implicitWidth)) : implicitWidth
    modal: false
    focus: false
    closePolicy: Popup.NoAutoClose
    padding: 10
    visible: ServerConnection.connectionStalled

    background: Rectangle {
        color: banner.palette.window
        border.color: banner.palette.dark
        radius: 2
    }
    contentItem: Row {
        spacing: 12
        Image {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            source: "image://classicicon/warning"
            width: 32; height: 32; sourceSize.width: 32; sourceSize.height: 32
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            readonly property real room: banner.parent ? banner.parent.width - 32 - 2 * banner.padding - icon.width - 12 : 400
            WLabel {
                text: qsTranslate("pokerth", "Connection problems")
                font.bold: true
                width: Math.min(implicitWidth, parent.room)
                wrapMode: Text.WordWrap
            }
            WLabel {
                text: qsTranslate("pokerth", "The server is not responding. Waiting for a response…")
                width: Math.min(implicitWidth, parent.room)
                wrapMode: Text.WordWrap
            }
        }
    }
}
