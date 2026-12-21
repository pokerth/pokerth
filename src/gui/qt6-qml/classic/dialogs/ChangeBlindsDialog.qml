import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"

// changecompleteblindsdialog.ui / changeCompleteBlindsDialogImpl
// (geometry from the widget client). Filled from the config by load(),
// values() returns the settings under their config keys – they override
// the stored blinds for one local game and are not saved.
WDialog {
    id: dlg
    objectName: "changeCompleteBlindsDialog"
    title: qsTranslate("changeCompleteBlindsDialog", "Change Blinds Settings")
    width: 454; height: 397
    minimumWidth: 454; minimumHeight: 397

    property var blinds: []
    // "" = the local game keys, "Net" = the network game keys (createInternetGameDialog)
    property string keyPrefix: ""
    // createInternetGameDialogImpl: fixed values (ranking game, community
    // template) – raiseOnHands, everyHands, everyMinutes, firstSmallBlind, blinds
    function apply(p) {
        firstSB.value = p.firstSmallBlind
        atHands.checked = p.raiseOnHands; atMinutes.checked = !p.raiseOnHands
        everyHands.value = p.raiseEveryHands
        if (p.raiseEveryMinutes !== undefined) everyMinutes.value = p.raiseEveryMinutes
        var bl = p.blinds || []
        alwaysDouble.checked = bl.length === 0; manualOrder.checked = bl.length > 0
        blinds = sorted(bl)
        if (bl.length > 0) { afterDouble.checked = true; afterRaise.checked = false; afterStay.checked = false }
        input.from = firstSB.value + 1
    }

    // newGameDialogImpl::exec(): fill from the config
    function load() {
        firstSB.value = SettingsManager.readConfigInt(keyPrefix + "FirstSmallBlind")
        atHands.checked = SettingsManager.readConfigInt(keyPrefix + "RaiseBlindsAtHands") !== 0
        atMinutes.checked = SettingsManager.readConfigInt(keyPrefix + "RaiseBlindsAtMinutes") !== 0
        everyHands.value = SettingsManager.readConfigInt(keyPrefix + "RaiseSmallBlindEveryHands")
        everyMinutes.value = SettingsManager.readConfigInt(keyPrefix + "RaiseSmallBlindEveryMinutes")
        alwaysDouble.checked = SettingsManager.readConfigInt(keyPrefix + "AlwaysDoubleBlinds") !== 0
        manualOrder.checked = SettingsManager.readConfigInt(keyPrefix + "ManualBlindsOrder") !== 0
        blinds = sorted(SettingsManager.readConfigIntList(keyPrefix + "ManualBlindsList"))
        list.currentRow = -1
        input.from = firstSB.value + 1
        afterDouble.checked = SettingsManager.readConfigInt(keyPrefix + "AfterMBAlwaysDoubleBlinds") !== 0
        afterRaise.checked = SettingsManager.readConfigInt(keyPrefix + "AfterMBAlwaysRaiseAbout") !== 0
        afterRaiseValue.value = SettingsManager.readConfigInt(keyPrefix + "AfterMBAlwaysRaiseValue")
        afterStay.checked = SettingsManager.readConfigInt(keyPrefix + "AfterMBStayAtLastBlind") !== 0
    }
    // QSpinBox::setValue() leaves the cursor at the start
    onVisibleChanged: if (visible) { firstSB.forceActiveFocus(); firstSB.contentItem.cursorPosition = 0 }
    function values() {
        return {
            FirstSmallBlind: firstSB.value,
            RaiseBlindsAtHands: atHands.checked ? 1 : 0,
            RaiseBlindsAtMinutes: atHands.checked ? 0 : 1,
            RaiseSmallBlindEveryHands: everyHands.value,
            RaiseSmallBlindEveryMinutes: everyMinutes.value,
            AlwaysDoubleBlinds: alwaysDouble.checked ? 1 : 0,
            ManualBlindsOrder: alwaysDouble.checked ? 0 : 1,
            ManualBlindsList: blinds.slice(),
            AfterMBAlwaysDoubleBlinds: afterDouble.checked ? 1 : 0,
            AfterMBAlwaysRaiseAbout: afterRaise.checked ? 1 : 0,
            AfterMBAlwaysRaiseValue: afterRaiseValue.value,
            AfterMBStayAtLastBlind: afterStay.checked ? 1 : 0
        }
    }
    function sorted(l) {
        var a = []
        for (var i = 0; i < l.length; ++i) a.push(Number(l[i]))
        return a.sort(function(x, y) { return x - y })
    }
    // addBlindValueToList / removeBlindFromList
    function addBlind() {
        if (blinds.length === 30) {
            msg.warning(qsTranslate("changeCompleteBlindsDialogImpl", "Manual Blinds Order"),
                        qsTranslate("changeCompleteBlindsDialogImpl", "You cannot set more than 30 manual blinds."))
            return
        }
        var a = blinds.slice(); a.push(input.value); blinds = sorted(a)
    }
    function removeBlind() {
        if (list.currentRow < 0 || list.currentRow >= blinds.length) return
        var a = blinds.slice(); a.splice(list.currentRow, 1); blinds = a
        list.currentRow = -1
    }

    WLabel { x: 11; y: 11; width: 213; height: 25; text: qsTranslate("changeCompleteBlindsDialog", "First small blind:") }
    WSpinBox { id: firstSB; objectName: "spinBox_firstSmallBlind"; x: 230; y: 11; width: 213; height: 25
               from: 5; to: 20000; focus: true
               onValueModified: input.from = value + 1 }

    WGroupBox {
        x: 11; y: 42; width: 213; height: 88
        title: qsTranslate("changeCompleteBlindsDialog", "Raise blinds:")
        WRadioButton { id: atHands; x: 12; y: 22; width: 63; height: 20; checked: true
                       text: qsTranslate("changeCompleteBlindsDialog", "Every:") }
        WSpinBox { id: everyHands; x: 81; y: 20; width: 49; height: 25; from: 1; to: 99 }
        WLabel { x: 136; y: 20; width: 65; height: 25; text: qsTranslate("changeCompleteBlindsDialog", "hands") }
        WRadioButton { id: atMinutes; x: 12; y: 53; width: 63; height: 20
                       text: qsTranslate("changeCompleteBlindsDialog", "Every:") }
        WSpinBox { id: everyMinutes; x: 81; y: 51; width: 49; height: 25; from: 1; to: 99 }
        WLabel { x: 136; y: 51; width: 65; height: 25; text: qsTranslate("changeCompleteBlindsDialog", "minutes") }
    }

    WGroupBox {
        x: 230; y: 42; width: 213; height: 88
        title: qsTranslate("changeCompleteBlindsDialog", "Raise mode:")
        WRadioButton { id: alwaysDouble; x: 12; y: 23; width: 189; height: 20; checked: true
                       text: qsTranslate("changeCompleteBlindsDialog", "Always double blinds") }
        WRadioButton { id: manualOrder; objectName: "radioButton_manualBlindsOrder"; x: 12; y: 52; width: 189; height: 20
                       text: qsTranslate("changeCompleteBlindsDialog", "Manual blinds order:") }
    }

    WGroupBox {
        id: manualBox
        x: 11; y: 136; width: 432; height: 220
        enabled: manualOrder.checked
        title: qsTranslate("changeCompleteBlindsDialog", "Manual blinds order:")
        WListWidget { id: list; x: 12; y: 29; width: 80; height: 148; model: dlg.blinds }
        WPushButton { objectName: "pushButton_delete"; x: 96; y: 29; width: 80; height: 22; leftPadding: 0; rightPadding: 0
                      text: qsTranslate("changeCompleteBlindsDialog", "Delete"); onClicked: dlg.removeBlind() }
        WSpinBox { id: input; x: 12; y: 183; width: 80; height: 25; from: 0; to: 20000 }
        WPushButton { objectName: "pushButton_add"; x: 96; y: 184; width: 80; height: 22; leftPadding: 0; rightPadding: 0
                      text: qsTranslate("changeCompleteBlindsDialog", "Add"); onClicked: dlg.addBlind() }
        WGroupBox {
            x: 182; y: 99; width: 238; height: 109
            parentColor: manualBox.fillColor
            title: qsTranslate("changeCompleteBlindsDialog", "Afterwards:")
            WRadioButton { id: afterDouble; x: 12; y: 20; width: 214; height: 20; checked: true
                           text: qsTranslate("changeCompleteBlindsDialog", "Always double blinds") }
            WRadioButton { id: afterRaise; x: 12; y: 48; width: 122; height: 20
                           onCheckedChanged: afterRaiseValue.enabled = checked
                           text: qsTranslate("changeCompleteBlindsDialog", "Always raise by:") }
            // As in the widget client: only toggled() is connected to setEnabled,
            // so the box stays enabled until the radio button changes.
            WSpinBox { id: afterRaiseValue; x: 140; y: 46; width: 72; height: 25; from: 0; to: 20000 }
            WLabel { x: 218; y: 46; width: 8; height: 25; text: "$" }
            WRadioButton { id: afterStay; x: 12; y: 77; width: 214; height: 20
                           text: qsTranslate("changeCompleteBlindsDialog", "Keep last blind") }
        }
    }

    WDialogButtonBox {
        x: 443 - width; y: 362   // right edge of the button box (277 + 166)
        onAccepted: dlg.accept()
        onRejected: dlg.reject()
    }

    WMessageBox { id: msg }
}
