import QtQuick
import QtQuick.Controls.Fusion

import "classic.js" as C

// A big button of the start window (startwindow.ui, style sheet of
// startWindowImpl): icon 37x32 on the left, bold #FDC942 text on #505050.
AbstractButton {
    id: btn
    property string iconSource
    property string label           // with "&" mnemonic

    width: 209
    height: 40
    focusPolicy: Qt.StrongFocus
    leftPadding: 0                  // measured against the widget client
    topPadding: 4
    bottomPadding: 4
    rightPadding: 4

    background: Rectangle {
        color: "#505050"
        border.color: btn.visualFocus ? "#FDC942" : "#505050"
        border.width: 1
    }

    contentItem: Row {
        spacing: 1
        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: 37; height: 32
            sourceSize: Qt.size(37, 32)
            fillMode: Image.PreserveAspectFit
            source: btn.iconSource
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.StyledText
            text: C.mnemonic(btn.label)
            color: "#FDC942"
            font.family: C.fontFamily
            font.pixelSize: 12
            font.bold: true
        }
    }

    Shortcut {
        sequence: "Alt+" + C.mnemonicKey(btn.label)
        enabled: btn.enabled && btn.visible && C.mnemonicKey(btn.label) !== ""
        onActivated: btn.clicked()
    }
}
