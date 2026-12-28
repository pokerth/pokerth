import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import "qrc:/components/externallink.js" as ExtLink

// internetgamelogindialog.ui / internetGameLoginDialogImpl: registered user
// (name, password, remember) or guest; the login button needs both fields.
WDialog {
    id: dlg
    objectName: "internetGameLoginDialog"
    title: qsTranslate("internetGameLoginDialog", "Internet Game Login")
    width: 400; height: 220
    readonly property var cs: ClassicMode.settings

    FormLayout {
        id: formLayout
        form: "internetGameLoginDialog"
        window: dlg
        collectState: function(st) { st["label_createAnAccount"] = { text: label_createAnAccount.text } }
    }

    // internetGameLoginDialogImpl::exec()
    function start() {
        if (SettingsManager.readConfigInt("InternetLoginMode") === 0) {
            groupBox_reguser.checked = true
            checkBox_guest.checked = false
            lineEdit_username.text = SettingsManager.readConfigString("MyName")
            fillPassword()
        } else {
            checkBox_guest.checked = true
            guestToggled(true)
        }
        formLayout.relayout()
        open()
        if (groupBox_reguser.checked && lineEdit_password.text === "")
            lineEdit_password.forceActiveFocus()
        else lineEdit_username.forceActiveFocus()
    }
    function fillPassword() {
        if (SettingsManager.readConfigInt("InternetSavePassword")) {
            checkBox_rememberPassword.checked = true
            lineEdit_password.text = Qt.atob(SettingsManager.readConfigString("InternetLoginPassword"))
        } else {
            checkBox_rememberPassword.checked = false
            lineEdit_password.text = ""
        }
    }
    // regUserToggled(): back to the registered user
    function regToggled(on) {
        checkBox_guest.checked = !on
        if (on) {
            var remembered = SettingsManager.readConfigString("MyRememberedNameDuringGuestLogin")
            lineEdit_username.text = remembered !== "" ? remembered : SettingsManager.readConfigString("MyName")
            fillPassword()
        }
    }
    // guestUserToggled()
    function guestToggled(on) {
        groupBox_reguser.checked = !on
        if (on) {
            if (lineEdit_username.text !== "")
                cs.writeString("MyRememberedNameDuringGuestLogin", lineEdit_username.text)
            checkBox_rememberPassword.checked = false
            lineEdit_password.text = ""
            lineEdit_username.text = ""
            SettingsManager.saveConfig()
        }
    }
    readonly property bool loginEnabled: !groupBox_reguser.checked
                                         || (lineEdit_username.text !== "" && lineEdit_password.text !== "")

    // accept(): the name (or a random guest name) goes into MyName
    signal login(string name, string password, bool guest, bool remember)
    function doLogin() {
        if (!loginEnabled) return
        var name = lineEdit_username.text, guest = !groupBox_reguser.checked
        if (guest) {
            cs.writeInt("InternetLoginMode", 1)
            name = "Guest" + ("0000" + Math.floor(1 + Math.random() * 99999)).slice(-5)
            cs.writeString("MyName", name)
        } else {
            cs.writeInt("InternetLoginMode", 0)
            cs.writeString("MyName", name)
        }
        SettingsManager.saveConfig()
        login(name, lineEdit_password.text, guest, checkBox_rememberPassword.checked)
        accept()
    }

    WGroupBox {
        id: groupBox_reguser; objectName: "groupBox_reguser"
        x: 9; y: 9; width: 382; height: 120
        title: qsTranslate("internetGameLoginDialog", "Registered user")
        checkable: true
        onCheckedChanged: if (checked === checkBox_guest.checked) dlg.regToggled(checked)
        WLabel {
            id: label; objectName: "label"
            x: 9; y: 26; width: 80; height: 22
            text: qsTranslate("internetGameLoginDialog", "Username:")
        }
        WLineEdit {
            id: lineEdit_username; objectName: "lineEdit_username"
            x: 95; y: 26; width: 278; height: 22
            enabled: groupBox_reguser.checked
            onAccepted: lineEdit_password.forceActiveFocus()
        }
        WLabel {
            id: label_2; objectName: "label_2"
            x: 9; y: 54; width: 80; height: 22
            text: qsTranslate("internetGameLoginDialog", "Password:")
        }
        WLineEdit {
            id: lineEdit_password; objectName: "lineEdit_password"
            x: 95; y: 54; width: 278; height: 22
            enabled: groupBox_reguser.checked
            echoMode: TextInput.Password
            // A stored password is selected when the field gets the focus: typing
            // replaces it instead of adding to it. Not when the window or a menu
            // gives the focus back - that would select a half-typed password.
            // callLater: a mouse press places the cursor after the focus change.
            onActiveFocusChanged: if (activeFocus) Qt.callLater(selectOnFocus)
            function selectOnFocus() {
                if (activeFocus && focusReason !== Qt.ActiveWindowFocusReason
                        && focusReason !== Qt.PopupFocusReason)
                    selectAll()
            }
            onAccepted: dlg.doLogin()
        }
        WCheckBox {
            id: checkBox_rememberPassword; objectName: "checkBox_rememberPassword"
            x: 95; y: 82; width: 278; height: 20
            enabled: groupBox_reguser.checked
            text: qsTranslate("internetGameLoginDialog", "Remember password (not recommended)")
        }
    }
    WCheckBox {
        id: checkBox_guest; objectName: "checkBox_guest"
        x: 9; y: 135; width: 200; height: 20
        text: qsTranslate("internetGameLoginDialog", "Login as guest")
        onToggled: dlg.guestToggled(checked)
    }
    WLabel {
        id: label_createAnAccount; objectName: "label_createAnAccount"
        x: 9; y: 161; width: 200; height: 20
        textFormat: Text.RichText
        text: "<a href='https://create-gaming-account.pokerth.net'>" + qsTranslate("internetGameLoginDialogImpl", "Create new user account") + "</a>"
        onLinkActivated: function(link) { ExtLink.open(link) }
    }
    WPushButton {
        id: pushButton_login; objectName: "pushButton_login"
        x: 210; y: 187; width: 85; height: 24
        enabled: dlg.loginEnabled
        text: qsTranslate("internetGameLoginDialog", "Login")
        onClicked: dlg.doLogin()
    }
    WPushButton {
        id: pushButton_cancel; objectName: "pushButton_cancel"
        x: 301; y: 187; width: 85; height: 24
        text: qsTranslate("internetGameLoginDialog", "Cancel")
        onClicked: dlg.reject()
    }
}
