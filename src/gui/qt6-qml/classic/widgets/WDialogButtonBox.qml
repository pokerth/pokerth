import QtQuick
import QtQuick.Controls.Fusion

// QDialogButtonBox with OK/Cancel and the icons of the widget client's
// application style sheet (dialog_ok_apply.png, dialog_close.png).
Row {
    id: box
    property bool showOk: true
    property bool showCancel: true
    property string okText: qsTranslate("QDialogButtonBox", "OK")
    property string cancelText: qsTranslate("QDialogButtonBox", "Cancel")
    signal accepted()
    signal rejected()
    spacing: 6
    // rightAlign: a box sized by Qt's layouts (FormLayout), wider than its
    // buttons, keeps them right aligned as QDialogButtonBox does
    property bool rightAlign: false
    // QPushButton::sizeHint() with Fusion: icon 16 + 4 + text + button margin
    // and frame (10), at least 80 (Fusion CT_PushButton)
    FontMetrics { id: fm; font: okBtn.font }
    function buttonWidth(t) { return Math.max(80, Math.ceil(fm.advanceWidth(t)) + 30) }
    readonly property int okWidth: buttonWidth(okText)
    readonly property int cancelWidth: buttonWidth(cancelText)
    readonly property int buttonsWidth: (showOk ? okWidth : 0) + (showCancel ? cancelWidth : 0) + (showOk && showCancel ? spacing : 0)
    leftPadding: rightAlign ? Math.max(0, width - buttonsWidth) : 0
    layoutDirection: Qt.LeftToRight
    WPushButton {
        id: okBtn
        visible: box.showOk
        width: box.okWidth; height: 24
        text: box.okText
        icon.source: "qrc:/gfx/dialog_ok_apply.png"
        highlighted: true
        onClicked: box.accepted()
    }
    WPushButton {
        visible: box.showCancel
        width: box.cancelWidth; height: 24
        text: box.cancelText
        icon.source: "qrc:/gfx/dialog_close.png"
        onClicked: box.rejected()
    }
}
