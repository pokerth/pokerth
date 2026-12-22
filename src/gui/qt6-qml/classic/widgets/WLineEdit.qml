import QtQuick
import QtQuick.Controls.Fusion

// QLineEdit (Fusion).
TextField {
    id: le
    leftPadding: 4
    rightPadding: 4
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter
    selectByMouse: true
    color: enabled ? palette.text : palette.disabled.text
    // QLineEdit's context menu (cut / copy / paste / select all)
    WTextMenuArea { target: le }
}
