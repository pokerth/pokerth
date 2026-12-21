import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"

// connecttoserverdialog.ui / connectToServerDialogImpl: the connection steps
// with a progress bar; accepted one second after the session is up.
WDialog {
    id: dlg
    objectName: "connectToServerDialog"
    title: qsTranslate("connectToServerDialog", "Connect to Server")
    width: 300; height: 100

    FormLayout {
        id: formLayout
        form: "connectToServerDialog"
        window: dlg
        collectState: function(st) { st["label_actionMessage"] = { text: label_actionMessage.text } }
    }

    function start() {
        label_actionMessage.text = ""
        progressBar.value = 0
        formLayout.relayout()
        open()
    }

    // MSG_SOCK_INIT_DONE .. MSG_SOCK_SESSION_DONE (= MSG_SOCK_LIMIT_CONNECT, 5)
    readonly property var stepTexts: [
        "",
        qsTranslate("connectToServerDialogImpl", "Resolving address..."),
        qsTranslate("connectToServerDialogImpl", "Reading server list..."),
        qsTranslate("connectToServerDialogImpl", "Connecting to server..."),
        qsTranslate("connectToServerDialogImpl", "Starting session..."),
        qsTranslate("connectToServerDialogImpl", "Connection established!")
    ]
    Connections {
        target: ServerConnection
        enabled: dlg.visible
        function onConnectStep(actionID) {
            if (actionID < 1 || actionID > 5) return
            label_actionMessage.text = dlg.stepTexts[actionID]
            progressBar.value = actionID * Math.floor(100 / 5)
            if (actionID === 5) acceptTimer.start()
        }
    }
    Timer { id: acceptTimer; interval: 1000; onTriggered: dlg.accept() }

    WLabel {
        id: label_actionMessage; objectName: "label_actionMessage"
        x: 9; y: 9; width: 282; height: 20
    }
    WProgressBar {
        id: progressBar; objectName: "progressBar"
        x: 9; y: 35; width: 282; height: 23
    }
    WPushButton {
        id: pushButton_cancel; objectName: "pushButton_cancel"
        x: 200; y: 64; width: 91; height: 24
        text: qsTranslate("connectToServerDialog", "Cancel")
        onClicked: dlg.reject()
    }
}
