import QtQuick
import QtQuick.Window
import QtQuick.Controls.Fusion

import "components"
import "pages"
import "dialogs"
import "dialogs/internet"
import "widgets"
import "components/classic.js" as C
import "../config" as Config

// Classic mode: the start window of the widget client (startwindow.ui,
// startWindowImpl). Further windows (game table, lobby, dialogs) are
// separate windows as in the widget client.
ApplicationWindow {
    id: startWindow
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
        if (SettingsManager.readConfigInt("ShowGameSettingsDialogOnNewGame"))
            newGameDialog.open()
        else
            startNewLocalGame(({}))
    }
    function startNewLocalGame(values) {
        GameTable.startLocalGameWith(values)
        gameTableLoader.active = true
        startWindow.hide()
    }
    NewGameDialog {
        id: newGameDialog
        onAccepted: startWindow.startNewLocalGame(values())
    }
    function closeGameTable() {
        if (gameTableLoader.item) gameTableLoader.item.saveGeometry()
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
            visible: true
            onCloseRequested: startWindow.closeGameTable()
            onSettingsRequested: settingsDialog.openDialog(true)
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
        onRejected: if (!startWindow.lobbyUp) ServerConnection.cancelConnection()
    }
    InternetLoginDialog {
        id: loginDialog
        onLogin: function(name, password, guest, remember) {
            ServerConnection.submitLogin(name, password, guest, remember)
        }
        onRejected: if (!startWindow.lobbyUp) { connectDialog.close(); ServerConnection.cancelConnection() }
    }
    property bool lobbyUp: false
    Connections {
        target: ServerConnection
        function onLoginRequested() { loginDialog.start() }
        function onShowLobby() { startWindow.showLobby() }
        function onConnectionSucceeded() { startWindow.showLobby() }
        function onConnectionFailed(message) {
            connectDialog.close(); loginDialog.close()
            if (startWindow.lobbyUp) { lobbyDialog.hide(); startWindow.lobbyUp = false; startWindow.show() }
            netError.warning(qsTranslate("MyMessageDialog", "Error"), message)
        }
    }
    function showLobby() {
        if (lobbyUp) return
        lobbyUp = true
        connectDialog.close(); loginDialog.close()
        startWindow.hide()
        lobbyDialog.start()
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
    Connections {
        target: Lobby
        // MSG_NET_GAME_CLIENT_START: the lobby gives way to the table
        function onGameStarted() {
            if (!startWindow.lobbyUp) return
            lobbyDialog.hide()
            gameTableLoader.active = true
        }
    }
    function createNetworkGame() { console.log("[classic] create network game: todo") }
    function joinNetworkGame() { console.log("[classic] join network game: todo") }
    function showLogs() { console.log("[classic] logs: todo") }
    function showSettings() { settingsDialog.openDialog(false) }
    function showAbout() { console.log("[classic] about: todo") }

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
