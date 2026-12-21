import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import ".."
import "../../../config" as Config

// createinternetgamedialog.ui / createInternetGameDialogImpl: name, type,
// password, players, start cash, blinds (saved or changed), timing,
// spectators; ranking games with the fixed server values; the community
// templates for invite-only games.
WDialog {
    id: dlg
    objectName: "createInternetGameDialog"
    title: qsTranslate("createInternetGameDialog", "Create Internet Game")
    width: 400; height: 420

    function tr(s) { return qsTranslate("createInternetGameDialog", s) }
    function trImpl(s) { return qsTranslate("createInternetGameDialogImpl", s) }

    // RANKING_GAME_* (game_defs.h)
    readonly property int rankingStartCash: 10000
    readonly property int rankingPlayers: 10
    readonly property int rankingStartSBlind: 50
    readonly property int rankingRaiseEveryHand: 11

    property bool guestMode: false
    property string playerName: ""
    readonly property var presets: Config.BotSuggest.presets
    readonly property bool communityVisible: comboBox_gameType.currentIndex === 2 && !guestMode
                                             && SettingsManager.readConfigInt("ShowCommunityContent") !== 0

    FormLayout {
        id: formLayout
        form: "createInternetGameDialog"
        window: dlg
        collectState: function(st) {
            st["label_startBlind"] = { visible: label_startBlind.visible, text: label_startBlind.text }
            st["label_raiseMode"] = { visible: label_raiseMode.visible, text: label_raiseMode.text }
            st["radioButton_useSavedBlindsSettings"] = { visible: radioButton_useSavedBlindsSettings.visible }
            st["radioButton_changeBlindsSettings"] = { visible: radioButton_changeBlindsSettings.visible }
            st["label_communityTemplate"] = { visible: dlg.communityVisible, text: label_communityTemplate.text }
            st["comboBox_communityTemplate"] = { visible: dlg.communityVisible, items: comboBox_communityTemplate.model,
                                                 currentIndex: comboBox_communityTemplate.currentIndex }
        }
    }

    // createInternetGameDialogImpl::exec() / fillFormular()
    function start(guest, name) {
        guestMode = guest; playerName = name
        spinBox_netDelayBetweenHands.value = SettingsManager.readConfigInt("NetDelayBetweenHands")
        spinBox_netTimeOutPlayerAction.value = SettingsManager.readConfigInt("NetTimeOutPlayerAction")
        checkBox_Password.checked = SettingsManager.readConfigInt("UseInternetGamePassword") !== 0
        lineEdit_Password.text = checkBox_Password.checked ? SettingsManager.readConfigString("InternetGamePassword") : ""
        nameError = false
        if (guest) {
            comboBox_gameType.currentIndex = 0
            lineEdit_gameName.text = trImpl("%1's game").arg(name)
        } else {
            comboBox_gameType.currentIndex = Math.max(0, Math.min(3, SettingsManager.readConfigInt("InternetGameType")))
            lineEdit_gameName.text = SettingsManager.readConfigString("InternetGameName")
        }
        radioButton_useSavedBlindsSettings.checked = true
        gameTypeChanged()
        if (!guest && SettingsManager.readConfigInt("ShowCommunityContent"))
            Config.BotSuggest.prefetchGameTitles()
        formLayout.relayout()
        open()
        lineEdit_gameName.forceActiveFocus()
    }

    // gameTypeChanged()
    function gameTypeChanged() {
        var ranking = comboBox_gameType.currentIndex === 3
        var inviteOrRanking = comboBox_gameType.currentIndex >= 2
        if (inviteOrRanking) checkBox_Password.checked = false
        checkBox_Password.enabled = !inviteOrRanking
        spinBox_startCash.enabled = !ranking
        spinBox_quantityPlayers.enabled = !ranking
        spinBox_quantityPlayers.value = ranking ? rankingPlayers : SettingsManager.readConfigInt("NetNumberOfPlayers")
        spinBox_startCash.value = ranking ? rankingStartCash : SettingsManager.readConfigInt("NetStartCash")
        radioButton_useSavedBlindsSettings.visible = !ranking
        radioButton_changeBlindsSettings.visible = !ranking
        label_startBlind.visible = ranking
        label_raiseMode.visible = ranking
        checkBox_allowSpectators.enabled = !ranking
        checkBox_allowSpectators.checked = ranking || SettingsManager.readConfigInt("InternetGameAllowSpectators") !== 0
        if (ranking)
            blindsDialog.apply({ firstSmallBlind: rankingStartSBlind, raiseOnHands: true, raiseEveryHands: rankingRaiseEveryHand, blinds: [] })
        else
            blindsDialog.load()
        comboBox_communityTemplate.currentIndex = 0
        formLayout.relayoutLater()
    }
    function setGameType(i) { comboBox_gameType.currentIndex = i; gameTypeChanged() }
    // applyCommunityTemplate()
    function applyTemplate() {
        var idx = comboBox_communityTemplate.currentIndex
        if (idx <= 0) { gameTypeChanged(); return }
        var t = presets[idx - 1]
        lineEdit_gameName.text = t.name
        if (t.titleCommand) {
            var fallback = t.name
            Config.BotSuggest.gameTitlePrefix(t.titleCommand, function(title) {
                if (title.length > 0 && lineEdit_gameName.text === fallback) lineEdit_gameName.text = title
            })
        }
        spinBox_quantityPlayers.value = 10
        spinBox_startCash.value = t.startCash
        spinBox_netTimeOutPlayerAction.value = t.playerActionTimeout
        spinBox_netDelayBetweenHands.value = 7
        blindsDialog.apply(t)
        radioButton_useSavedBlindsSettings.checked = true
    }
    // selectedSuggestType()
    function selectedSuggestType() {
        if (!communityVisible || comboBox_communityTemplate.currentIndex <= 0) return ""
        return presets[comboBox_communityTemplate.currentIndex - 1].suggestType || ""
    }

    // accept(): an empty name is marked red; then gameLobbyDialogImpl::createGame()
    property bool nameError: false
    signal created(var info)
    function create() {
        var name = lineEdit_gameName.text.replace(/\s+/g, " ").trim()
        if (name === "") { nameError = true; lineEdit_gameName.forceActiveFocus(); return }
        nameError = false
        var b = blindsDialog.values()
        var manual = b.ManualBlindsOrder !== 0
        var afterMode = b.AfterMBAlwaysRaiseAbout ? 2 : b.AfterMBStayAtLastBlind ? 3 : 1
        Config.BotSuggest.createdSuggestType = selectedSuggestType()
        var gameType = comboBox_gameType.currentIndex + 1
        Lobby.createGame(name, lineEdit_Password.text, gameType, checkBox_allowSpectators.checked,
                         spinBox_quantityPlayers.value, spinBox_startCash.value, b.FirstSmallBlind,
                         b.RaiseBlindsAtHands ? 1 : 2, b.RaiseSmallBlindEveryHands, b.RaiseSmallBlindEveryMinutes,
                         manual ? 2 : 1, spinBox_netTimeOutPlayerAction.value, spinBox_netDelayBetweenHands.value,
                         manual ? b.ManualBlindsList : [], afterMode, b.AfterMBAlwaysRaiseValue)
        created({ gameName: name, gameType: gameType, startMoney: spinBox_startCash.value,
                  firstSmallBlind: b.FirstSmallBlind, raiseIntervalMode: b.RaiseBlindsAtHands ? 1 : 2,
                  raiseEveryHands: b.RaiseSmallBlindEveryHands, raiseEveryMinutes: b.RaiseSmallBlindEveryMinutes,
                  raiseMode: manual ? 2 : 1, manualBlinds: manual ? b.ManualBlindsList : [],
                  playerActionTimeoutSec: spinBox_netTimeOutPlayerAction.value,
                  delayBetweenHandsSec: spinBox_netDelayBetweenHands.value })
        accept()
    }
    Shortcut { sequences: ["Return", "Enter"]; enabled: dlg.active; onActivated: dlg.create() }

    WGroupBox {
        id: groupBox; objectName: "groupBox"
        x: 9; y: 9; width: 382; height: 370
        title: dlg.tr("Internet Game Settings")
        WLabel { id: label_23; objectName: "label_23"; text: dlg.tr("Default game name:") }
        WLineEdit {
            id: lineEdit_gameName; objectName: "lineEdit_gameName"
            enabled: !dlg.guestMode
            validator: RegularExpressionValidator { regularExpression: /[^<>]*/ }
            onTextEdited: dlg.nameError = false
            Rectangle { anchors.fill: parent; color: "transparent"; border.color: "red"; visible: dlg.nameError }
        }
        WLabel { id: label_3; objectName: "label_3"; text: dlg.tr("Game type:") }
        WIconComboBox {
            id: comboBox_gameType; objectName: "comboBox_gameType"
            enabled: !dlg.guestMode
            model: [dlg.tr("Standard"), dlg.tr("Registered players only"), dlg.tr("Invited players only"), dlg.tr("Ranking game")]
            icons: ["qrc:/gfx/player_play.png", "qrc:/gfx/registered.png", "qrc:/gfx/list_add_user.png", "qrc:/gfx/cup.png"]
            onActivated: dlg.gameTypeChanged()
        }
        WCheckBox {
            id: checkBox_Password; objectName: "checkBox_Password"
            iconSource: "qrc:/gfx/lock.png"
            text: dlg.tr("Password:")
            onToggled: if (!checked) lineEdit_Password.text = ""
        }
        WLineEdit {
            id: lineEdit_Password; objectName: "lineEdit_Password"
            enabled: checkBox_Password.checked
            echoMode: TextInput.Password
        }
        WLine { id: line; objectName: "line" }
        WLabel { id: label; objectName: "label"; text: dlg.tr("Maximum number of players:") }
        WSpinBox { id: spinBox_quantityPlayers; objectName: "spinBox_quantityPlayers"; from: 2; to: 10; value: 10 }
        WLabel { id: label_2; objectName: "label_2"; text: dlg.tr("Start Cash:") }
        WSpinBox { id: spinBox_startCash; objectName: "spinBox_startCash"; from: 1000; to: 1000000; stepSize: 50; value: 2000
                   prefix: dlg.tr("$") }
        WGroupBox {
            id: groupBox_blinds; objectName: "groupBox_blinds"
            title: dlg.tr("Blinds")
            parentColor: groupBox.fillColor
            WRadioButton { id: radioButton_useSavedBlindsSettings; objectName: "radioButton_useSavedBlindsSettings"
                           checked: true; text: dlg.tr("Use saved blinds settings") }
            WRadioButton { id: radioButton_changeBlindsSettings; objectName: "radioButton_changeBlindsSettings"
                           text: dlg.tr("Change blinds settings ...")
                           onClicked: blindsDialog.open() }
            WLabel { id: label_startBlind; objectName: "label_startBlind"; visible: false
                     textFormat: Text.RichText
                     text: "<i>" + dlg.trImpl("First small blind: $%1").arg(dlg.rankingStartSBlind) + "</i>" }
            WLabel { id: label_raiseMode; objectName: "label_raiseMode"; visible: false
                     textFormat: Text.RichText
                     text: "<i>" + dlg.trImpl("Double blinds every %1'th hand").arg(dlg.rankingRaiseEveryHand) + "</i>" }
        }
        WLabel { id: label_6; objectName: "label_6"; text: dlg.tr("Timeout for player action:") }
        WSpinBox { id: spinBox_netTimeOutPlayerAction; objectName: "spinBox_netTimeOutPlayerAction"
                   from: 5; to: 60; value: 20; suffix: dlg.tr(" s") }
        WLabel { id: label_5; objectName: "label_5"; text: dlg.tr("Delay between hands:") }
        WSpinBox { id: spinBox_netDelayBetweenHands; objectName: "spinBox_netDelayBetweenHands"
                   from: 5; to: 20; value: 7; suffix: dlg.tr(" s") }
        WCheckBox { id: checkBox_allowSpectators; objectName: "checkBox_allowSpectators"
                    text: dlg.tr("Allow spectators to watch the game") }
        WLabel { id: label_communityTemplate; objectName: "label_communityTemplate"
                 visible: dlg.communityVisible
                 text: dlg.trImpl("Community template:") }
        WComboBox {
            id: comboBox_communityTemplate; objectName: "comboBox_communityTemplate"
            visible: dlg.communityVisible
            model: [dlg.trImpl("Own settings")].concat(dlg.presets.map(function(p) { return p.name }))
            onActivated: dlg.applyTemplate()
        }
    }
    WPushButton {
        id: pushButton_createGame; objectName: "pushButton_createGame"
        text: dlg.tr("Create Game")
        highlighted: true       // the default button
        onClicked: dlg.create()
    }
    WPushButton {
        id: pushButton_cancel; objectName: "pushButton_cancel"
        text: dlg.tr("Cancel")
        onClicked: dlg.reject()
    }

    ChangeBlindsDialog {
        id: blindsDialog
        keyPrefix: "Net"
        // cancelled: back to the saved blinds (callChangeBlindsDialog)
        onRejected: { radioButton_useSavedBlindsSettings.checked = true
                      if (comboBox_gameType.currentIndex !== 3) load() }
    }
}
