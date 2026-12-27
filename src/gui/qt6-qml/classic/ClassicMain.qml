import QtQuick
import QtQuick.Window
import QtQuick.Controls.Fusion

import "components"
import "pages"
import "dialogs"
import "dialogs/internet"
import "dialogs/network"
import "widgets"
import "components/classic.js" as C
import "../config" as Config

// Classic mode: the start window of the widget client (startwindow.ui,
// startWindowImpl). Further windows (game table, lobby, dialogs) are
// separate windows as in the widget client.
ApplicationWindow {
    id: startWindow
    PaletteSync { window: startWindow }
    // One translation source: the QML client's .qm (the widget strings are
    // imported there), installed for the configured language as pokerth.qml does.
    Component.onCompleted: {
        LanguageManager.switchLanguage(
            Config.StaticData.configLanguageToLocale(SettingsManager ? SettingsManager.language : ""))
        // switched from the modern layout during a local game: take it over
        if (ClassicMode.liveSwitch && GameTable.isLocalGameRunning())
            Qt.callLater(function() {
                gameTableLoader.active = true
                startWindow.hide()
            })
        // … or during an internet session: the lobby, or the running table
        else if (ClassicMode.liveSwitch && GameTable.isInternetGameRunning())
            Qt.callLater(function() {
                startWindow.lobbyUp = true
                startWindow.hide()
                if (Lobby.atRunningTable) gameTableLoader.active = true
                else lobbyDialog.start()
            })
    }
    objectName: "classicStartWindow"

    width: 450
    height: 350
    minimumWidth: 450; maximumWidth: 450
    minimumHeight: 350; maximumHeight: 350
    visible: true
    title: qsTranslate("startWindowImpl", "PokerTH %1").arg(SettingsManager ? SettingsManager.appVersion() : "")
    font.family: C.fontFamily
    font.pixelSize: C.fontPx

    // startWindowImpl::callNewGameDialog(): the dialog only if
    // ShowGameSettingsDialogOnNewGame, otherwise the stored values.
    function startLocalGame() {
        if (SettingsManager.readConfigInt("ShowGameSettingsDialogOnNewGame")) {
            // from the table (Start after game over) the start window is hidden:
            // a window with a hidden transient parent is not shown
            newGameDialog.transientParent = startWindow.visible ? startWindow : (gameTableLoader.item || null)
            newGameDialog.open()
        }
        else
            startNewLocalGame(({}))
    }
    function startNewLocalGame(values) {
        GameTable.startLocalGameWith(values)
        // localGameModification(): a new game starts with manual actions
        if (gameTableLoader.item) gameTableLoader.item.playingMode = 0
        gameTableLoader.active = true
        startWindow.hide()
    }
    NewGameDialog {
        id: newGameDialog
        onAccepted: startWindow.startNewLocalGame(values())
    }
    function closeGameTable() {
        if (gameTableLoader.item) gameTableLoader.item.saveGeometry()
        if (startWindow.lanGame) {
            // network (LAN) table: back to the start window, client and
            // embedded server stopped (startWindowImpl::showNetworkStartDialog)
            startWindow.leaveLanGame()
            gameTableLoader.active = false
            startWindow.show()
            return
        }
        if (GameTable.isInternetGameRunning()) {
            // network table: back into the lobby (gameLobbyDialogImpl)
            Lobby.leaveGame()
            gameTableLoader.active = false
            lobbyDialog.start()
            return
        }
        GameTable.endLocalGame()
        gameTableLoader.active = false
        startWindow.show()
    }

    Loader {
        id: gameTableLoader
        active: false
        sourceComponent: GameTableWindow {
            // a top-level window of its own: with the start window as transient
            // parent it would only appear once the (hidden) start window shows
            transientParent: null
            visible: true
            netMode: startWindow.lanGame ? 1 : GameTable.isInternetGameRunning() ? 2 : 0
            lanHost: startWindow.lanHost
            onCloseRequested: startWindow.closeGameTable()
            onSettingsRequested: settingsDialog.openDialog(true)
            onNewGameRequested: startWindow.startLocalGame()
        }
    }
    // ---- Internet game (startWindowImpl::callGameLobbyDialog/joinGameLobby)
    function internetGame() {
        if (SettingsManager.readConfigString("MyName") === "Human Player") {
            nickDialog.ask(qsTranslate("changeContentDialog", "Change Content"),
                           qsTranslate("changeContentDialogImpl", "You cannot join Internet-Game-Lobby with \"Human Player\" as nickname.\nPlease choose another one."),
                           false, function(name) {
                               if (name.trim() === "" || name === "Human Player") return
                               ClassicMode.settings.writeString("MyName", name.trim())
                               SettingsManager.saveConfig()
                               startWindow.joinGameLobby()
                           }, SettingsManager.readConfigString("MyName"), 12)
        } else {
            joinGameLobby()
        }
    }
    function joinGameLobby() {
        connectDialog.start()
        ServerConnection.connectAskingLogin()
    }
    WInputDialog { id: nickDialog }
    ConnectToServerDialog {
        id: connectDialog
        onRejected: {
            if (startWindow.lanGame) {
                // callJoinNetworkGameDialog(): cancelled → the join dialog again
                startWindow.leaveLanGame()
                startWindow.dialog(joinNetworkLoader).start()
            } else if (!startWindow.lobbyUp) {
                ServerConnection.cancelConnection()
            }
        }
    }
    InternetLoginDialog {
        id: loginDialog
        onLogin: function(name, password, guest, remember) {
            ServerConnection.submitLogin(name, password, guest, remember)
        }
        onRejected: if (!startWindow.lobbyUp) { connectDialog.close(); ServerConnection.cancelConnection() }
    }
    // several servers in the server list; without a choice the connection ends
    Loader {
        id: serverListLoader
        active: false
        sourceComponent: ServerListDialog {
            onServerSelected: (serverId) => ServerConnection.selectServer(serverId)
            onRejected: { connectDialog.close(); ServerConnection.cancelConnection() }
        }
    }
    property bool lobbyUp: false
    Connections {
        target: ServerConnection
        function onLoginRequested() { loginDialog.start() }
        function onServerSelectionRequested(servers) { startWindow.dialog(serverListLoader).start(servers) }
        function onShowLobby() { startWindow.lanGame ? startWindow.showLanWaitingRoom() : startWindow.showLobby() }
        function onConnectionSucceeded() { startWindow.lanGame ? startWindow.showLanWaitingRoom() : startWindow.showLobby() }
        function onConnectionFailed(message) {
            connectDialog.close(); loginDialog.close()
            if (serverListLoader.item) serverListLoader.item.dismiss()
            // whatever belongs to the lost session goes with it (pokerth.qml,
            // onConnectionFailed), the table included
            timeoutBox.close()
            inviteBox.answered = true
            inviteBox.close()
            if (startWindow.lanGame || startWindow.lobbyUp) {
                if (startWindow.leaveNetworkTable()) startWindow.show()
            }
            if (startWindow.lanGame) {
                startWindow.leaveLanGame()
                if (startNetworkLoader.item) startNetworkLoader.item.close()
            }
            if (startWindow.lobbyUp) {
                startWindow.dropRejoinOffer()
                lobbyDialog.hide()
                startWindow.leaveLobby()
            }
            netError.warning(qsTranslate("MyMessageDialog", "Error"), message)
        }
    }
    function showLobby() {
        if (lobbyUp) return
        lobbyUp = true
        connectDialog.close(); loginDialog.close()
        startWindow.hide()
        lobbyDialog.start()
        // The rejoin offer comes with the login, before the lobby is up.
        if (Lobby.rejoinOfferGameId !== 0) Qt.callLater(startWindow.showRejoinBox)
    }
    function leaveLobby() {
        if (!lobbyUp) return
        lobbyUp = false
        Lobby.leaveServer()
        mailbox.close()
        startWindow.show()
    }
    LobbyDialog {
        id: lobbyDialog
        onClosed: startWindow.leaveLobby()
        onMailboxRequested: function(playerName) { mailbox.openWith(playerName) }
    }
    MailboxWindow { id: mailbox }
    WMessageBox { id: netError }
    // startWindowImpl::showClientDialog(): the network game is over (or we
    // were removed) – the table gives way to the waiting room / the lobby
    function leaveNetworkTable() {
        if (!gameTableLoader.active) return false
        if (gameTableLoader.item) gameTableLoader.item.saveGeometry()
        gameTableLoader.active = false
        return true
    }
    WMessageBox { id: netNotice }

    // ---- Popups of the internet session. Widget look, texts of the modern
    // client (complete in every language; the widget catalogs have gaps).

    // gameLobbyDialogImpl::showInvitationDialog(): yes/no with the 64 px picture.
    // The LobbyHandler already answers "busy" while one is open and for
    // ignored players. Closing without a choice declines.
    WMessageBox {
        id: inviteBox
        property int gameId: 0
        property bool answered: false
        title: qsTranslate("LobbyPage", "Game invitation")
        iconSource: "qrc:/gfx/list_add_user_64.png"
        iconSize: 64
        buttons: ["yes", "no"]
        onAccepted: { answered = true; Lobby.acceptGameInvitation(gameId) }
        onRejected: { answered = true; Lobby.rejectGameInvitation(gameId, 0) }
        // closed by the window's X: accept()/reject() close the window before
        // they emit, so look after they have run
        onVisibleChanged: if (!visible) Qt.callLater(function() {
            if (!inviteBox.answered) { inviteBox.answered = true; Lobby.rejectGameInvitation(inviteBox.gameId, 0) } })
    }
    // startWindowImpl::callRejoinPossibleDialog()
    WMessageBox {
        id: rejoinBox
        property bool answered: false
        title: qsTranslate("LobbyPage", "Rejoin possible")
        text: qsTranslate("LobbyPage", "There is an existing session with a previous game.<br>Do you want to rejoin this game?")
        iconSource: "image://classicicon/question"
        buttons: ["yes", "no"]
        onAccepted: { answered = true; Lobby.acceptRejoin() }
        onRejected: { answered = true; Lobby.declineRejoin() }
        onVisibleChanged: if (!visible) Qt.callLater(function() {
            if (!rejoinBox.answered) { rejoinBox.answered = true; Lobby.declineRejoin() } })
    }
    function showRejoinBox() {
        if (Lobby.rejoinOfferGameId === 0 || rejoinBox.visible) return
        rejoinBox.answered = false
        rejoinBox.open()
    }
    // The question is void: a network game takes the player back without waiting
    // for the answer, and the box must not stay above the table.
    function dropRejoinOffer() {
        rejoinBox.answered = true
        rejoinBox.close()
        Lobby.declineRejoin()
    }
    // timeoutMsgBoxImpl: countdown, OK resets the server's inactivity timer.
    // The backend plays the "yourturn" sound with the warning.
    WMessageBox {
        id: timeoutBox
        property int reason: 0          // NetTimeoutReason
        property int remainingSec: 0
        property bool expired: false
        function tr(s) { return qsTranslate("pokerth", s) }
        title: tr("Timeout Warning")
        iconSource: "image://classicicon/warning"
        buttons: ["ok"]
        buttonsEnabled: !expired
        text: {
            if (expired)
                return reason === 2 ? tr("Timeout expired. You are being removed from the game.")
                                    : tr("Timeout expired. You will be disconnected.")
            if (reason === 1)
                return tr("You are game-admin of an open game which will time out in %1 seconds.").arg(remainingSec)
            if (reason === 2)
                return tr("You did not act in the game recently. You will be removed from the game in %1 seconds.").arg(remainingSec)
            return tr("Your connection is about to time out due to inactivity in %1 seconds.").arg(remainingSec)
        }
        informativeText: expired ? "" : tr("Please click \"OK\" to stop the countdown!")
        function start(theReason, sec) {
            reason = theReason; remainingSec = sec; expired = false
            open()
        }
        // QMessageBox with a single OK: Escape counts as OK
        onAccepted: if (!expired) Lobby.resetNetworkTimeout()
        onRejected: if (!expired) Lobby.resetNetworkTimeout()
        Timer {
            interval: 1000; repeat: true
            running: timeoutBox.visible && !timeoutBox.expired
            onTriggered: {
                if (timeoutBox.remainingSec > 0) timeoutBox.remainingSec--
                if (timeoutBox.remainingSec <= 0) timeoutBox.expired = true
            }
        }
    }
    Connections {
        target: Lobby
        function onGameInvitationReceived(gameId, gameName, fromName) {
            inviteBox.gameId = gameId
            inviteBox.answered = false
            inviteBox.text = qsTranslate("LobbyPage", "You have been invited to the game <b>%1</b> by <b>%2</b>.<br>Would you like to join this game?")
                             .arg(startWindow.escapeHtml(gameName)).arg(startWindow.escapeHtml(fromName))
            inviteBox.open()
        }
        function onRejoinOfferChanged() {
            if (Lobby.rejoinOfferGameId !== 0) {
                if (startWindow.lobbyUp || (startNetworkLoader.item && startNetworkLoader.item.visible))
                    startWindow.showRejoinBox()
            } else if (rejoinBox.visible) {
                rejoinBox.answered = true
                rejoinBox.close()
            }
        }
        function onTimeoutWarningReceived(reason, remainingSec) { timeoutBox.start(reason, remainingSec) }
    }
    function escapeHtml(t) {
        return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
    }
    // LAN: checks before the connection starts (no session, empty address);
    // connection errors arrive as ServerConnection.connectionFailed.
    Connections {
        target: NetworkGame
        function onHostingFailed(message) { startWindow.lanFailed(message) }
        function onJoinFailed(message) { startWindow.lanFailed(message) }
    }
    function lanFailed(message) {
        connectDialog.close()
        startWindow.leaveLanGame()
        if (startNetworkLoader.item) startNetworkLoader.item.close()
        startWindow.show()
        netError.warning(qsTranslate("MyMessageDialog", "Error"), message)
    }
    Connections {
        target: Lobby
        function onReturnToWaitRoom() {
            if (!startWindow.leaveNetworkTable()) return
            if (startWindow.lanGame) { startWindow.show(); startWindow.showLanWaitingRoom() }
            else if (startWindow.lobbyUp) lobbyDialog.start()
        }
        function onRemovedFromGame(reason) {
            timeoutBox.close()
            var tableWasUp = startWindow.leaveNetworkTable()
            if (startWindow.lanGame) {
                // the only game of the network server: back to the start window
                startWindow.leaveLanGame()
                if (startNetworkLoader.item) startNetworkLoader.item.close()
                startWindow.show()
            } else if (tableWasUp && startWindow.lobbyUp) {
                lobbyDialog.start()
            }
        }
        // startWindowImpl::networkNotification()
        function onNetworkMessageReceived(message) {
            netNotice.warning(qsTranslate("startWindowImpl", "Network Notification"), message)
        }
        // MSG_NET_GAME_CLIENT_START: the lobby gives way to the table
        function onGameStarted() {
            if (startWindow.lanGame) {
                // startNetworkGameDialogImpl::refresh(MSG_NET_GAME_CLIENT_START)
                startWindow.dropRejoinOffer()
                var d = startWindow.dialog(startNetworkLoader)
                d.gameStarting = true
                d.accept()
                startWindow.hide()
                gameTableLoader.active = true
                return
            }
            if (!startWindow.lobbyUp) return
            lobbyDialog.hide()
            gameTableLoader.active = true
        }
    }
    // ---- Network (LAN) game (callCreateNetworkGameDialog / callJoinNetworkGameDialog)
    // These dialogs (and about/logs) are created when first needed.
    property bool lanGame: false
    property bool lanHost: false        // the embedded server runs here
    function dialog(loader) { loader.active = true; return loader.item }
    function createNetworkGame() { dialog(createNetworkLoader).start() }
    function joinNetworkGame() { dialog(joinNetworkLoader).start() }
    function leaveLanGame() {
        if (!lanGame) return
        lanGame = false
        lanHost = false
        dropRejoinOffer()
        Lobby.leaveServer()
        NetworkGame.stopHosting()
    }
    function showLanWaitingRoom() {
        connectDialog.close()
        var d = dialog(startNetworkLoader)
        if (!d.visible) d.start()
        // as in showLobby(): the offer may have come before the window
        if (Lobby.rejoinOfferGameId !== 0) Qt.callLater(startWindow.showRejoinBox)
    }
    Loader {
        id: createNetworkLoader
        active: false
        sourceComponent: CreateNetworkGameDialog {
            onAccepted: {
                startWindow.lanGame = true
                startWindow.lanHost = true
                NetworkGame.hostGame(values())
                startWindow.showLanWaitingRoom()
            }
        }
    }
    Loader {
        id: joinNetworkLoader
        active: false
        sourceComponent: JoinNetworkGameDialog {
            onAccepted: {
                var v = values()
                startWindow.lanGame = true
                startWindow.lanHost = false
                NetworkGame.stopHosting()
                NetworkGame.joinGame(v.address, v.port, v.ipv6, v.sctp)
                connectDialog.start()
            }
        }
    }
    Loader {
        id: startNetworkLoader
        active: false
        sourceComponent: StartNetworkGameDialog {
            property bool gameStarting: false
            // cancelled or closed: leave the game, stop client and server
            onVisibleChanged: {
                if (visible) { gameStarting = false; return }
                if (!gameStarting && !gameTableLoader.active) startWindow.leaveLanGame()
            }
        }
    }

    function showLogs() { dialog(logLoader).start() }
    function showSettings() { settingsDialog.openDialog(false) }
    function showAbout() { dialog(aboutLoader).start() }
    Loader { id: aboutLoader; active: false; sourceComponent: AboutDialog { } }
    Loader { id: logLoader; active: false; sourceComponent: LogFileDialog { } }

    menuBar: StartMenuBar {
        Menu {
            title: qsTranslate("startWindow", "&PokerTH")
            Action {
                text: qsTranslate("startWindow", "Start Local Game ...")
                icon.source: "qrc:/gfx/swbuttonlocalgame.png"
                shortcut: "Ctrl+N"
                onTriggered: startWindow.startLocalGame()
            }
            Action {
                text: qsTranslate("startWindow", "Internet Game ...")
                icon.source: "qrc:/gfx/swbuttoninternetgame.png"
                shortcut: "Ctrl+I"
                onTriggered: startWindow.internetGame()
            }
            Menu {
                title: qsTranslate("startWindow", "Network Game")
                Action {
                    text: qsTranslate("startWindow", "Create Network Game ...")
                    icon.source: "qrc:/gfx/swbuttoncreatenetworkgame.png"
                    onTriggered: startWindow.createNetworkGame()
                }
                Action {
                    text: qsTranslate("startWindow", "Join Network Game ...")
                    icon.source: "qrc:/gfx/swbuttonjoinnetworkgame.png"
                    onTriggered: startWindow.joinNetworkGame()
                }
            }
            Action {
                text: qsTranslate("startWindow", "About PokerTH")
                onTriggered: startWindow.showAbout()
            }
            Action {
                text: qsTranslate("startWindow", "Quit")
                icon.source: "qrc:/gfx/application_exit.png"
                shortcut: "Ctrl+Q"
                onTriggered: Qt.quit()
            }
        }
        Menu {
            title: qsTranslate("startWindow", "&Settings")
            Action {
                text: qsTranslate("startWindow", "Configure PokerTH ...")
                icon.source: "qrc:/gfx/systemsettings.png"
                onTriggered: startWindow.showSettings()
            }
        }
    }

    // centralwidget: background picture at the bottom centre, not scaled.
    Item {
        id: central
        anchors.fill: parent

        Image {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            source: ClassicStyle.appDataDir + "gfx/gui/misc/startwindowbg10_desktop.png"
        }

        Column {
            x: 121
            y: 53
            spacing: 6

            StartButton {
                objectName: "pushButtonStart_Local_Game"
                iconSource: "qrc:/gfx/swbuttonlocalgame.png"
                label: qsTranslate("startWindow", "&1 Start Local Game")
                onClicked: startWindow.startLocalGame()
            }
            StartButton {
                objectName: "pushButtonInternet_Game"
                iconSource: "qrc:/gfx/swbuttoninternetgame.png"
                label: qsTranslate("startWindow", "&2 Internet Game")
                onClicked: startWindow.internetGame()
            }
            StartButton {
                objectName: "pushButton_Create_Network_Game"
                iconSource: "qrc:/gfx/swbuttoncreatenetworkgame.png"
                label: qsTranslate("startWindow", "&3 Create Network Game")
                onClicked: startWindow.createNetworkGame()
            }
            StartButton {
                objectName: "pushButton_Join_Network_Game"
                iconSource: "qrc:/gfx/swbuttonjoinnetworkgame.png"
                label: qsTranslate("startWindow", "&4 Join Network Game")
                onClicked: startWindow.joinNetworkGame()
            }
            StartButton {
                objectName: "pushButton_Logs"
                iconSource: "qrc:/gfx/text-x-log.png"
                label: qsTranslate("startWindow", "&5 Logs")
                onClicked: startWindow.showLogs()
            }
        }
    }

    // settingsDialogImpl (the start window's "Configure PokerTH ...")
    SettingsDialog {
        id: settingsDialog
        onSettingsSaved: if (gameTableLoader.item) gameTableLoader.item.applySettings()
    }

}
