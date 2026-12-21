import QtQuick
import QtQuick.Controls.Fusion

// MyMessageBox / QMessageBox: icon, text, one Close button.
WDialog {
    id: mb
    property string text
    property url iconSource: ""     // QMessageBox takes it from the style (todo)
    // ["close"] (default) or ["yes", "no"] (QMessageBox::question)
    property var buttons: ["close"]
    readonly property bool question: buttons.indexOf("yes") >= 0
    // fixed size from the content (separate values: min/max bound to the
    // window's own width/height would loop)
    readonly property int boxWidth: Math.max(260, row.implicitWidth + 40)
    readonly property int boxHeight: row.implicitHeight + 70
    width: boxWidth; height: boxHeight
    minimumWidth: boxWidth; maximumWidth: boxWidth
    minimumHeight: boxHeight; maximumHeight: boxHeight

    // QMessageBox::warning / information: the icon of the application style
    function warning(title, text) { mb.title = title; mb.text = text; iconSource = "image://classicicon/warning"; open() }
    function information(title, text) { mb.title = title; mb.text = text; iconSource = "image://classicicon/information"; open() }

    Row {
        id: row
        x: 20; y: 20
        spacing: 12
        Image { visible: mb.iconSource != ""; source: mb.iconSource; width: 32; height: 32; sourceSize.width: 32; sourceSize.height: 32 }
        WLabel { text: mb.text; anchors.verticalCenter: parent.verticalCenter }
    }
    Row {
        visible: mb.question
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 11
        spacing: 6
        WPushButton { width: 80; height: 24; text: qsTranslate("QDialogButtonBox", "&Yes").replace("&", "")
                      onClicked: mb.accept() }
        WPushButton { width: 80; height: 24; text: qsTranslate("QDialogButtonBox", "&No").replace("&", "")
                      onClicked: mb.reject() }
    }
    WPushButton {
        visible: !mb.question
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 11
        width: 80; height: 24
        text: qsTranslate("QDialogButtonBox", "Close")
        icon.source: "qrc:/gfx/dialog_close.png"
        onClicked: mb.reject()
    }
}
