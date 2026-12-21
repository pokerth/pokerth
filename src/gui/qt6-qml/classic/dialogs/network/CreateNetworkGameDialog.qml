import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import ".."

// createnetworkgamedialog.ui / createNetworkGameDialogImpl: players, start
// cash, blinds (saved or changed), timing. The values are not saved: the
// game is hosted with them (startWindowImpl::callCreateNetworkGameDialog).
WDialog {
    id: dlg
    objectName: "createNetworkGameDialog"
    title: qsTranslate("createNetworkGameDialog", "Create Network Game")
    width: 320; height: 300

    function tr(s) { return qsTranslate("createNetworkGameDialog", s) }

    FormLayout { id: formLayout; form: "createNetworkGameDialog"; window: dlg }

    // exec() / fillFormular()
    function start() {
        spinBox_quantityPlayers.value = SettingsManager.readConfigInt("NetNumberOfPlayers")
        spinBox_startCash.value = SettingsManager.readConfigInt("NetStartCash")
        spinBox_netDelayBetweenHands.value = SettingsManager.readConfigInt("NetDelayBetweenHands")
        spinBox_netTimeOutPlayerAction.value = SettingsManager.readConfigInt("NetTimeOutPlayerAction")
        blindsDialog.load()
        radioButton_useSavedBlindsSettings.checked = true
        formLayout.relayout()
        open()
    }
    // the GameData of callCreateNetworkGameDialog()
    function values() {
        var b = blindsDialog.values()
        return {
            maxPlayers: spinBox_quantityPlayers.value,
            startCash: spinBox_startCash.value,
            firstSmallBlind: b.FirstSmallBlind,
            raiseByHands: b.RaiseBlindsAtHands !== 0,
            raiseEveryHands: b.RaiseSmallBlindEveryHands,
            raiseEveryMinutes: b.RaiseSmallBlindEveryMinutes,
            manualOrder: b.ManualBlindsOrder !== 0,
            manualBlinds: b.ManualBlindsList,
            afterMode: b.AfterMBAlwaysRaiseAbout ? 2 : b.AfterMBStayAtLastBlind ? 3 : 1,
            afterRaiseValue: b.AfterMBAlwaysRaiseValue,
            playerActionTimeout: spinBox_netTimeOutPlayerAction.value,
            delayBetweenHands: spinBox_netDelayBetweenHands.value
        }
    }
    Shortcut { sequences: ["Return", "Enter"]; enabled: dlg.active; onActivated: dlg.accept() }

    WGroupBox {
        id: groupBox; objectName: "groupBox"
        title: dlg.tr("Network Game Settings")
        WLabel { id: label; objectName: "label"; text: dlg.tr("Maximum number of players:") }
        WSpinBox { id: spinBox_quantityPlayers; objectName: "spinBox_quantityPlayers"; from: 2; to: 10; value: 10 }
        WLabel { id: label_2; objectName: "label_2"; text: dlg.tr("Start Cash:") }
        WSpinBox { id: spinBox_startCash; objectName: "spinBox_startCash"; from: 1000; to: 1000000; value: 2000
                   prefix: dlg.tr("$") }
        WGroupBox {
            id: groupBox_2; objectName: "groupBox_2"
            title: dlg.tr("Blinds")
            parentColor: groupBox.fillColor
            WRadioButton { id: radioButton_useSavedBlindsSettings; objectName: "radioButton_useSavedBlindsSettings"
                           checked: true; text: dlg.tr("Use saved blinds settings") }
            WRadioButton { id: radioButton_changeBlindsSettings; objectName: "radioButton_changeBlindsSettings"
                           text: dlg.tr("Change blinds settings ...")
                           onClicked: blindsDialog.open() }
        }
        WLabel { id: label_6; objectName: "label_6"; text: dlg.tr("Timeout for player action:") }
        WSpinBox { id: spinBox_netTimeOutPlayerAction; objectName: "spinBox_netTimeOutPlayerAction"
                   from: 0; to: 60; value: 20; suffix: dlg.tr(" s") }
        WLabel { id: label_5; objectName: "label_5"; text: dlg.tr("Delay between hands:") }
        WSpinBox { id: spinBox_netDelayBetweenHands; objectName: "spinBox_netDelayBetweenHands"
                   from: 5; to: 20; value: 7; suffix: dlg.tr(" s") }
    }
    WPushButton {
        id: pushButton_createGame; objectName: "pushButton_createGame"
        text: dlg.tr("Create Game")
        highlighted: true
        onClicked: dlg.accept()
    }
    WPushButton {
        id: pushButton_cancel; objectName: "pushButton_cancel"
        text: dlg.tr("Cancel")
        onClicked: dlg.reject()
    }

    ChangeBlindsDialog {
        id: blindsDialog
        keyPrefix: "Net"
        // callChangeBlindsDialog(): cancelled → back to the saved blinds
        onRejected: { radioButton_useSavedBlindsSettings.checked = true; load() }
    }
}
