import QtQuick
import QtQuick.Controls.Fusion

// QDialogButtonBox with OK/Cancel and the icons of the widget client's
// application style sheet (dialog_ok_apply.png, dialog_close.png).
Row {
    id: box
    property bool showOk: true
    property bool showCancel: true
    property string okText: qsTranslate("QPlatformTheme", "OK")
    property string cancelText: qsTranslate("QPlatformTheme", "Cancel")
    signal accepted()
    signal rejected()
    spacing: 6
    layoutDirection: Qt.LeftToRight
    WPushButton {
        visible: box.showOk
        width: 80; height: 24
        text: box.okText
        icon.source: "qrc:/gfx/dialog_ok_apply.png"
        highlighted: true
        onClicked: box.accepted()
    }
    WPushButton {
        visible: box.showCancel
        width: 80; height: 24
        text: box.cancelText
        icon.source: "qrc:/gfx/dialog_close.png"
        onClicked: box.rejected()
    }
}
