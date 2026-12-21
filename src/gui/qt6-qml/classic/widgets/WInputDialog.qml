import QtQuick
import QtQuick.Controls.Fusion

// QInputDialog::getText() / changeContentDialog: a message, a line edit
// (optionally a password), OK/Cancel.
//   dlg.ask(title, label, password, function(text) { ... }, initialText, maxLength)
WDialog {
    id: dlg
    readonly property int boxHeight: edit.y + edit.height + 9 + 24 + 9
    width: 380; height: boxHeight
    minimumWidth: 380; minimumHeight: boxHeight
    property var callback: null
    function ask(title, label, password, cb, initialText, maxLength) {
        dlg.title = title; prompt.text = label
        edit.echoMode = password ? TextInput.Password : TextInput.Normal
        edit.maximumLength = maxLength || 32767
        edit.text = initialText || ""; callback = cb
        open(); edit.forceActiveFocus(); edit.selectAll()
    }
    onAccepted: if (callback) callback(edit.text)
    WLabel { id: prompt; x: 9; y: 9; width: parent.width - 18; height: implicitHeight; wrapMode: Text.WordWrap }
    WLineEdit { id: edit; x: 9; y: prompt.y + prompt.height + 8; width: parent.width - 18; height: 22
                onAccepted: dlg.accept() }
    WDialogButtonBox {
        x: dlg.width - width - 9; y: dlg.height - height - 9
        onAccepted: dlg.accept()
        onRejected: dlg.reject()
    }
}
