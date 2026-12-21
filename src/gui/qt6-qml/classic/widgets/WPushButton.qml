import QtQuick
import QtQuick.Controls.Fusion

import "../components/classic.js" as C

// QPushButton (Fusion), optional icon (16x16 as in the widget client).
// label: a text with a mnemonic ("&Create Game") – shown without the "&"
// (Fusion would measure it and elide), Alt+<key> clicks the button.
Button {
    id: btn
    property string label: ""
    text: label !== "" ? C.plain(label) : ""
    icon.width: 16
    icon.height: 16
    icon.color: "transparent"
    spacing: 2      // icon/text gap of the widget client (measured)
    // 4/8 as measured; a button that is just wide enough (layout size hint)
    // centres its content as QPushButton does instead of eliding it
    readonly property real contentImplicit: contentItem ? contentItem.implicitWidth : 0
    // (delayed: a button without an explicit width takes its implicit width,
    // which depends on the padding)
    property bool tight: false
    Binding on tight { value: btn.width - btn.contentImplicit < 12; delayed: true }
    leftPadding: tight ? Math.max(0, (width - contentImplicit) / 2) : 4
    rightPadding: tight ? Math.max(0, (width - contentImplicit) / 2) : 8
    Shortcut {
        enabled: btn.label !== "" && btn.enabled && btn.visible && C.mnemonicKey(btn.label) !== ""
        sequence: "Alt+" + C.mnemonicKey(btn.label)
        onActivated: btn.clicked()
    }
}
