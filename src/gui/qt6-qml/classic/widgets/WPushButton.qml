import QtQuick
import QtQuick.Controls.Fusion

// QPushButton (Fusion), optional icon (16x16 as in the widget client).
Button {
    icon.width: 16
    icon.height: 16
    icon.color: "transparent"
    spacing: 2      // icon/text gap of the widget client (measured)
    leftPadding: 4
    rightPadding: 8
}
