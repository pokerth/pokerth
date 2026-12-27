import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import "qrc:/components/externallink.js" as ExtLink
import "qrc:/config" as Config

// startnetworkgamedialog.ui / startNetworkGameDialogImpl: the waiting room of
// a network (LAN) game: connected players, the game's maximum, kick, the
// lobby chat; the admin starts the game (optionally filled up with bots).
WDialog {
    id: dlg
    objectName: "startNetworkGameDialog"
    title: qsTranslate("startWindowImpl", "Start Network Game")
    width: 403; height: 560

    function tr(s) { return qsTranslate("startNetworkGameDialog", s) }
    function trImpl(s) { return qsTranslate("startNetworkGameDialogImpl", s) }

    readonly property bool isAdmin: Lobby.isCurrentGameAdmin
    property var players: []

    FormLayout {
        id: formLayout
        form: "startNetworkGameDialog"
        window: dlg
        collectState: function(st) {
            st["pushButton_Kick"] = { visible: pushButton_Kick.visible }
            st["pushButton_startGame"] = { visible: pushButton_startGame.visible }
            st["checkBox_fillUpWithComputerOpponents"] = { visible: checkBox_fillUpWithComputerOpponents.visible }
            st["label_maxPlayerNumber"] = { text: label_maxPlayerNumber.text }
        }
    }

    function start() {
        refresh()
        formLayout.relayout()
        open()
        showRejoinWait()
    }
    // addConnectedPlayer() / removePlayer() / gameCreated() / checkPlayerQuantity()
    function refresh() {
        var id = Lobby.currentGameId
        players = id ? Lobby.gamePlayersInGame(id) : []
        treeWidget.rows = players.map(function(p) { return { cols: [p.playerName], playerId: p.playerId } })
        var info = id ? Lobby.currentGameInfo() : {}
        label_maxPlayerNumber.text = String(info.maxPlayers || 0)
        pushButton_startGame.enabled = players.length >= 2 && !Lobby.rejoinWaiting
        formLayout.relayoutLater()
    }
    Connections {
        target: Lobby
        enabled: dlg.visible
        function onGameListRevisionChanged() { dlg.refresh() }
        function onPlayerListRevisionChanged() { dlg.refresh() }
        function onCurrentGameIdChanged() { dlg.refresh() }
        function onIsCurrentGameAdminChanged() { formLayout.relayoutLater() }
        function onRejoinWaitingChanged() { dlg.showRejoinWait(); dlg.refresh() }
    }
    // back in the running game after a lost connection, until the next hand
    function showRejoinWait() {
        if (Lobby.rejoinWaiting && dlg.visible) waitRejoinBox.open()
        else waitRejoinBox.close()
    }

    WTreeWidget {
        id: treeWidget; objectName: "treeWidget"
        headers: [dlg.tr("Connected Players")]
        sortIndicator: false
        indent: 20              // rootIsDecorated
        rowHeight: 14
        onCurrentRowChanged: pushButton_Kick.enabled = currentRow >= 0 && dlg.isAdmin   // playerSelected()
    }
    WCheckBox {
        id: checkBox_fillUpWithComputerOpponents; objectName: "checkBox_fillUpWithComputerOpponents"
        visible: dlg.isAdmin
        text: dlg.tr("Fill up with computer opponents")
    }
    WLabel { id: label; objectName: "label"; text: dlg.tr("Maximum number of players:") }
    WLabel { id: label_maxPlayerNumber; objectName: "label_maxPlayerNumber"; text: "0" }
    WPushButton {
        id: pushButton_Kick; objectName: "pushButton_Kick"
        visible: dlg.isAdmin; enabled: false
        text: dlg.tr("Kick Player")
        // kickPlayer()
        onClicked: {
            var r = treeWidget.rows[treeWidget.currentRow]
            if (r && r.cols[0] === SettingsManager.readConfigString("MyName"))
                msg.warning(dlg.trImpl("Server Error"), dlg.trImpl("You should not kick yourself from this game!"))
            else if (r) Lobby.kickPlayer(r.playerId)
            enabled = false
        }
    }
    WGroupBox {
        id: groupBox; objectName: "groupBox"
        title: dlg.tr("Chat")
        WTextBrowser {
            id: textBrowser_ChatDisplay; objectName: "textBrowser_ChatDisplay"
            chatSource: Lobby
            chatDark: palette.base.hslLightness < 0.5
            chatTranslator: Lobby.chatTranslator
            onLinkActivated: function(link) { ExtLink.open(link) }
        }
        WLineEdit {
            id: lineEdit_ChatInput; objectName: "lineEdit_ChatInput"
            maximumLength: 120
            rightPadding: waitChatTools.actionsWidth
            onAccepted: {
                if (text.trim() === "") return
                Lobby.sendChatMessage(text)
                waitChatTools.sent(text)
                text = ""
            }
            Keys.onPressed: (event) => waitChatTools.handleKey(event)
            ChatEmojiTools {
                id: waitChatTools; input: lineEdit_ChatInput
                historyEdit: textBrowser_ChatDisplay.textEdit
                nickList: { var _r = Lobby.playerListRevision; return Lobby.playerNickList() }
                historyStore: Config.StaticData.lobbyChatHistory
            }
        }
    }
    WLine { id: line; objectName: "line" }
    WPushButton {
        id: pushButton_startGame; objectName: "pushButton_startGame"
        visible: dlg.isAdmin; enabled: false
        text: dlg.tr("Start Game")
        onClicked: Lobby.startGame(checkBox_fillUpWithComputerOpponents.checked)
    }
    WPushButton {
        id: pushButton_cancel; objectName: "pushButton_cancel"
        text: dlg.tr("Cancel")
        onClicked: dlg.reject()
    }
    WMessageBox { id: msg }
    RejoinWaitBox { id: waitRejoinBox }
    Connections {
        target: dlg
        function onVisibleChanged() { if (!dlg.visible) waitRejoinBox.close() }
    }
    ConnectionStalledBanner { }
}
