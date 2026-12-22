import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import "qrc:/components/externallink.js" as ExtLink

// joinnetworkgamedialog.ui / joinNetworkGameDialogImpl: address, port, IPv6,
// SCTP and the server profiles (<UserDataDir>/serverprofiles.xml, kept by
// NetworkGame).
WDialog {
    id: dlg
    objectName: "joinNetworkGameDialog"
    title: qsTranslate("joinNetworkGameDialog", "Join Network Game")
    width: 614; height: 458

    function tr(s) { return qsTranslate("joinNetworkGameDialog", s) }
    function trImpl(s) { return qsTranslate("joinNetworkGameDialogImpl", s) }

    readonly property bool noWriteAccess: SettingsManager.readConfigInt("CLA_NoWriteAccess") !== 0

    FormLayout { id: formLayout; form: "joinNetworkGameDialog"; window: dlg }

    // exec()
    function start() {
        spinBox_port.value = parseInt(SettingsManager.readConfigString("ServerPort")) || NetworkGame.defaultPort()
        pushButton_delete.enabled = false
        checkBox_ipv6.enabled = ClassicMode.settings.hasIpv6()
        checkBox_sctp.enabled = ClassicMode.settings.hasSctp()
        if (!noWriteAccess) fillList()
        formLayout.relayout()
        open()
        lineEdit_ipAddress.forceActiveFocus()
    }
    // fillServerProfileList(): Name, Address, Port, IPv6 (the SCTP column stays empty)
    property var profiles: []
    function fillList() {
        NetworkGame.refreshProfiles()
        var l = NetworkGame.serverProfiles.slice()
        // setSortingEnabled(true): the default indicator, descending
        l.sort(function(a, b) { return b.name.localeCompare(a.name) })
        profiles = l
        treeWidget.rows = l.map(function(p) {
            return { cols: [p.name, p.address, String(p.port), p.ipv6 ? "yes" : "no", ""] }
        })
        treeWidget.currentRow = -1
    }
    // itemFillForm()
    function fillForm(row) {
        var p = profiles[row]
        if (!p) return
        lineEdit_profileName.text = p.name
        lineEdit_ipAddress.text = p.address
        spinBox_port.value = p.port
        checkBox_ipv6.checked = p.ipv6
        checkBox_sctp.checked = p.sctp
        pushButton_delete.enabled = true
    }
    // saveServerProfile(): an existing name is overwritten after asking
    function saveProfile() {
        var name = lineEdit_profileName.text
        if (name === "") return
        for (var i = 0; i < profiles.length; ++i) {
            if (profiles[i].name === name) {
                confirmOverwrite.text = trImpl("A profile with the name %1 already exists.\nWould you like to overwrite it?").arg(name)
                confirmOverwrite.open()
                return
            }
        }
        writeProfile()
    }
    function writeProfile() {
        NetworkGame.saveProfile(lineEdit_profileName.text, lineEdit_ipAddress.text, spinBox_port.value,
                                checkBox_ipv6.checked, checkBox_sctp.checked)
        fillList()
    }
    function deleteProfile() {
        var p = profiles[treeWidget.currentRow]
        if (p) NetworkGame.deleteProfile(p.name)
        fillList()
        pushButton_delete.enabled = false
    }
    // the values for startWindowImpl::callJoinNetworkGameDialog()
    function values() {
        return { address: lineEdit_ipAddress.text, port: spinBox_port.value,
                 ipv6: checkBox_ipv6.checked, sctp: checkBox_sctp.checked }
    }
    function tryConnect() { if (lineEdit_ipAddress.text !== "") accept() }
    Shortcut { sequences: ["Return", "Enter"]; enabled: dlg.active; onActivated: dlg.tryConnect() }

    WPushButton {
        id: pushButton_connect; objectName: "pushButton_connect"
        text: dlg.tr("Connect")
        enabled: lineEdit_ipAddress.text !== ""   // connectButtonTest()
        onClicked: dlg.tryConnect()
    }
    WPushButton {
        id: pushButton_close; objectName: "pushButton_close"
        text: dlg.tr("Close")
        onClicked: dlg.reject()
    }
    WGroupBox {
        id: groupBox; objectName: "groupBox"
        title: dlg.tr("Connect to Network Game")
        WLabel { id: label_4; objectName: "label_4"; text: dlg.tr("Profile Name:") }
        WLineEdit {
            id: lineEdit_profileName; objectName: "lineEdit_profileName"
            text: "myServerProfile1"
            // the name is the XML tag of the profile
            validator: RegularExpressionValidator { regularExpression: /[A-Za-z][A-Za-z0-9]*/ }
        }
        WLabel { id: label; objectName: "label"; text: dlg.tr("IP Address / Domain Name:") }
        WLineEdit {
            id: lineEdit_ipAddress; objectName: "lineEdit_ipAddress"
            onEditingFinished: text = text.replace(/ /g, "")   // checkIp()
        }
        WLabel { id: label_2; objectName: "label_2"; text: dlg.tr("Port:") }
        WSpinBox { id: spinBox_port; objectName: "spinBox_port"; from: 80; to: 65535; value: 7234 }
        WCheckBox { id: checkBox_ipv6; objectName: "checkBox_ipv6"; text: dlg.tr("Use IPv6") }
        WLabel {
            id: label_5; objectName: "label_5"
            textFormat: Text.RichText
            text: ClassicMode.forms.text("joinNetworkGameDialog", "label_5")
            onLinkActivated: function(link) { ExtLink.open(link) }
        }
        WCheckBox { id: checkBox_sctp; objectName: "checkBox_sctp"; text: dlg.tr("Use SCTP") }
        WLabel {
            id: label_6; objectName: "label_6"
            textFormat: Text.RichText
            text: ClassicMode.forms.text("joinNetworkGameDialog", "label_6")
            onLinkActivated: function(link) { ExtLink.open(link) }
        }
        WGroupBox {
            id: groupBox_2; objectName: "groupBox_2"
            title: dlg.tr("Server Profiles")
            parentColor: groupBox.fillColor
            WTreeWidget {
                id: treeWidget; objectName: "treeWidget"
                enabled: !dlg.noWriteAccess
                headers: [dlg.tr("Name"), dlg.tr("Address"), dlg.tr("Port"), dlg.tr("IPv6"), dlg.tr("SCTP")]
                resizeToContents: true
                sortAscending: false
                onActivated: function(row) { dlg.fillForm(row) }
                onCurrentRowChanged: if (currentRow >= 0) dlg.fillForm(currentRow)
            }
            WPushButton {
                id: pushButton_save; objectName: "pushButton_save"
                text: dlg.tr("Save")
                highlighted: true       // the dialog's default (first autoDefault) button
                enabled: !dlg.noWriteAccess
                onClicked: dlg.saveProfile()
            }
            WPushButton {
                id: pushButton_delete; objectName: "pushButton_delete"
                text: dlg.tr("Delete")
                enabled: false
                onClicked: dlg.deleteProfile()
            }
        }
    }

    WMessageBox {
        id: confirmOverwrite
        title: qsTranslate("joinNetworkGameDialogImpl", "Save Server Profile Error")
        iconSource: "image://classicicon/warning"
        buttons: ["yes", "no"]
        onAccepted: dlg.writeProfile()
    }
}
