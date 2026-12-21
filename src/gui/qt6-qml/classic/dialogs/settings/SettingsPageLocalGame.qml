import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import ".."

// Generated from the widget client (settingsdialog.ui, page "page_2") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_2"
    width: 567; height: 469
    // config bindings: [item, property, key, type] (settingsDialogImpl)
    bindings: [
        [spinBox_quantityPlayers, "value", "NumberOfPlayers", "int"],
        [spinBox_startCash, "value", "StartCash", "int"],
        [spinBox_firstSmallBlind, "value", "FirstSmallBlind", "int"],
        [radioButton_raiseBlindsAtHands, "checked", "RaiseBlindsAtHands", "int"],
        [spinBox_raiseSmallBlindEveryHands, "value", "RaiseSmallBlindEveryHands", "int"],
        [radioButton_raiseBlindsAtMinutes, "checked", "RaiseBlindsAtMinutes", "int"],
        [spinBox_raiseSmallBlindEveryMinutes, "value", "RaiseSmallBlindEveryMinutes", "int"],
        [radioButton_alwaysDoubleBlinds, "checked", "AlwaysDoubleBlinds", "int"],
        [radioButton_manualBlindsOrder, "checked", "ManualBlindsOrder", "int"],
        [spinBox_gameSpeed, "value", "GameSpeed", "int"],
        [checkBox_pauseBetweenHands, "checked", "PauseBetweenHands", "int"],
        [checkBox_showGameSettingsDialogOnNewGame, "checked", "ShowGameSettingsDialogOnNewGame", "int"],
    ]

    // the manual blinds of settingsDialogImpl (myManualBlindsList, myAfterMB*)
    property var mb: ({ blinds: [], afterDouble: true, afterRaise: false, afterRaiseValue: 0, afterStay: false })
    function loadManualBlinds() {
        mb = { blinds: Array.from(SettingsManager.readConfigIntList("ManualBlindsList"), Number),
               afterDouble: SettingsManager.readConfigInt("AfterMBAlwaysDoubleBlinds") !== 0,
               afterRaise: SettingsManager.readConfigInt("AfterMBAlwaysRaiseAbout") !== 0,
               afterRaiseValue: SettingsManager.readConfigInt("AfterMBAlwaysRaiseValue"),
               afterStay: SettingsManager.readConfigInt("AfterMBStayAtLastBlind") !== 0 }
    }
    function saveManualBlinds() {
        cs.writeIntList("ManualBlindsList", mb.blinds)
        cs.writeInt("AfterMBAlwaysDoubleBlinds", mb.afterDouble ? 1 : 0)
        cs.writeInt("AfterMBAlwaysRaiseAbout", mb.afterRaise ? 1 : 0)
        cs.writeInt("AfterMBAlwaysRaiseValue", mb.afterRaiseValue)
        cs.writeInt("AfterMBStayAtLastBlind", mb.afterStay ? 1 : 0)
    }
    // setFirstSmallBlindMargin(): with a manual list the first small blind
    // must not exceed its first element
    function firstSmallBlindMargin() {
        if (radioButton_manualBlindsOrder.checked && mb.blinds.length > 0) {
            var first = Math.min.apply(null, mb.blinds.map(Number))
            if (spinBox_firstSmallBlind.value > first)
                warning(qsTranslate("settingsDialogImpl", "Blinds Error"),
                        qsTranslate("settingsDialogImpl", "The first element in your manual-blinds-list \nis smaller than current first-small-blind!\nThis first-small-blind-value will be set to maximum allowed value."))
            spinBox_firstSmallBlind.to = first
        } else {
            spinBox_firstSmallBlind.to = 9999
        }
    }
    function editManualBlinds() {
        var v = Object.assign({}, mb); v.firstSmallBlind = spinBox_firstSmallBlind.value
        manualBlindsDialog.edit(v, function(r) { page.mb = r; page.firstSmallBlindMargin() })
    }
    ManualBlindsOrderDialog { id: manualBlindsDialog }
    function load(inGame) {
        loadBindings()
        comboBox_botStrength.currentIndex = SettingsManager.readConfigInt("EngineVersion") >= 4 ? 1 : 0
        loadManualBlinds()
        firstSmallBlindMargin()
    }
    function save() {
        saveBindings()
        cs.writeInt("EngineVersion", comboBox_botStrength.currentIndex === 1 ? 4 : 0)
        saveManualBlinds()
        return true
    }
    WLabel {
        id: label_5; objectName: "label_5"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Local Game Settings")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WLine {
        id: line_3; objectName: "line_3"
        x: 9; y: 29; width: 549; height: 3
    }
    WLabel {
        id: label_4; objectName: "label_4"
        x: 9; y: 38; width: 272; height: 25
        text: qsTranslate("settingsDialog", "Number of players:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_quantityPlayers; objectName: "spinBox_quantityPlayers"
        x: 287; y: 38; width: 271; height: 25
        from: 2; to: 10; stepSize: 1; value: 10
    }
    WLabel {
        id: label_2; objectName: "label_2"
        x: 9; y: 69; width: 272; height: 25
        text: qsTranslate("settingsDialog", "Start Cash:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_startCash; objectName: "spinBox_startCash"
        x: 287; y: 69; width: 271; height: 25
        from: 1000; to: 1000000; stepSize: 50; value: 5000
        prefix: qsTranslate("settingsDialog", "$")
    }
    WLabel {
        id: label_3; objectName: "label_3"
        x: 9; y: 100; width: 272; height: 25
        text: qsTranslate("settingsDialog", "First small blind:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_firstSmallBlind; objectName: "spinBox_firstSmallBlind"
        x: 287; y: 100; width: 271; height: 25
        from: 5; to: 9999; stepSize: 1; value: 10
        prefix: qsTranslate("settingsDialog", "$")
    }
    WGroupBox {
        id: groupBox_6; objectName: "groupBox_6"
        x: 9; y: 131; width: 272; height: 106
        title: qsTranslate("settingsDialog", "Raise blinds:")
        WRadioButton {
            id: radioButton_raiseBlindsAtHands; objectName: "radioButton_raiseBlindsAtHands"
            x: 12; y: 22; width: 63; height: 20
            text: qsTranslate("settingsDialog", "Every:")
            checked: true
        }
        WSpinBox {
            id: spinBox_raiseSmallBlindEveryHands; objectName: "spinBox_raiseSmallBlindEveryHands"
            x: 81; y: 20; width: 49; height: 25
            from: 1; to: 99; stepSize: 1; value: 8
        }
        WLabel {
            id: label_47; objectName: "label_47"
            x: 136; y: 20; width: 124; height: 25
            text: qsTranslate("settingsDialog", "hands")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WRadioButton {
            id: radioButton_raiseBlindsAtMinutes; objectName: "radioButton_raiseBlindsAtMinutes"
            x: 12; y: 53; width: 63; height: 20
            text: qsTranslate("settingsDialog", "Every:")
        }
        WSpinBox {
            id: spinBox_raiseSmallBlindEveryMinutes; objectName: "spinBox_raiseSmallBlindEveryMinutes"
            x: 81; y: 51; width: 49; height: 25
            from: 1; to: 99; stepSize: 1; value: 5
        }
        WLabel {
            id: label_50; objectName: "label_50"
            x: 136; y: 51; width: 124; height: 25
            text: qsTranslate("settingsDialog", "minutes")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
    }
    WGroupBox {
        id: groupBox_7; objectName: "groupBox_7"
        x: 287; y: 131; width: 271; height: 106
        title: qsTranslate("settingsDialog", "Raise mode:")
        WRadioButton {
            id: radioButton_alwaysDoubleBlinds; objectName: "radioButton_alwaysDoubleBlinds"
            x: 12; y: 20; width: 247; height: 20
            text: qsTranslate("settingsDialog", "Always double blinds")
            checked: true
        }
        WRadioButton {
            id: radioButton_manualBlindsOrder; objectName: "radioButton_manualBlindsOrder"
            onToggled: page.firstSmallBlindMargin()
            x: 12; y: 46; width: 247; height: 20
            text: qsTranslate("settingsDialog", "Manual blinds order:")
        }
        WPushButton {
            id: pushButton_editManualBlindsOrder; objectName: "pushButton_editManualBlindsOrder"
            enabled: radioButton_manualBlindsOrder.checked
            onClicked: page.editManualBlinds()
            x: 12; y: 72; width: 247; height: 22
            text: qsTranslate("settingsDialog", "Edit ...")
        }
    }
    WLabel {
        id: label; objectName: "label"
        x: 9; y: 243; width: 272; height: 25
        text: qsTranslate("settingsDialog", "Game Speed:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WSpinBox {
        id: spinBox_gameSpeed; objectName: "spinBox_gameSpeed"
        x: 287; y: 243; width: 271; height: 25
        from: 1; to: 11; stepSize: 1; value: 4
    }
    WCheckBox {
        id: checkBox_pauseBetweenHands; objectName: "checkBox_pauseBetweenHands"
        x: 9; y: 274; width: 549; height: 20
        text: qsTranslate("settingsDialog", "Pause between hands (press \"start\" button to go on)")
    }
    WCheckBox {
        id: checkBox_showGameSettingsDialogOnNewGame; objectName: "checkBox_showGameSettingsDialogOnNewGame"
        x: 9; y: 300; width: 549; height: 20
        text: qsTranslate("settingsDialog", "Show game settings dialog on every new game")
        checked: true
    }
    WLabel {
        id: label_botStrength; objectName: "label_botStrength"
        x: 9; y: 326; width: 272; height: 22
        text: qsTranslate("settingsDialog", "Computer player strength:")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
    WComboBox {
        id: comboBox_botStrength; objectName: "comboBox_botStrength"
        x: 287; y: 326; width: 271; height: 22
        model: [qsTranslate("settingsDialog", "Classic"), qsTranslate("settingsDialog", "Strong")]
    }
    WLabel {
        id: label_botStrengthHint; objectName: "label_botStrengthHint"
        x: 9; y: 354; width: 549; height: 28
        text: qsTranslate("settingsDialog", "Applies to local games. In network games the server decides how strong its computer players are.")
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
}
