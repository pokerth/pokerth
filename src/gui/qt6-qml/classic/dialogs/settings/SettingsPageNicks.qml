import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import ".."

// Generated from the widget client (settingsdialog.ui, page "page_3") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_3"
    width: 567; height: 469

    // index 0 = the human player (MyName/MyAvatar), 1..9 the opponents
    readonly property var nameEdits: [lineEdit_HumanPlayerName, lineEdit_Opponent1Name, lineEdit_Opponent2Name,
        lineEdit_Opponent3Name, lineEdit_Opponent4Name, lineEdit_Opponent5Name, lineEdit_Opponent6Name,
        lineEdit_Opponent7Name, lineEdit_Opponent8Name, lineEdit_Opponent9Name]
    property var avatars: ["", "", "", "", "", "", "", "", "", ""]
    function nameKey(i) { return i === 0 ? "MyName" : "Opponent" + i + "Name" }
    function avatarKey(i) { return i === 0 ? "MyAvatar" : "Opponent" + i + "Avatar" }
    function avatarUrl(i) { return SettingsManager.avatarDisplayUrl(avatars[i]) }
    // prepareDialog(): the page is disabled during a game
    function load(inGame) {
        var a = []
        for (var i = 0; i < 10; ++i) {
            nameEdits[i].text = SettingsManager.readConfigString(nameKey(i))
            a.push(SettingsManager.readConfigString(avatarKey(i)))
        }
        avatars = a
        page.enabled = !inGame
    }
    // isAccepted(): the ten names must differ
    function save() {
        var seen = {}, n = 0
        for (var i = 0; i < 10; ++i) {
            var t = nameEdits[i].text.trim()
            if (!seen[t]) { seen[t] = true; ++n }
        }
        if (n !== 10) {
            warning(qsTranslate("settingsDialogImpl", "Settings Error"),
                    qsTranslate("settingsDialogImpl", "The opponent names are not unique.\nPlease choose different names for each Opponent!"))
            return false
        }
        for (var k = 0; k < 10; ++k) {
            cs.writeString(nameKey(k), nameEdits[k].text.trim())
            cs.writeString(avatarKey(k), avatars[k])
        }
        return true
    }
    // setAvatarFileN()
    function chooseAvatar(i) {
        avatarDialog.select(function(path) {
            if (path === "") return
            var a = page.avatars.slice(); a[i] = path; page.avatars = a
        })
    }
    SelectAvatarDialog { id: avatarDialog }
    WLabel {
        id: label_7; objectName: "label_7"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Player Nicks/Avatars")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WLine {
        id: line_4; objectName: "line_4"
        x: 9; y: 31; width: 549; height: 3
    }
    WLabel {
        id: label_8; objectName: "label_8"
        x: 122; y: 42; width: 324; height: 28
        text: qsTranslate("settingsDialog", "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.0//EN\" \"http://www.w3.org/TR/REC-html40/strict.dtd\">\n<html><head><meta name=\"qrichtext\" content=\"1\" /><style type=\"text/css\">\np, li { white-space: pre-wrap; }\n</style></head><body style=\" font-weight:400; font-style:normal;\">\n<p align=\"center\" style=\" margin-top:0px; margin-bottom:0px; margin-left:0px; margin-right:0px; -qt-block-indent:0; text-indent:0px;\">Human Player:<br /><span style=\" font-style:italic;\">(This nick will also be used for the online game login)</span></p></body></html>")
        textFormat: Text.RichText
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
    }
    WPushButton {
        id: pushButton_HumanPlayerAvatar; objectName: "pushButton_HumanPlayerAvatar"
        icon.source: page.avatarUrl(0)
        onClicked: page.chooseAvatar(0)
        x: 254; y: 70; width: 60; height: 60
        icon.width: 50; icon.height: 50
    }
    WLineEdit {
        id: lineEdit_HumanPlayerName; objectName: "lineEdit_HumanPlayerName"
        x: 234; y: 130; width: 100; height: 25
    }
    WGroupBox {
        id: groupBox_3; objectName: "groupBox_3"
        x: 9; y: 163; width: 549; height: 231
        title: qsTranslate("settingsDialog", "Computer Engine")
        WLineEdit {
            id: lineEdit_Opponent1Name; objectName: "lineEdit_Opponent1Name"
            x: 12; y: 94; width: 100; height: 25
        }
        WLabel {
            id: label_9; objectName: "label_9"
            x: 12; y: 20; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 1:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WPushButton {
            id: pushButton_Opponent1Avatar; objectName: "pushButton_Opponent1Avatar"
            icon.source: page.avatarUrl(1)
            onClicked: page.chooseAvatar(1)
            x: 32; y: 34; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLineEdit {
            id: lineEdit_Opponent2Name; objectName: "lineEdit_Opponent2Name"
            x: 118; y: 94; width: 100; height: 25
        }
        WLabel {
            id: label_10; objectName: "label_10"
            x: 118; y: 20; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 2:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WPushButton {
            id: pushButton_Opponent2Avatar; objectName: "pushButton_Opponent2Avatar"
            icon.source: page.avatarUrl(2)
            onClicked: page.chooseAvatar(2)
            x: 138; y: 34; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLabel {
            id: label_11; objectName: "label_11"
            x: 224; y: 20; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 3:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WLineEdit {
            id: lineEdit_Opponent3Name; objectName: "lineEdit_Opponent3Name"
            x: 224; y: 94; width: 100; height: 25
        }
        WPushButton {
            id: pushButton_Opponent3Avatar; objectName: "pushButton_Opponent3Avatar"
            icon.source: page.avatarUrl(3)
            onClicked: page.chooseAvatar(3)
            x: 244; y: 34; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLineEdit {
            id: lineEdit_Opponent4Name; objectName: "lineEdit_Opponent4Name"
            x: 330; y: 94; width: 100; height: 25
        }
        WLabel {
            id: label_12; objectName: "label_12"
            x: 330; y: 20; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 4:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WPushButton {
            id: pushButton_Opponent4Avatar; objectName: "pushButton_Opponent4Avatar"
            icon.source: page.avatarUrl(4)
            onClicked: page.chooseAvatar(4)
            x: 350; y: 34; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLabel {
            id: label_20; objectName: "label_20"
            x: 436; y: 20; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 5:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WPushButton {
            id: pushButton_Opponent5Avatar; objectName: "pushButton_Opponent5Avatar"
            icon.source: page.avatarUrl(5)
            onClicked: page.chooseAvatar(5)
            x: 456; y: 34; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLineEdit {
            id: lineEdit_Opponent5Name; objectName: "lineEdit_Opponent5Name"
            x: 436; y: 94; width: 100; height: 25
        }
        WPushButton {
            id: pushButton_Opponent6Avatar; objectName: "pushButton_Opponent6Avatar"
            icon.source: page.avatarUrl(6)
            onClicked: page.chooseAvatar(6)
            x: 53; y: 139; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLineEdit {
            id: lineEdit_Opponent6Name; objectName: "lineEdit_Opponent6Name"
            x: 33; y: 199; width: 100; height: 25
        }
        WLabel {
            id: label_21; objectName: "label_21"
            x: 33; y: 125; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 6:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WPushButton {
            id: pushButton_Opponent7Avatar; objectName: "pushButton_Opponent7Avatar"
            icon.source: page.avatarUrl(7)
            onClicked: page.chooseAvatar(7)
            x: 180; y: 139; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLineEdit {
            id: lineEdit_Opponent7Name; objectName: "lineEdit_Opponent7Name"
            x: 160; y: 199; width: 100; height: 25
        }
        WLabel {
            id: label_33; objectName: "label_33"
            x: 160; y: 125; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 7:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WPushButton {
            id: pushButton_Opponent8Avatar; objectName: "pushButton_Opponent8Avatar"
            icon.source: page.avatarUrl(8)
            onClicked: page.chooseAvatar(8)
            x: 307; y: 139; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLineEdit {
            id: lineEdit_Opponent8Name; objectName: "lineEdit_Opponent8Name"
            x: 287; y: 199; width: 100; height: 25
        }
        WLabel {
            id: label_53; objectName: "label_53"
            x: 287; y: 125; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 8:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        WPushButton {
            id: pushButton_Opponent9Avatar; objectName: "pushButton_Opponent9Avatar"
            icon.source: page.avatarUrl(9)
            onClicked: page.chooseAvatar(9)
            x: 434; y: 139; width: 60; height: 60
            icon.width: 50; icon.height: 50
        }
        WLineEdit {
            id: lineEdit_Opponent9Name; objectName: "lineEdit_Opponent9Name"
            x: 414; y: 199; width: 100; height: 25
        }
        WLabel {
            id: label_54; objectName: "label_54"
            x: 414; y: 125; width: 100; height: 14
            text: qsTranslate("settingsDialog", "Opponent 9:")
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
    }
    WLabel {
        id: label_38; objectName: "label_38"
        x: 9; y: 402; width: 549; height: 14
        text: qsTranslate("settingsDialog", "<html><head><meta name=\"qrichtext\" content=\"1\" /><style type=\"text/css\">\np, li { white-space: pre-wrap; }\n</style></head><body style=\"font-weight:400; font-style:normal; text-decoration:none;\">\n<p style=\" margin-top:0px; margin-bottom:0px; margin-left:0px; margin-right:0px; -qt-block-indent:0; text-indent:0px;\"><span style=\" font-style:italic;\">Note: Best avatar quality with image ratio like </span><span style=\" font-weight:600; font-style:italic;\">width=50, height=50.</span></p></body></html>")
        textFormat: Text.RichText
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
    }
}
