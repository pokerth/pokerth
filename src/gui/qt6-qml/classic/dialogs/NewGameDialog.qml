import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"

// newgamedialog.ui / newGameDialogImpl (geometry from the widget client).
// The values are NOT saved – they only start the game (as in the widget client).
WDialog {
    id: dlg
    objectName: "newGameDialog"
    title: qsTranslate("newGameDialog", "Start Local Game")
    width: 263; height: 273
    minimumWidth: 263; minimumHeight: 273

    // newGameDialogImpl::exec(): load the stored values
    function load() {
        players.value = SettingsManager.readConfigInt("NumberOfPlayers")
        startCash.value = SettingsManager.readConfigInt("StartCash")
        speed.value = SettingsManager.readConfigInt("GameSpeed")
        useSaved.checked = true
        blindOverrides = ({})
    }
    // set by the change blinds dialog, otherwise empty → saved blinds
    property var blindOverrides: ({})
    function values() {
        var v = { NumberOfPlayers: players.value, StartCash: startCash.value, GameSpeed: speed.value }
        for (var k in blindOverrides) v[k] = blindOverrides[k]
        return v
    }
    onVisibleChanged: if (visible) load()

    WGroupBox {
        id: outerBox
        x: 11; y: 11; width: 241; height: 221
        title: qsTranslate("newGameDialog", "Local Game Settings")
    }
    WLabel { x: 23; y: 40; width: 116; height: 25; text: qsTranslate("newGameDialog", "Number of players:") }
    WSpinBox { id: players; objectName: "spinBox_quantityPlayers"; x: 145; y: 40; width: 95; height: 25; from: 2; to: 10; value: 10; focus: true }
    WLabel { x: 23; y: 71; width: 116; height: 25; text: qsTranslate("newGameDialog", "Start Cash:") }
    WSpinBox { id: startCash; x: 145; y: 71; width: 95; height: 25; from: 1000; to: 1000000; stepSize: 50; prefix: "$" }
    WGroupBox {
        x: 23; y: 102; width: 217; height: 87
        title: qsTranslate("newGameDialog", "Blinds")
        parentColor: outerBox.fillColor
    }
    WRadioButton { id: useSaved; x: 35; y: 131; width: 193; height: 20; checked: true
                   text: qsTranslate("newGameDialog", "Use saved blinds settings") }
    WRadioButton { id: changeBlinds; objectName: "radioButton_changeBlindsSettings"; x: 35; y: 157; width: 193; height: 20
                   text: qsTranslate("newGameDialog", "Change blinds settings ...")
                   // newGameDialogImpl::callChangeBlindsDialog()
                   onClicked: { blindsDialog.load(); blindsDialog.open() } }
    WLabel { x: 23; y: 195; width: 162; height: 25; text: qsTranslate("newGameDialog", "Game Speed:") }
    WSpinBox { id: speed; x: 191; y: 195; width: 49; height: 25; from: 1; to: 11; value: 4 }

    ChangeBlindsDialog {
        id: blindsDialog
        onAccepted: dlg.blindOverrides = values()
        // cancelled: back to the saved blinds
        onRejected: { dlg.blindOverrides = ({}); useSaved.checked = true }
    }

    WDialogButtonBox {
        x: 252 - width; y: 238   // right edge of the button box (86 + 166)
        onAccepted: dlg.accept()
        onRejected: dlg.reject()
    }
}
