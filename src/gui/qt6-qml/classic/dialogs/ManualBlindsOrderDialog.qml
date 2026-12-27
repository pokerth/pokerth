import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"
import "../components"
import "qrc:/components/blindslist.js" as BlindsList

// manualblindsorderdialog.ui / manualBlindsOrderDialogImpl ("Edit ..." of the
// local and the network game page of the settings), with the values the
// settingsDialogImpl keeps for it (myManualBlindsList, myAfterMB*): load() and
// save() them with the page, edit() changes them.
WDialog {
    id: dlg
    objectName: "manualBlindsOrderDialog"
    title: qsTranslate("manualBlindsOrderDialog", "Manual Blinds Order")
    width: 300; height: 300

    FormLayout { id: formLayout; form: "manualBlindsOrderDialog"; window: dlg }

    // "" = the local game, "Net" = the network game
    property string keyPrefix: ""
    // the page's first small blind and its "Manual blinds order" button
    required property var firstSmallBlind
    required property var manualOrder

    property var saved: ({ blinds: [], afterDouble: true, afterRaise: false, afterRaiseValue: 0, afterStay: false })
    function load() {
        var num = function(key) { return SettingsManager.readConfigInt(keyPrefix + key) }
        saved = { blinds: BlindsList.sorted(SettingsManager.readConfigIntList(keyPrefix + "ManualBlindsList")),
                  afterDouble: num("AfterMBAlwaysDoubleBlinds") !== 0,
                  afterRaise: num("AfterMBAlwaysRaiseAbout") !== 0,
                  afterRaiseValue: num("AfterMBAlwaysRaiseValue"),
                  afterStay: num("AfterMBStayAtLastBlind") !== 0 }
        limitFirstSmallBlind()
    }
    function save() {
        var cs = ClassicMode.settings
        cs.writeIntList(keyPrefix + "ManualBlindsList", saved.blinds)
        cs.writeInt(keyPrefix + "AfterMBAlwaysDoubleBlinds", saved.afterDouble ? 1 : 0)
        cs.writeInt(keyPrefix + "AfterMBAlwaysRaiseAbout", saved.afterRaise ? 1 : 0)
        cs.writeInt(keyPrefix + "AfterMBAlwaysRaiseValue", saved.afterRaiseValue)
        cs.writeInt(keyPrefix + "AfterMBStayAtLastBlind", saved.afterStay ? 1 : 0)
    }
    // setFirstSmallBlindMargin(): with a manual list the first small blind
    // must not exceed its first element
    function limitFirstSmallBlind() {
        if (manualOrder.checked && saved.blinds.length > 0) {
            if (firstSmallBlind.value > saved.blinds[0])
                msg.warning(qsTranslate("settingsDialogImpl", "Blinds Error"),
                            qsTranslate("settingsDialogImpl", "The first element in your manual-blinds-list \nis smaller than current first-small-blind!\nThis first-small-blind-value will be set to maximum allowed value."))
            firstSmallBlind.to = saved.blinds[0]
        } else {
            firstSmallBlind.to = 9999
        }
    }

    // the list being edited
    property var blinds: []
    // settingsDialogImpl::callManualBlindsOrderDialog()
    function edit() {
        blinds = saved.blinds
        listWidget_blinds.currentRow = -1
        spinBox_input.from = firstSmallBlind.value
        radioButton_alwaysDoubleBlinds.checked = saved.afterDouble
        radioButton_alwaysRaiseAbout.checked = saved.afterRaise
        spinBox_alwaysRaiseValue.value = saved.afterRaiseValue
        radioButton_stayAtLastBlind.checked = saved.afterStay
        formLayout.relayout()
        open()
    }
    onAccepted: {
        saved = { blinds: blinds,
                  afterDouble: radioButton_alwaysDoubleBlinds.checked,
                  afterRaise: radioButton_alwaysRaiseAbout.checked,
                  afterRaiseValue: spinBox_alwaysRaiseValue.value,
                  afterStay: radioButton_stayAtLastBlind.checked }
        limitFirstSmallBlind()
    }
    // addBlindValueToList() / removeBlindFromList()
    function addBlind() {
        if (blinds.length === 30)
            msg.warning(qsTranslate("manualBlindsOrderDialogImpl", "Manual Blinds Order"),
                        qsTranslate("manualBlindsOrderDialogImpl", "You cannot set more than 30 manual blinds."))
        else
            blinds = BlindsList.added(blinds, spinBox_input.value)
    }
    function removeBlind() {
        if (listWidget_blinds.currentRow < 0) return
        blinds = BlindsList.without(blinds, listWidget_blinds.currentRow)
    }
    // sortBlindsList() fills the list again: nothing is selected any more
    onBlindsChanged: listWidget_blinds.currentRow = -1

    WListWidget { id: listWidget_blinds; objectName: "listWidget_blinds"; model: dlg.blinds }
    WPushButton { id: pushButton_delete; objectName: "pushButton_delete"
                  text: qsTranslate("manualBlindsOrderDialog", "Delete"); onClicked: dlg.removeBlind() }
    WSpinBox { id: spinBox_input; objectName: "spinBox_input"; from: 1; to: 20000; stepSize: 5
               prefix: qsTranslate("manualBlindsOrderDialog", "$") }
    WPushButton { id: pushButton_add; objectName: "pushButton_add"
                  text: qsTranslate("manualBlindsOrderDialog", "Add"); onClicked: dlg.addBlind() }
    WGroupBox {
        id: groupBox; objectName: "groupBox"
        title: qsTranslate("manualBlindsOrderDialog", "Afterwards:")
        WRadioButton { id: radioButton_alwaysDoubleBlinds; objectName: "radioButton_alwaysDoubleBlinds"; checked: true
                       text: qsTranslate("manualBlindsOrderDialog", "Always double blinds") }
        WRadioButton { id: radioButton_alwaysRaiseAbout; objectName: "radioButton_alwaysRaiseAbout"
                       text: qsTranslate("manualBlindsOrderDialog", "Always raise by:") }
        WSpinBox { id: spinBox_alwaysRaiseValue; objectName: "spinBox_alwaysRaiseValue"; from: 0; to: 20000; stepSize: 5
                   prefix: qsTranslate("manualBlindsOrderDialog", "$") }
        WRadioButton { id: radioButton_stayAtLastBlind; objectName: "radioButton_stayAtLastBlind"
                       text: qsTranslate("manualBlindsOrderDialog", "Keep last blind") }
    }
    WDialogButtonBox {
        id: buttonBox; objectName: "buttonBox"
        rightAlign: true
        onAccepted: dlg.accept()
        onRejected: dlg.reject()
    }
    WMessageBox { id: msg }
}
