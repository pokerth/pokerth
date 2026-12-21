import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"
import "../components"
import "settings"

// settingsdialog.ui / settingsDialogImpl (geometry from the widget client):
// page list on the left, the pages on the right, OK / Cancel.
WDialog {
    id: dlg
    objectName: "settingsDialog"
    title: qsTranslate("settingsDialog", "Settings")
    width: 785; height: 530
    minimumWidth: 785; minimumHeight: 530

    // Geometry from Qt's layouts of settingsdialog.ui; the pages report what
    // settingsDialogImpl changes at run time (formState)
    FormLayout {
        id: formLayout
        form: "settingsDialog"
        window: dlg
        collectState: function(st) {
            for (var i = 0; i < stack.children.length; ++i) stack.children[i].formState(st)
        }
    }
    function relayout() { formLayout.relayout() }

    property bool inGame: false
    signal settingsSaved()

    // settingsDialogImpl::exec(in_game)
    function openDialog(calledInGame) {
        inGame = !!calledInGame
        for (var i = 0; i < stack.children.length; ++i) stack.children[i].load(inGame)
        relayout()
        open()
    }
    // settingsDialogImpl::isAccepted(): all pages write, one writeBuffer,
    // the dialog only closes when every value was accepted
    function trySave() {
        var ok = true
        for (var i = 0; i < stack.children.length; ++i)
            if (!stack.children[i].save()) ok = false
        SettingsManager.saveConfig()
        ClassicStyle.reload()   // table and card styles, card back, poker strings
        for (var j = 0; j < stack.children.length; ++j)
            if (stack.children[j].afterSave) stack.children[j].afterSave()
        settingsSaved()
        if (ok) accept()
    }

    WNavList {
        id: nav
        objectName: "listWidget"
        x: 11; y: 11; width: 190; height: 469
        items: [
            { text: qsTranslate("settingsDialog", "Interface"), icon: "qrc:/gfx/preferences-desktop.png" },
            { text: qsTranslate("settingsDialog", "Style"), icon: "qrc:/gfx/fill-color.png" },
            { text: qsTranslate("settingsDialog", "Sound"), icon: "qrc:/gfx/speaker.png" },
            { text: qsTranslate("settingsDialog", "Local Game"), icon: "qrc:/gfx/swbuttonlocalgame.png" },
            { text: qsTranslate("settingsDialog", "Network Game"), icon: "qrc:/gfx/swbuttonjoinnetworkgame.png" },
            { text: qsTranslate("settingsDialog", "Internet Game"), icon: "qrc:/gfx/swbuttoninternetgame.png" },
            { text: qsTranslate("settingsDialog", "Nicks/Avatars"), icon: "qrc:/gfx/system_users.png" },
            { text: qsTranslate("settingsDialog", "Log Messages"), icon: "qrc:/gfx/utilities-log-viewer.png" },
            { text: qsTranslate("settingsDialog", "Factory Settings"), icon: "qrc:/gfx/document-revert.png" }
        ]
    }

    Item {
        id: stack
        objectName: "stackedWidget"
        x: 207; y: 11; width: 567; height: 469
        SettingsPageInterface { visible: nav.currentRow === 0 }
        SettingsPageStyle { visible: nav.currentRow === 1 }
        SettingsPageSound { visible: nav.currentRow === 2 }
        SettingsPageLocalGame { visible: nav.currentRow === 3 }
        SettingsPageNetworkGame { visible: nav.currentRow === 4 }
        SettingsPageInternetGame { visible: nav.currentRow === 5 }
        SettingsPageNicks { visible: nav.currentRow === 6 }
        SettingsPageLog { visible: nav.currentRow === 7 }
        SettingsPageFactory { visible: nav.currentRow === 8 }
    }

    WLine { objectName: "line"; x: 11; y: 486; width: 763; height: 3 }

    WDialogButtonBox {   // QDialogButtonBox: buttons right-aligned
        x: dlg.width - width - 11; y: dlg.height - height - 11
        onAccepted: dlg.trySave()
        onRejected: dlg.reject()
    }
}
