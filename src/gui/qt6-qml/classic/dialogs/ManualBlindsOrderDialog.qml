import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"
import "../components"

// manualblindsorderdialog.ui / manualBlindsOrderDialogImpl (settings dialog,
// "Edit ..." of the local and the network game page).
//   dlg.edit({ blinds, firstSmallBlind, afterDouble, afterRaise, afterRaiseValue, afterStay }, function(result) { ... })
WDialog {
    id: dlg
    objectName: "manualBlindsOrderDialog"
    title: qsTranslate("manualBlindsOrderDialog", "Manual Blinds Order")
    width: 300; height: 300

    FormLayout { id: formLayout; form: "manualBlindsOrderDialog"; window: dlg }

    property var blinds: []
    property var callback: null
    function sorted(l) {
        var a = []
        for (var i = 0; i < l.length; ++i) a.push(Number(l[i]))
        return a.sort(function(x, y) { return x - y })
    }
    // settingsDialogImpl::callManualBlindsOrderDialog()
    function edit(v, cb) {
        blinds = sorted(v.blinds || [])
        listWidget_blinds.currentRow = -1
        spinBox_input.from = v.firstSmallBlind
        radioButton_alwaysDoubleBlinds.checked = !!v.afterDouble
        radioButton_alwaysRaiseAbout.checked = !!v.afterRaise
        spinBox_alwaysRaiseValue.value = v.afterRaiseValue
        radioButton_stayAtLastBlind.checked = !!v.afterStay
        callback = cb
        formLayout.relayout()
        open()
    }
    onAccepted: if (callback) callback({
        blinds: blinds.slice(),
        afterDouble: radioButton_alwaysDoubleBlinds.checked,
        afterRaise: radioButton_alwaysRaiseAbout.checked,
        afterRaiseValue: spinBox_alwaysRaiseValue.value,
        afterStay: radioButton_stayAtLastBlind.checked
    })
    // addBlindValueToList() / removeBlindFromList()
    function addBlind() {
        if (blinds.length === 30) {
            msg.warning(qsTranslate("manualBlindsOrderDialogImpl", "Manual Blinds Order"),
                        qsTranslate("manualBlindsOrderDialogImpl", "You cannot set more than 30 manual blinds."))
            return
        }
        var a = blinds.slice(); a.push(spinBox_input.value); blinds = sorted(a)
    }
    function removeBlind() {
        var r = listWidget_blinds.currentRow
        if (r < 0 || r >= blinds.length) return
        var a = blinds.slice(); a.splice(r, 1); blinds = a
        listWidget_blinds.currentRow = -1
    }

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
