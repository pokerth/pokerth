import QtQuick
import QtQuick.Controls.Fusion

// MyMessageBox / QMessageBox: icon, text, one Close button.
WDialog {
    id: mb
    property string text
    property url iconSource: ""     // QMessageBox takes it from the style (todo)
    width: Math.max(260, row.implicitWidth + 40)
    height: row.implicitHeight + 70
    minimumWidth: width; maximumWidth: width
    minimumHeight: height; maximumHeight: height

    function warning(title, text) { mb.title = title; mb.text = text; open() }

    Row {
        id: row
        x: 20; y: 20
        spacing: 12
        Image { visible: mb.iconSource != ""; source: mb.iconSource; width: 32; height: 32; sourceSize.width: 32; sourceSize.height: 32 }
        WLabel { text: mb.text; anchors.verticalCenter: parent.verticalCenter }
    }
    WPushButton {
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 11
        width: 80; height: 24
        text: qsTranslate("QPlatformTheme", "Close")
        icon.source: "qrc:/gfx/dialog_close.png"
        onClicked: mb.reject()
    }
}
