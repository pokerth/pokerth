import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "qrc:/components/externallink.js" as ExtLink

// Generated from the widget client (settingsdialog.ui, page "page_7") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_7"
    width: 567; height: 469
    // config bindings: [item, property, key, type] (settingsDialogImpl)
    bindings: [
        [lineEdit_internetGameName, "text", "InternetGameName", "string"],
        [comboBox_internetGameType, "currentIndex", "InternetGameType", "int"],
        [checkBox_UseInternetGamePassword, "checked", "UseInternetGamePassword", "int"],
        [checkBox_InetGame_AutoLeaveTheTableAfterGameFinished, "checked", "NetAutoLeaveGameAfterFinish", "int"],
        [checkBox_allowSpectators, "checked", "InternetGameAllowSpectators", "int"],
        [checkBox_InternetServerUseIpv6, "checked", "InternetServerUseIpv6", "int"],
        [checkBox_InternetServerUseTls, "checked", "InternetServerUseTls", "int"],
        [checkBox_InternetServerUseSctp, "checked", "InternetServerUseSctp", "int"],
        [lineEdit_InternetServerListAddress, "text", "InternetServerListAddress", "string"],
        [lineEdit_InternetServerAddress, "text", "InternetServerAddress", "string"],
        [lineEdit_InternetServerPassword, "text", "ServerPassword", "string"],
        [spinBox_InternetServerPort, "value", "InternetServerPort", "int"],
    ]
    property var ignoreList: []
    // settingsDialogImpl::prepareDialog()
    function load(inGame) {
        loadBindings()
        checkBox_useAvatarServer.checked = SettingsManager.readConfigInt("UseAvatarServer") !== 0
        lineEdit_avatarServerAddress.text = checkBox_useAvatarServer.checked ? SettingsManager.readConfigString("AvatarServerAddress") : ""
        lineEdit_InternetGamePassword.text = checkBox_UseInternetGamePassword.checked ? SettingsManager.readConfigString("InternetGamePassword") : ""
        var manual = SettingsManager.readConfigInt("InternetServerConfigMode") !== 0
        groupBox_manualServerConfig.checked = manual
        groupBox_automaticServerConfig.checked = !manual
        ignoreList = SettingsManager.readConfigStringList("PlayerIgnoreList")
        treeWidget_internetGameIgnoredPlayers.currentRow = -1
        checkBox_InternetServerUseIpv6.enabled = cs.hasIpv6()
        checkBox_InternetServerUseSctp.enabled = cs.hasSctp()
    }
    // isAccepted()
    function save() {
        saveBindings()
        var ok = true
        if (groupBox_automaticServerConfig.checked) {
            cs.writeInt("InternetServerConfigMode", 0)
            var url = lineEdit_InternetServerListAddress.text
            if (!(url.indexOf("/") >= 0 && url.indexOf(".") >= 0)) {
                warning(qsTranslate("settingsDialogImpl", "Settings Error"),
                        qsTranslate("settingsDialogImpl", "The entered server list address is not a valid URL.\nPlease enter a valid server list address!"))
                ok = false
            }
        } else {
            cs.writeInt("InternetServerConfigMode", 1)
        }
        cs.writeInt("UseAvatarServer", checkBox_useAvatarServer.checked ? 1 : 0)
        if (checkBox_useAvatarServer.checked)
            cs.writeString("AvatarServerAddress", lineEdit_avatarServerAddress.text)
        cs.writeString("InternetGamePassword", lineEdit_InternetGamePassword.text)
        cs.writeStringList("PlayerIgnoreList", ignoreList)
        return ok
    }
    // SCTP is hidden until SCTP support returns (settingsDialogImpl)
    function formState(st) {
        st["checkBox_InternetServerUseSctp"] = { visible: false }
        st["label_whatIsSctp"] = { visible: false }
    }
    WLabel {
        id: label_30; objectName: "label_30"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Internet Game Settings")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WLine {
        id: line_9; objectName: "line_9"
        x: 9; y: 29; width: 549; height: 3
    }
    WTabWidget {
        id: tabWidget_2; objectName: "tabWidget_2"
        x: 9; y: 38; width: 549; height: 287
        tabs: [qsTranslate("settingsDialog", "Server"), qsTranslate("settingsDialog", "Game"), qsTranslate("settingsDialog", "Ignored Players")]
        Item {
            id: tab_2; objectName: "tab_2"
            x: 2; y: 26; width: 545; height: 259
            WGroupBox {
                id: groupBox_automaticServerConfig; objectName: "groupBox_automaticServerConfig"
                x: 9; y: 9; width: 527; height: 85
                title: qsTranslate("settingsDialog", "Automatic Server Configuration URL")
                checkable: true; checked: true
                // toggleGroupBoxAutomaticServerConfig()
                onCheckedChanged: groupBox_manualServerConfig.checked = !checked
                parentColor: tabPaneColor
                WLabel {
                    id: label_18; objectName: "label_18"
                    x: 12; y: 29; width: 113; height: 49
                    text: qsTranslate("settingsDialog", "Serverlist Address:")
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                }
                WLineEdit {
                    id: lineEdit_InternetServerListAddress; objectName: "lineEdit_InternetServerListAddress"
                    x: 131; y: 42; width: 384; height: 22
                }
            }
            WGroupBox {
                id: groupBox_manualServerConfig; objectName: "groupBox_manualServerConfig"
                x: 9; y: 100; width: 527; height: 150
                title: qsTranslate("settingsDialog", "Manual Server Configuration")
                checkable: true; checked: false
                onCheckedChanged: groupBox_automaticServerConfig.checked = !checked
                parentColor: tabPaneColor
                WLabel {
                    id: label_37; objectName: "label_37"
                    x: 12; y: 88; width: 111; height: 22
                    text: qsTranslate("settingsDialog", "Server Password:")
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                }
                WLabel {
                    id: label_41; objectName: "label_41"
                    x: 12; y: 29; width: 111; height: 22
                    text: qsTranslate("settingsDialog", "Server Address:")
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                }
                WLineEdit {
                    id: lineEdit_InternetServerAddress; objectName: "lineEdit_InternetServerAddress"
                    x: 129; y: 29; width: 386; height: 22
                }
                WCheckBox {
                    id: checkBox_useAvatarServer; objectName: "checkBox_useAvatarServer"
                    x: 12; y: 117; width: 111; height: 20
                    text: qsTranslate("settingsDialog", "Avatar Server:")
                }
                WLabel {
                    id: label_31; objectName: "label_31"
                    x: 12; y: 57; width: 111; height: 25
                    text: qsTranslate("settingsDialog", "Server Port:")
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                }
                WSpinBox {
                    id: spinBox_InternetServerPort; objectName: "spinBox_InternetServerPort"
                    x: 129; y: 57; width: 386; height: 25
                    from: 80; to: 65535; stepSize: 1; value: 7234
                }
                WLineEdit {
                    id: lineEdit_avatarServerAddress; objectName: "lineEdit_avatarServerAddress"
                    enabled: checkBox_useAvatarServer.checked
                    x: 129; y: 116; width: 386; height: 22
                }
                WLineEdit {
                    id: lineEdit_InternetServerPassword; objectName: "lineEdit_InternetServerPassword"
                    x: 129; y: 88; width: 386; height: 22
                    echoMode: TextInput.Password
                }
            }
        }
        Item {
            id: tab_5; objectName: "tab_5"
            x: 2; y: 26; width: 545; height: 258
            WLabel {
                id: label_43; objectName: "label_43"
                x: 9; y: 9; width: 527; height: 28
                text: qsTranslate("settingsDialog", "<html><head><meta name=\"qrichtext\" content=\"1\" /><style type=\"text/css\">\np, li { white-space: pre-wrap; }\n</style></head><body style=\"font-weight:400; font-style:normal;\">\n<p style=\" margin-top:0px; margin-bottom:0px; margin-left:0px; margin-right:0px; -qt-block-indent:0; text-indent:0px;\"><span style=\" font-style:italic;\">Note: Default </span><span style=\" font-weight:600; font-style:italic;\">Game Settings</span><span style=\" font-style:italic;\"> like \"Maximum number of players\", \"Start Cash\" and \"Small Blind\" will be used </span><span style=\" font-weight:600; font-style:italic;\">from Network Game Settings.</span></p></body></html>")
                textFormat: Text.RichText
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
            }
            WLabel {
                id: label_23; objectName: "label_23"
                x: 9; y: 43; width: 124; height: 22
                text: qsTranslate("settingsDialog", "Default game name:")
                horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
            }
            WLineEdit {
                id: lineEdit_internetGameName; objectName: "lineEdit_internetGameName"
                x: 139; y: 43; width: 397; height: 22
            }
            WLabel {
                id: label_17; objectName: "label_17"
                x: 9; y: 71; width: 117; height: 24
                text: qsTranslate("settingsDialog", "Default game type:")
                horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
            }
            WComboBox {
                id: comboBox_internetGameType; objectName: "comboBox_internetGameType"
                x: 132; y: 71; width: 404; height: 24
                model: [qsTranslate("settingsDialog", "Standard"), qsTranslate("settingsDialog", "Registered players only"), qsTranslate("settingsDialog", "Invited players only"), qsTranslate("settingsDialog", "Ranking game")]
            }
            WCheckBox {
                id: checkBox_UseInternetGamePassword; objectName: "checkBox_UseInternetGamePassword"
                // clearInternetGamePassword()
                onToggled: if (!checked) lineEdit_InternetGamePassword.text = ""
                x: 9; y: 101; width: 237; height: 21
                text: qsTranslate("settingsDialog", "Use password for private game:")
                icon.source: "qrc:/gfx/lock.png"
            }
            WLineEdit {
                id: lineEdit_InternetGamePassword; objectName: "lineEdit_InternetGamePassword"
                enabled: checkBox_UseInternetGamePassword.checked
                x: 246; y: 101; width: 290; height: 22
                echoMode: TextInput.Password
            }
            WCheckBox {
                id: checkBox_InetGame_AutoLeaveTheTableAfterGameFinished; objectName: "checkBox_InetGame_AutoLeaveTheTableAfterGameFinished"
                x: 9; y: 129; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Automatically leave the table after the game finished")
            }
            WCheckBox {
                id: checkBox_allowSpectators; objectName: "checkBox_allowSpectators"
                x: 9; y: 155; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Allow spectators to watch the game")
                checked: true
            }
        }
        Item {
            id: tab_6; objectName: "tab_6"
            x: 2; y: 26; width: 545; height: 259
            WTreeWidget {
                id: treeWidget_internetGameIgnoredPlayers; objectName: "treeWidget_internetGameIgnoredPlayers"
                x: 9; y: 9; width: 527; height: 211
                headers: [qsTranslate("settingsDialog", "Player")]
                rows: page.ignoreList.map(function(n) { return { cols: [n] } })
            }
            WPushButton {
                id: pushButton_internetGameRemoveIgnoredPlayer; objectName: "pushButton_internetGameRemoveIgnoredPlayer"
                x: 9; y: 226; width: 527; height: 24
                text: qsTranslate("settingsDialog", "Remove Player")
                icon.source: "qrc:/gfx/list-remove.png"
                // removePlayerFromIgnoredPlayersList()
                onClicked: {
                    var r = treeWidget_internetGameIgnoredPlayers.currentRow
                    if (r < 0 || r >= page.ignoreList.length) return
                    var l = page.ignoreList.slice(); l.splice(r, 1); page.ignoreList = l
                    treeWidget_internetGameIgnoredPlayers.currentRow = -1
                }
            }
        }
    }
    WCheckBox {
        id: checkBox_InternetServerUseIpv6; objectName: "checkBox_InternetServerUseIpv6"
        x: 9; y: 331; width: 77; height: 20
        text: qsTranslate("settingsDialog", "Use IPv6")
    }
    WLabel {
        id: label_32; objectName: "label_32"
        x: 92; y: 331; width: 77; height: 20
        text: qsTranslate("settingsDialog", "<a href=\"http://en.wikipedia.org/wiki/Ipv6\">What is this?</a>")
        textFormat: Text.RichText
        onLinkActivated: function(link) { ExtLink.open(link) }
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WCheckBox {
        id: checkBox_InternetServerUseTls; objectName: "checkBox_InternetServerUseTls"
        x: 289; y: 331; width: 73; height: 20
        text: qsTranslate("settingsDialog", "Use TLS")
    }
    WLabel {
        id: label_whatIsTls; objectName: "label_whatIsTls"
        x: 368; y: 331; width: 77; height: 20
        text: qsTranslate("settingsDialog", "<a href=\"http://en.wikipedia.org/wiki/Transport_Layer_Security\">What is this?</a>")
        textFormat: Text.RichText
        onLinkActivated: function(link) { ExtLink.open(link) }
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WCheckBox {
        id: checkBox_InternetServerUseSctp; objectName: "checkBox_InternetServerUseSctp"
        visible: false
        x: 0; y: 0; width: 100; height: 30
        text: qsTranslate("settingsDialog", "Use SCTP")
    }
    WLabel {
        id: label_whatIsSctp; objectName: "label_whatIsSctp"
        visible: false
        x: 0; y: 0; width: 100; height: 30
        text: qsTranslate("settingsDialog", "<a href=\"http://en.wikipedia.org/wiki/Stream_Control_Transmission_Protocol\">What is this?</a>")
        textFormat: Text.RichText
        onLinkActivated: function(link) { ExtLink.open(link) }
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
}
