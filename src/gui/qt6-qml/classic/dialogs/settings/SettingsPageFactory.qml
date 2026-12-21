import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"

// Generated from the widget client (settingsdialog.ui, page "page_9") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_9"
    width: 567; height: 469
    // the note is shown only during a running game (settingsDialogImpl)
    function load(isInGame) {
        loadBindings()
        label_resetNote.visible = !!isInGame
        pushButton_resetSettings.enabled = !isInGame
    }
    // resetSettings(): delete the config and quit
    WMessageBox {
        id: confirm
        title: qsTranslate("settingsDialogImpl", "PokerTH - Settings")
        text: qsTranslate("settingsDialogImpl", "Attention: this will delete all your personal settings and close PokerTH!\nDo you really want to reset factory settings?")
        iconSource: "image://classicicon/warning"
        buttons: ["yes", "no"]
        onAccepted: page.cs.resetAndQuit()
    }
    function formState(st) { st["label_resetNote"] = { visible: label_resetNote.visible } }
    WLabel {
        id: label_44; objectName: "label_44"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Factory Settings")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WPushButton {
        id: pushButton_resetSettings; objectName: "pushButton_resetSettings"
        x: 134; y: 78; width: 300; height: 60
        text: qsTranslate("settingsDialog", "Reset all settings to default ...")
        onClicked: confirm.open()
    }
    WLine {
        id: line_10; objectName: "line_10"
        x: 9; y: 29; width: 549; height: 3
    }
    WLabel {
        id: label_resetNote; objectName: "label_resetNote"
        visible: false
        x: 0; y: 0; width: 100; height: 30
        text: qsTranslate("settingsDialog", "Note: You can not reset all settings to default during a running game!")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.italic: true
    }
}
