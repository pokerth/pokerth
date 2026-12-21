import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"

// Generated from the widget client (settingsdialog.ui, page "page_5") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_5"
    width: 567; height: 469
    // config bindings: [item, property, key, type] (settingsDialogImpl)
    bindings: [
        [groupBox_logOnOff, "checked", "LogOnOff", "int"],
        [spinBox_logStoreDuration, "value", "LogStoreDuration", "int"],
    ]
    function load(inGame) {
        loadBindings()
        lineEdit_logDir.text = SettingsManager.readConfigString("LogDir")
        comboBox_logInterval.currentIndex = SettingsManager.readConfigInt("LogInterval")
    }
    // isAccepted(): with logging on, the directory must exist
    function save() {
        saveBindings()
        if (!groupBox_logOnOff.checked) return true
        cs.writeInt("LogInterval", comboBox_logInterval.currentIndex)
        if (lineEdit_logDir.text !== "" && cs.dirExists(lineEdit_logDir.text)) {
            cs.writeString("LogDir", lineEdit_logDir.text)
            return true
        }
        warning(qsTranslate("settingsDialogImpl", "Settings Error"),
                qsTranslate("settingsDialogImpl", "The log file directory doesn't exist.\nPlease select an valid directory!"))
        return false
    }
    // setLogDir()
    function chooseLogDir() {
        var dir = cs.existingDirectory(qsTranslate("settingsDialogImpl", "Open Directory"), "")
        if (dir === "") return
        if (cs.dirExists(dir)) {
            lineEdit_logDir.text = dir
            info.information(qsTranslate("settingsDialogImpl", "Settings Information"),
                             qsTranslate("settingsDialogImpl", "You have changed the log file directory.\nPlease restart PokerTH to use the new directory for the log files!"))
        } else {
            warning(qsTranslate("settingsDialogImpl", "Settings Error"),
                    qsTranslate("settingsDialogImpl", "The log file directory doesn't exist.\nPlease select an valid directory!"))
        }
    }
    WMessageBox { id: info }
    WLabel {
        id: label_6; objectName: "label_6"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Log Messages")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WLine {
        id: line_2; objectName: "line_2"
        x: 9; y: 29; width: 549; height: 3
    }
    WGroupBox {
        id: groupBox_logOnOff; objectName: "groupBox_logOnOff"
        x: 9; y: 38; width: 549; height: 126
        title: qsTranslate("settingsDialog", "Enable/Disable Logging")
        checkable: true; checked: true
        WLabel {
            id: label_27; objectName: "label_27"
            x: 12; y: 29; width: 131; height: 25
            text: qsTranslate("settingsDialog", "Store log files for:")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WSpinBox {
            id: spinBox_logStoreDuration; objectName: "spinBox_logStoreDuration"
            x: 149; y: 29; width: 388; height: 25
            from: 1; to: 3650; stepSize: 1; value: 2
            suffix: qsTranslate("settingsDialog", " Day(s)")
        }
        WLabel {
            id: label_39; objectName: "label_39"
            x: 12; y: 60; width: 131; height: 22
            text: qsTranslate("settingsDialog", "Write log after every: ")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WComboBox {
            id: comboBox_logInterval; objectName: "comboBox_logInterval"
            x: 149; y: 60; width: 388; height: 22
            model: [qsTranslate("settingsDialog", "action (high frequent disc access)"), qsTranslate("settingsDialog", "hand (medium disc access)"), qsTranslate("settingsDialog", "game (low disc access)")]
        }
        WLabel {
            id: label_29; objectName: "label_29"
            x: 12; y: 88; width: 131; height: 26
            text: qsTranslate("settingsDialog", "Log File Directory: ")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WLineEdit {
            id: lineEdit_logDir; objectName: "lineEdit_logDir"
            x: 149; y: 90; width: 359; height: 22
        }
        WPushButton {
            id: pushButton_openLogDir; objectName: "pushButton_openLogDir"
            x: 510; y: 88; width: 27; height: 26
            icon.source: "qrc:/gfx/document-open-folder.png"
            onClicked: page.chooseLogDir()
        }
    }
}
