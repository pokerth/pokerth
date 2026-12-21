import QtQuick
import QtQuick.Controls.Fusion

import "classic.js" as C

// The menu bar of the start window (startWindowImpl: #505050, #FDC942 items).
MenuBar {
    id: bar
    implicitHeight: 19
    font.family: C.fontFamily
    font.pixelSize: 12

    leftPadding: 3
    background: Rectangle { color: "#505050" }

    delegate: MenuBarItem {
        id: item
        implicitHeight: 19
        leftPadding: 7; rightPadding: 7; topPadding: 0; bottomPadding: 0
        contentItem: Text {
            textFormat: Text.StyledText
            text: C.mnemonic(item.text)
            font: item.font
            color: item.down || (item.highlighted && item.menu && item.menu.visible) ? "#505050" : "#FDC942"
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            color: item.down || (item.menu && item.menu.visible) ? "#FDC942"
                 : item.highlighted ? "#787878" : "transparent"
        }
    }
}
