import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import ".."
import "qrc:/components/externallink.js" as ExtLink

// Generated from the widget client (settingsdialog.ui, page "page_4") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_4"
    width: 567; height: 469
    // config bindings: [item, property, key, type] (settingsDialogImpl)
    bindings: [
        [spinBox_netQuantityPlayers, "value", "NetNumberOfPlayers", "int"],
        [spinBox_netStartCash, "value", "NetStartCash", "int"],
        [spinBox_netFirstSmallBlind, "value", "NetFirstSmallBlind", "int"],
        [radioButton_netRaiseBlindsAtHands, "checked", "NetRaiseBlindsAtHands", "int"],
        [spinBox_netRaiseSmallBlindEveryHands, "value", "NetRaiseSmallBlindEveryHands", "int"],
        [radioButton_netRaiseBlindsAtMinutes, "checked", "NetRaiseBlindsAtMinutes", "int"],
        [spinBox_netRaiseSmallBlindEveryMinutes, "value", "NetRaiseSmallBlindEveryMinutes", "int"],
        [radioButton_netAlwaysDoubleBlinds, "checked", "NetAlwaysDoubleBlinds", "int"],
        [radioButton_netManualBlindsOrder, "checked", "NetManualBlindsOrder", "int"],
        [spinBox_netDelayBetweenHands, "value", "NetDelayBetweenHands", "int"],
        [spinBox_netTimeOutPlayerAction, "value", "NetTimeOutPlayerAction", "int"],
        [spinBox_serverPort, "value", "ServerPort", "int"],
        [checkBox_useIpv6, "checked", "ServerUseIpv6", "int"],
        [checkBox_useSctp, "checked", "ServerUseSctp", "int"],
    ]

    // the manual blinds of settingsDialogImpl (myNetManualBlindsList, myNetAfterMB*)
    property var mb: ({ blinds: [], afterDouble: true, afterRaise: false, afterRaiseValue: 0, afterStay: false })
    function loadManualBlinds() {
        mb = { blinds: Array.from(SettingsManager.readConfigIntList("NetManualBlindsList"), Number),
               afterDouble: SettingsManager.readConfigInt("NetAfterMBAlwaysDoubleBlinds") !== 0,
               afterRaise: SettingsManager.readConfigInt("NetAfterMBAlwaysRaiseAbout") !== 0,
               afterRaiseValue: SettingsManager.readConfigInt("NetAfterMBAlwaysRaiseValue"),
               afterStay: SettingsManager.readConfigInt("NetAfterMBStayAtLastBlind") !== 0 }
    }
    function saveManualBlinds() {
        cs.writeIntList("NetManualBlindsList", mb.blinds)
        cs.writeInt("NetAfterMBAlwaysDoubleBlinds", mb.afterDouble ? 1 : 0)
        cs.writeInt("NetAfterMBAlwaysRaiseAbout", mb.afterRaise ? 1 : 0)
        cs.writeInt("NetAfterMBAlwaysRaiseValue", mb.afterRaiseValue)
        cs.writeInt("NetAfterMBStayAtLastBlind", mb.afterStay ? 1 : 0)
    }
    // setFirstSmallBlindMargin(): with a manual list the first small blind
    // must not exceed its first element
    function firstSmallBlindMargin() {
        if (radioButton_netManualBlindsOrder.checked && mb.blinds.length > 0) {
            var first = Math.min.apply(null, mb.blinds.map(Number))
            if (spinBox_netFirstSmallBlind.value > first)
                warning(qsTranslate("settingsDialogImpl", "Blinds Error"),
                        qsTranslate("settingsDialogImpl", "The first element in your manual-blinds-list \nis smaller than current first-small-blind!\nThis first-small-blind-value will be set to maximum allowed value."))
            spinBox_netFirstSmallBlind.to = first
        } else {
            spinBox_netFirstSmallBlind.to = 9999
        }
    }
    function editManualBlinds() {
        var v = Object.assign({}, mb); v.firstSmallBlind = spinBox_netFirstSmallBlind.value
        manualBlindsDialog.edit(v, function(r) { page.mb = r; page.firstSmallBlindMargin() })
    }
    ManualBlindsOrderDialog { id: manualBlindsDialog }
    function load(inGame) {
        loadBindings()
        checkBox_useIpv6.enabled = cs.hasIpv6()
        checkBox_useSctp.enabled = cs.hasSctp()
        loadManualBlinds()
        firstSmallBlindMargin()
    }
    function save() {
        saveBindings()
        saveManualBlinds()
        return true
    }
    WLabel {
        id: label_34; objectName: "label_34"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Network Game Settings")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WLine {
        id: line_5; objectName: "line_5"
        x: 9; y: 29; width: 549; height: 3
    }
    WLabel {
        id: label_15; objectName: "label_15"
        x: 9; y: 38; width: 272; height: 25
        text: qsTranslate("settingsDialog", "Maximum number of players:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_netQuantityPlayers; objectName: "spinBox_netQuantityPlayers"
        x: 287; y: 38; width: 271; height: 25
        from: 2; to: 10; stepSize: 1; value: 10
    }
    WLabel {
        id: label_13; objectName: "label_13"
        x: 9; y: 69; width: 272; height: 25
        text: qsTranslate("settingsDialog", "Start Cash:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_netStartCash; objectName: "spinBox_netStartCash"
        x: 287; y: 69; width: 271; height: 25
        from: 1000; to: 1000000; stepSize: 50; value: 3000
        prefix: qsTranslate("settingsDialog", "$")
    }
    WLabel {
        id: label_35; objectName: "label_35"
        x: 9; y: 100; width: 272; height: 25
        text: qsTranslate("settingsDialog", "First small blind:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_netFirstSmallBlind; objectName: "spinBox_netFirstSmallBlind"
        x: 287; y: 100; width: 271; height: 25
        from: 5; to: 9999; stepSize: 1; value: 10
        prefix: qsTranslate("settingsDialog", "$")
    }
    WGroupBox {
        id: groupBox_8; objectName: "groupBox_8"
        x: 9; y: 131; width: 272; height: 93
        title: qsTranslate("settingsDialog", "Raise blinds:")
        WRadioButton {
            id: radioButton_netRaiseBlindsAtHands; objectName: "radioButton_netRaiseBlindsAtHands"
            x: 9; y: 22; width: 63; height: 20
            text: qsTranslate("settingsDialog", "Every:")
            checked: true
        }
        WSpinBox {
            id: spinBox_netRaiseSmallBlindEveryHands; objectName: "spinBox_netRaiseSmallBlindEveryHands"
            x: 78; y: 20; width: 49; height: 25
            from: 1; to: 99; stepSize: 1; value: 8
        }
        WLabel {
            id: label_51; objectName: "label_51"
            x: 133; y: 20; width: 130; height: 25
            text: qsTranslate("settingsDialog", "hands")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WRadioButton {
            id: radioButton_netRaiseBlindsAtMinutes; objectName: "radioButton_netRaiseBlindsAtMinutes"
            x: 9; y: 51; width: 63; height: 20
            text: qsTranslate("settingsDialog", "Every:")
        }
        WSpinBox {
            id: spinBox_netRaiseSmallBlindEveryMinutes; objectName: "spinBox_netRaiseSmallBlindEveryMinutes"
            x: 78; y: 49; width: 49; height: 25
            from: 1; to: 99; stepSize: 1; value: 5
        }
        WLabel {
            id: label_52; objectName: "label_52"
            x: 133; y: 49; width: 130; height: 25
            text: qsTranslate("settingsDialog", "minutes")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
    }
    WGroupBox {
        id: groupBox_9; objectName: "groupBox_9"
        x: 287; y: 131; width: 271; height: 93
        title: qsTranslate("settingsDialog", "Raise mode:")
        WRadioButton {
            id: radioButton_netAlwaysDoubleBlinds; objectName: "radioButton_netAlwaysDoubleBlinds"
            x: 9; y: 20; width: 253; height: 20
            text: qsTranslate("settingsDialog", "Always double blinds")
            checked: true
        }
        WRadioButton {
            id: radioButton_netManualBlindsOrder; objectName: "radioButton_netManualBlindsOrder"
            onToggled: page.firstSmallBlindMargin()
            x: 9; y: 42; width: 253; height: 20
            text: qsTranslate("settingsDialog", "Manual blinds order:")
        }
        WPushButton {
            id: pushButton_netEditManualBlindsOrder; objectName: "pushButton_netEditManualBlindsOrder"
            enabled: radioButton_netManualBlindsOrder.checked
            onClicked: page.editManualBlinds()
            x: 9; y: 64; width: 253; height: 22
            text: qsTranslate("settingsDialog", "Edit ...")
        }
    }
    WLabel {
        id: label_36; objectName: "label_36"
        x: 9; y: 230; width: 272; height: 25
        text: qsTranslate("settingsDialog", "Delay between hands:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_netDelayBetweenHands; objectName: "spinBox_netDelayBetweenHands"
        x: 287; y: 230; width: 271; height: 25
        from: 5; to: 20; stepSize: 1; value: 7
        suffix: qsTranslate("settingsDialog", " s")
    }
    WLabel {
        id: label_40; objectName: "label_40"
        x: 9; y: 261; width: 272; height: 25
        text: qsTranslate("settingsDialog", "Timeout for player action:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_netTimeOutPlayerAction; objectName: "spinBox_netTimeOutPlayerAction"
        x: 287; y: 261; width: 271; height: 25
        from: 5; to: 60; stepSize: 1; value: 20
        suffix: qsTranslate("settingsDialog", " s")
    }
    WGroupBox {
        id: groupBox_2; objectName: "groupBox_2"
        x: 9; y: 292; width: 549; height: 118
        title: qsTranslate("settingsDialog", "Network Server Settings")
        WLabel {
            id: label_16; objectName: "label_16"
            x: 12; y: 29; width: 71; height: 25
            text: qsTranslate("settingsDialog", "Server Port:")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WSpinBox {
            id: spinBox_serverPort; objectName: "spinBox_serverPort"
            x: 89; y: 29; width: 448; height: 25
            from: 80; to: 65535; stepSize: 1; value: 7234
        }
        WCheckBox {
            id: checkBox_useIpv6; objectName: "checkBox_useIpv6"
            x: 12; y: 60; width: 260; height: 20
            text: qsTranslate("settingsDialog", "Use IPv6")
        }
        WLabel {
            id: label_22; objectName: "label_22"
            x: 278; y: 60; width: 259; height: 20
            text: qsTranslate("settingsDialog", "<a href=\"http://en.wikipedia.org/wiki/Ipv6\">What is this?</a>")
            textFormat: Text.RichText
            onLinkActivated: function(link) { ExtLink.open(link) }
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WCheckBox {
            id: checkBox_useSctp; objectName: "checkBox_useSctp"
            x: 12; y: 86; width: 260; height: 20
            text: qsTranslate("settingsDialog", "Use SCTP")
        }
        WLabel {
            id: label_24; objectName: "label_24"
            x: 278; y: 86; width: 259; height: 20
            text: qsTranslate("settingsDialog", "<a href=\"http://en.wikipedia.org/wiki/Stream_Control_Transmission_Protocol\">What is this?</a>")
            textFormat: Text.RichText
            onLinkActivated: function(link) { ExtLink.open(link) }
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
    }
}
