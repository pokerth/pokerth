import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"

// Generated from the widget client (settingsdialog.ui, page "page_6") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_6"
    width: 567; height: 469
    // config bindings: [item, property, key, type] (settingsDialogImpl)
    bindings: [
        [groupBox_playSoundEffects, "checked", "PlaySoundEffects", "int"],
        [horizontalSlider_soundVolume, "value", "SoundVolume", "int"],
        [checkBox_playGameActions, "checked", "PlayGameActions", "int"],
        [checkBox_playDealCardsSound, "checked", "PlayDealCardsNotification", "int"],
        [checkBox_playLobbyChatNotification, "checked", "PlayLobbyChatNotification", "int"],
        [checkBox_playNetworkGameNotification, "checked", "PlayNetworkGameNotification", "int"],
        [checkBox_playBlindRaiseSound, "checked", "PlayBlindRaiseNotification", "int"],
    ]
    // the volume label shows the slider value (setNum connection in the .ui)
    function formState(st) { st["label_soundVolume"] = { text: label_soundVolume.text } }
    WLabel {
        id: label_26; objectName: "label_26"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Sound")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WLine {
        id: line_8; objectName: "line_8"
        x: 9; y: 29; width: 549; height: 3
    }
    WGroupBox {
        id: groupBox_playSoundEffects; objectName: "groupBox_playSoundEffects"
        x: 9; y: 38; width: 549; height: 218
        title: qsTranslate("settingsDialog", "Play sound effects")
        checkable: true; checked: true
        WLabel {
            id: label_25; objectName: "label_25"
            x: 12; y: 29; width: 91; height: 15
            text: qsTranslate("settingsDialog", "Sound Volume:")
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WLabel {
            id: label_soundVolume; objectName: "label_soundVolume"
            x: 109; y: 29; width: 20; height: 15
            text: String(Math.round(horizontalSlider_soundVolume.value))
            horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        }
        WSlider {
            id: horizontalSlider_soundVolume; objectName: "horizontalSlider_soundVolume"
            x: 135; y: 29; width: 402; height: 15
            from: 1; to: 10; value: 8
        }
        WGroupBox {
            id: groupBox_10; objectName: "groupBox_10"
            x: 12; y: 50; width: 525; height: 156
            title: qsTranslate("settingsDialog", "Sound Categories ")
            parentColor: groupBox_playSoundEffects.fillColor
            WCheckBox {
                id: checkBox_playGameActions; objectName: "checkBox_playGameActions"
                x: 12; y: 20; width: 501; height: 20
                text: qsTranslate("settingsDialog", "Play game actions sounds like \"check\", \"call\", \"raise\"")
                checked: true
            }
            WCheckBox {
                id: checkBox_playDealCardsSound; objectName: "checkBox_playDealCardsSound"
                x: 12; y: 46; width: 501; height: 20
                text: qsTranslate("settingsDialog", "Play new cards notification")
                checked: true
            }
            WCheckBox {
                id: checkBox_playLobbyChatNotification; objectName: "checkBox_playLobbyChatNotification"
                x: 12; y: 98; width: 501; height: 20
                text: qsTranslate("settingsDialog", "Play lobby chat notifications")
                checked: true
            }
            WCheckBox {
                id: checkBox_playNetworkGameNotification; objectName: "checkBox_playNetworkGameNotification"
                x: 12; y: 124; width: 501; height: 20
                text: qsTranslate("settingsDialog", "Play network/internet game notifications like \"player joined the game\"")
                checked: true
            }
            WCheckBox {
                id: checkBox_playBlindRaiseSound; objectName: "checkBox_playBlindRaiseSound"
                x: 12; y: 72; width: 501; height: 20
                text: qsTranslate("settingsDialog", "Play blind raise notification")
                checked: true
            }
        }
    }
}
