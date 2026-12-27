import QtQuick
import QtQuick.Window
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import "../../components/classic.js" as C
import "../../components/countries.js" as Countries
import "qrc:/components" as Shared
import "qrc:/components/externallink.js" as ExtLink
import "qrc:/config" as Config

// gamelobbydialog.ui / gameLobbyDialogImpl: players, games, lobby chat and the
// info of the selected (or joined) game. A window of its own (Qt::Window,
// resizable); the geometry comes from Qt's layouts of the .ui form.
ApplicationWindow {
    id: lobby
    PaletteSync { window: lobby }
    objectName: "gameLobbyDialog"
    title: qsTranslate("gameLobbyDialog", "Internet Game Lobby")
    width: 875; height: 570
    visible: false
    font.family: C.fontFamily
    font.pixelSize: formLayout.fontPx
    color: palette.window

    // The font (and with it rows, icons, side columns) grows with the window:
    // one pixel above the widget client's at the initial size, up to 20 px.
    readonly property int baseFontPx: C.fontPx + 1
    readonly property real zoom: formLayout.fontPx / baseFontPx
    readonly property int rowPx: Math.round(20 * zoom)
    readonly property int iconPx: Math.round(16 * zoom)

    signal createGameRequested()
    signal closed()
    signal mailboxRequested(string playerName)

    function tr(s) { return qsTranslate("gameLobbyDialog", s) }
    function trImpl(s) { return qsTranslate("gameLobbyDialogImpl", s) }

    // ---- state as in gameLobbyDialogImpl --------------------------------
    property bool inGame: Lobby.isInGame
    property bool isGameAdmin: Lobby.isCurrentGameAdmin
    property int selectedGameId: 0          // a game picked in the list (not joined)
    readonly property int infoGameId: inGame ? Lobby.currentGameId : selectedGameId
    readonly property bool guestMode: Lobby.isMyPlayerGuest

    FormLayout {
        id: formLayout
        form: "gameLobbyDialog"
        window: lobby
        minFontPx: lobby.baseFontPx
        fontFor: function(w, h) {
            return Math.min(20, Math.round(lobby.baseFontPx * Math.sqrt(Math.min(w / 875, h / 570))))
        }
        onPlaced: lobby.placeSuggest()
        collectState: function(st) {
            var labels = ["label_connectedPlayersCounter", "label_runningGamesCounter", "label_openGamesCounter",
                          "label_rankings", "label_pokerthDotNet", "label_spectate", "label_typeText",
                          "label_StartCash", "label_SmallBlind", "label_blindsRaiseIntervall",
                          "label_blindsRaiseMode", "label_blindsList", "label_GameTiming"]
            for (var i = 0; i < labels.length; ++i) {
                var it = lobby.namedItem(labels[i])
                if (it) st[labels[i]] = { text: it.text, visible: it.visible }
            }
            var vis = ["label_gameType", "label_gameDesc2", "label_gameDesc3", "label_gameDesc4", "label_gameDesc5",
                       "label_gameDesc6", "label_gameDesc7", "label_typeIcon", "checkBox_fillUpWithComputerOpponents",
                       "pushButton_StartGame", "pushButton_Kick", "pushButton_Leave", "pushButton_CreateGame",
                       "pushButton_JoinGame", "groupBox_lobbyChat"]
            for (var j = 0; j < vis.length; ++j) {
                var v = lobby.namedItem(vis[j])
                if (v) st[vis[j]] = Object.assign(st[vis[j]] || {}, { visible: v.visible })
            }
            st["label_typeIcon"].text = " "
            st["label_mailbox"] = { text: lobby.mailboxHtml(":/gfx/mail.png") }
        }
    }
    function namedItem(name) { return findNamed(lobby.contentItem, name) }
    function findNamed(item, name) {
        for (var i = 0; i < item.children.length; ++i) {
            var c = item.children[i]
            if (c.objectName === name) return c
            var r = findNamed(c, name)
            if (r) return r
        }
        return null
    }

    // gameLobbyDialogImpl::exec() / clearDialog()
    function start() {
        readDialogSettings()
        selectedGameId = 0
        groupBox_lobbyChat.visible = SettingsManager.readConfigInt("UseLobbyChat") !== 0
        rebuildPlayers(); rebuildGames(); refreshGameInfo()
        formLayout.relayout()
        show(); raise(); requestActivate()
        lineEdit_ChatInput.forceActiveFocus()
        showRejoinWait()
        Qt.callLater(checkMyAvatar)
    }
    onClosing: function(close) { lobby.closed() }

    // readDialogSettings() / writeDialogSettings()
    function readDialogSettings() {
        comboBox_gameListFilter.currentIndex = SettingsManager.readConfigInt("DlgGameLobbyGameListFilterIndex")
        treeView_GameList.sortColumn = SettingsManager.readConfigInt("DlgGameLobbyGameListSortingSection")
        treeView_GameList.sortAscending = SettingsManager.readConfigInt("DlgGameLobbyGameListSortingOrder") === 0
        comboBox_nickListFilter.currentIndex = SettingsManager.readConfigInt("DlgGameLobbyNickListSortFilterIndex")
    }
    readonly property var cs: ClassicMode.settings

    // ---- game list (updateGameItem, MyGameListSortFilterProxyModel) -----
    property var games: []          // rows of the model, sorted and filtered
    function gameRows() {
        var list = [], m = Lobby.gameListModel
        for (var i = 0; ; ++i) {
            var g = m.get(i)
            if (g.gameId === undefined) break
            list.push(g)
        }
        return list
    }
    // "MeInThisGame" rows pass every filter
    function passesFilter(g, mine) {
        if (mine) return true
        var open = g.gameMode === 1, nonfull = g.playerCount < g.maxPlayers
        switch (comboBox_gameListFilter.currentIndex) {
        case 1: return open
        case 2: return open && nonfull
        case 3: return open && nonfull && !g.isPrivate
        case 4: return open && nonfull && g.isPrivate
        case 5: return open && nonfull && g.gameType === 4
        }
        return true
    }
    readonly property var typeIcons: ["", "qrc:/gfx/player_play.png", "qrc:/gfx/registered.png",
                                      "qrc:/gfx/list_add_user.png", "qrc:/gfx/cup.png"]
    function sortKey(g, col) {
        switch (col) {
        case 0: return g.gameName.toLowerCase()
        case 1: return g.playerCount * 1000 + g.maxPlayers
        case 2: return g.gameMode === 2 ? 1 : 0
        case 3: return g.gameType
        case 4: return g.isPrivate ? 1 : 0
        case 5: return ("0" + g.playerActionTimeoutSec).slice(-2)
        }
        return 0
    }
    function rebuildGames() {
        var all = gameRows(), me = Lobby.currentGameId, inGameNow = Lobby.isInGame
        var col = treeView_GameList.sortColumn, asc = treeView_GameList.sortAscending
        var running = 0, open = 0
        var list = []
        for (var i = 0; i < all.length; ++i) {
            var g = all[i]
            if (g.gameMode === 2) ++running; else ++open
            var mine = inGameNow && g.gameId === me
            if (passesFilter(g, mine)) list.push({ g: g, mine: mine })
        }
        list.sort(function(a, b) {
            var ka = sortKey(a.g, col), kb = sortKey(b.g, col)
            var r = ka < kb ? -1 : ka > kb ? 1 : 0
            return asc ? r : -r
        })
        games = list.map(function(e) { return e.g })
        var green = "#7f00ff00"  // QColor(0, 255, 0, 127), as in the widget client
        treeView_GameList.rows = list.map(function(e) {
            var g = e.g
            return { cols: [g.gameName, g.playerCount + "/" + g.maxPlayers,
                            g.gameMode === 2 ? lobby.trImpl("running") : lobby.trImpl("open"),
                            "", "", g.playerActionTimeoutSec + "s/" + g.delayBetweenHandsSec + "s"],
                     icons: ["", "", "", lobby.typeIcons[g.gameType] || "", g.isPrivate ? "qrc:/gfx/lock.png" : ""],
                     bg: e.mine ? green : undefined }
        })
        var cur = -1
        for (var k = 0; k < games.length; ++k) if (games[k].gameId === selectedGameId) cur = k
        treeView_GameList.currentRow = cur
        if (cur < 0 && !inGameNow) selectedGameId = 0
        runningGames = running; openGames = open
    }
    property int runningGames: 0
    property int openGames: 0

    // ---- nick list (MyNickListSortFilterProxyModel) ----------------------
    property var players: []
    function rebuildPlayers() {
        var all = Lobby.allPlayers()
        var mode = comboBox_nickListFilter.currentIndex
        var needle = lineEdit_searchForPlayers.text === lobby.tr("search for player ...") ? "" : lineEdit_searchForPlayers.text.toLowerCase()
        var list = all.filter(function(p) {
            if (needle !== "" && p.playerName.toLowerCase().indexOf(needle) < 0) return false
            return mode !== 2 || !p.gameId
        })
        var byCountry = mode === 1 || (mode === 2 && lastNickSortCountry)
        list.sort(function(a, b) {
            var ka = byCountry ? (a.countryCode || "").toUpperCase() + a.playerName.toLowerCase() : a.playerName.toLowerCase()
            var kb = byCountry ? (b.countryCode || "").toUpperCase() + b.playerName.toLowerCase() : b.playerName.toLowerCase()
            return ka < kb ? -1 : ka > kb ? 1 : 0
        })
        players = list
        treeView_NickList.rows = list.map(function(p) {
            // the vector flags of the modern client: sharp at every size
            // (undefined.png is blank and only keeps the names aligned)
            var flag = (p.isGuest || !p.countryCode) ? "qrc:/cflags/cflags/undefined.png"
                                                     : "qrc:/resources/cflags/" + p.countryCode + ".svg"
            return { cols: [p.playerName], icons: [flag],
                     tip: p.isGuest ? "" : Countries.fullName(p.countryCode) }
        })
        connectedPlayers = all.length
    }
    property int connectedPlayers: 0
    property bool lastNickSortCountry: false

    // ---- game info (gameSelected / joinedGameDialogUpdate) ---------------
    property var info: ({})
    Shared.CommunitySuggest {
        id: communitySuggest
        info: { Lobby.gameListRevision; return Lobby.currentGameId ? Lobby.currentGameInfo() : ({}) }
        isGameAdmin: lobby.isGameAdmin
    }
    function placeSuggest() {
        if (!pushButton_suggest.visible) return
        var b = pushButton_suggest, d = textBrowser_ChatDisplay, row = b.implicitHeight + 6
        b.width = b.implicitWidth; b.height = b.implicitHeight
        b.x = d.x + d.width - b.width; b.y = d.y
        d.y += row; d.height -= row
    }
    function gameInfoOf(id) {
        if (!id) return null
        if (inGame && id === Lobby.currentGameId) {
            var c = Lobby.currentGameInfo()
            return { gameName: c.name, gameType: c.gameType, maxPlayers: c.maxPlayers, startMoney: c.startMoney,
                     firstSmallBlind: c.firstSmallBlind, raiseIntervalMode: c.raiseIntervalMode,
                     raiseEveryHands: c.raiseEveryHands, raiseEveryMinutes: c.raiseEveryMinutes,
                     raiseMode: c.raiseMode, manualBlinds: c.manualBlinds,
                     playerActionTimeoutSec: c.playerActionTimeoutSec, delayBetweenHandsSec: c.delayBetweenHandsSec }
        }
        var all = gameRows()
        for (var i = 0; i < all.length; ++i) if (all[i].gameId === id) return all[i]
        return null
    }
    function num(v) { return Number(v).toLocaleString(Qt.locale(), "f", 0) }
    function refreshGameInfo() {
        var g = gameInfoOf(infoGameId)
        var show = !!g
        groupBox_GameInfo.enabled = show
        groupBox_GameInfo.title = show ? lobby.trImpl("Game Info") + " - " + g.gameName : lobby.tr("Game Info")
        label_gameType.visible = show
        for (var d = 2; d <= 7; ++d) lobby.namedItem("label_gameDesc" + d).visible = show
        if (show) {
            var types = ["", "Standard", "Registered players only", "Invited players only", "Ranking game"]
            typeIcon.source = typeIcons[g.gameType] || ""
            label_typeText.text = lobby.trImpl(types[g.gameType] || "")
            label_StartCash.text = num(g.startMoney)
            label_SmallBlind.text = num(g.firstSmallBlind)
            label_blindsRaiseIntervall.text = g.raiseIntervalMode === 1
                    ? g.raiseEveryHands + " " + lobby.trImpl("hands")
                    : g.raiseEveryMinutes + " " + lobby.trImpl("minutes")
            var manual = g.raiseMode !== 1
            label_blindsRaiseMode.text = manual ? lobby.trImpl("manual blinds order") : lobby.trImpl("double blinds")
            label_blindsList.visible = manual; label_gameDesc6.visible = manual
            var bl = g.manualBlinds || (g.manualBlindsText ? g.manualBlindsText.split(",") : [])
            label_blindsList.text = bl.map(function(x) { return num(parseInt(x)) }).join(", ")
            label_GameTiming.text = g.playerActionTimeoutSec + " " + lobby.trImpl("sec (action)") + "\n"
                                  + g.delayBetweenHandsSec + " " + lobby.trImpl("sec (hand delay)")
        } else {
            typeIcon.source = ""
            label_typeText.text = " "
            label_StartCash.text = label_SmallBlind.text = label_blindsRaiseIntervall.text = ""
            label_blindsRaiseMode.text = label_blindsList.text = label_GameTiming.text = ""
        }
        var pl = show ? Lobby.gamePlayersInGame(infoGameId) : []
        var sp = show ? Lobby.gameSpectatorsInGame(infoGameId) : []
        var green = "#7f00ff00"
        treeWidget_connectedPlayers.rows = pl.map(function(p) {
            return { cols: [p.playerName], icons: [p.avatarUrl || ""], bg: p.isGameAdmin ? green : undefined, playerId: p.playerId,
                     isGuest: p.isGuest }
        })
        treeWidget_connectedSpectators.rows = sp.map(function(p) { return { cols: [p.playerName], playerId: p.playerId } })
        tabWidget_playerSpectators.tabs = [lobby.trImpl("Players (%1)").arg(pl.length), lobby.trImpl("Spectators (%1)").arg(sp.length)]
        // checkPlayerQuantity()
        var adminControls = inGame && isGameAdmin && g && g.gameType !== 4
        pushButton_Kick.visible = adminControls
        pushButton_StartGame.visible = adminControls
        checkBox_fillUpWithComputerOpponents.visible = adminControls
        pushButton_StartGame.enabled = pl.length >= 2 && !Lobby.rejoinWaiting
        gameIsFull = show && pl.length >= g.maxPlayers
        if (!gameIsFull) autoStartTimer.stop()
        pushButton_Leave.visible = inGame
        pushButton_CreateGame.visible = !inGame
        pushButton_JoinGame.visible = !inGame
        pushButton_JoinGame.enabled = !inGame && selectedGameId !== 0
        formLayout.relayoutLater()
    }

    Connections {
        target: Lobby
        function onGameListRevisionChanged() { lobby.rebuildGames(); lobby.refreshGameInfo() }
        function onPlayerListRevisionChanged() { lobby.rebuildPlayers() }
        function onIsInGameChanged() {
            lobby.endStartWait()
            lobby.selectedGameId = 0; lobby.rebuildGames(); lobby.refreshGameInfo()
        }
        function onIsCurrentGameAdminChanged() { lobby.refreshGameInfo() }
        function onCurrentGameIdChanged() { lobby.refreshGameInfo() }
    }

    // ---- the way to the start of the game ---------------------------------
    // The countdown of a full game (showAutoStartTimer()), "Starting game" when
    // the start takes longer than two seconds, the wait after a rejoin and the
    // hint of an invite-only game; the notes do not block the lobby.
    property bool gameIsFull: false
    property bool startPending: false       // locks "Leave Game" as the note is up
    function endStartWait() {
        autoStartTimer.stop(); waitStartTimer.stop(); inviteInfoTimer.stop()
        waitStartBox.close(); inviteInfoBox.close()
        startPending = false
    }
    function showRejoinWait() {
        if (Lobby.rejoinWaiting && lobby.visible) { autoStartTimer.stop(); waitRejoinBox.open() }
        else waitRejoinBox.close()
    }
    onVisibleChanged: if (!visible) { endStartWait(); waitRejoinBox.close() }
    Connections {
        target: Lobby
        function onGameFull() { if (lobby.visible && lobby.inGame) autoStartTimer.begin() }
        function onGameStartSyncing() { if (lobby.visible) waitStartTimer.restart() }
        function onGameStarted() { lobby.endStartWait() }
        function onReturnToWaitRoom() { lobby.endStartWait() }
        function onRejoinWaitingChanged() { lobby.showRejoinWait(); lobby.refreshGameInfo() }
        function onSelfJoinedGame() {
            if (Lobby.currentGameInfo().gameType === 3) inviteInfoTimer.restart()
        }
    }
    Timer {
        id: autoStartTimer
        property int counter: 0
        interval: 1000; repeat: true
        function begin() { counter = 6; restart() }
        onTriggered: if (--counter <= 0) stop()
    }
    Timer {
        id: waitStartTimer
        interval: 2000
        onTriggered: { lobby.startPending = true; waitStartBox.open() }
    }
    Timer {
        id: inviteInfoTimer
        interval: 1000
        onTriggered: if (lobby.visible && lobby.inGame && inviteInfoBox.wanted()) inviteInfoBox.open()
    }
    WMessageBox {
        id: waitStartBox
        modality: Qt.NonModal
        title: "PokerTH"
        text: lobby.trImpl("Starting game. Please wait ...")
        buttons: []
    }
    WMessageBox {
        id: waitRejoinBox
        modality: Qt.NonModal
        title: "PokerTH"
        text: qsTranslate("GameWaitPage", "Waiting for the start of the next hand to rejoin the game")
        buttons: []
    }
    WMessageBox {
        id: inviteInfoBox
        modality: Qt.NonModal
        messageId: 2        // INFO_AFTER_JOIN_INVITE_GAME
        title: lobby.trImpl("PokerTH - Info Message")
        text: qsTranslate("gameLobbyDialogImpl", "You have entered a game with type \"invite-only\".\nFeel free to invite other players by right-clicking on their nick in the available players list.")
        iconSource: "qrc:/gfx/ktip.png"; iconSize: 50
        buttons: ["ok"]
    }

    // checkMyAvatar(): the server no longer delivers the own avatar; asked once
    // per program run, not on top of a rejoin offer
    function checkMyAvatar() {
        if (visible && Lobby.rejoinOfferGameId === 0 && SettingsManager.takeMyAvatarWarning()) avatarQuestion.open()
    }
    WMessageBox {
        id: avatarQuestion
        title: qsTranslate("gameLobbyDialogImpl", "Your avatar is no longer shown")
        text: qsTranslate("gameLobbyDialogImpl", "Other players do not see your avatar any more: the image exceeds what the server accepts - either in file size or in image dimensions.\n\nShall PokerTH scale it down for you? The new avatar becomes active the next time you log in.")
        iconSource: "image://classicicon/question"
        buttons: ["yes", "no"]
        onAccepted: {
            if (SettingsManager.fixMyAvatar())
                msg.information(qsTranslate("gameLobbyDialogImpl", "Avatar adjusted"),
                                qsTranslate("gameLobbyDialogImpl", "Your avatar has been scaled down. Other players will see it again after your next login."))
            else
                msg.warning(qsTranslate("gameLobbyDialogImpl", "Avatar File Error"),
                            qsTranslate("gameLobbyDialogImpl", "The picture could not be converted.\nPlease choose a different avatar in the settings!"))
        }
    }

    // joinGame(): a private game asks for the password
    function joinSelected() {
        if (inGame || !selectedGameId) return
        var g = gameInfoOf(selectedGameId)
        if (g && g.isPrivate) {
            passwordDialog.ask(lobby.trImpl("Joining a private Game"),
                               lobby.trImpl("You are about to join a private game. Please enter the password!"), true,
                               function(pw) { Lobby.joinGame(lobby.selectedGameId, pw) })
        } else {
            Lobby.joinGame(selectedGameId, "")
        }
    }
    WInputDialog { id: passwordDialog }
    CreateInternetGameDialog { id: createDialog }
    property alias createDialog: createDialog

    // ---- widgets of the form ---------------------------------------------
    WLineEdit {
        id: lineEdit_searchForPlayers; objectName: "lineEdit_searchForPlayers"
        x: 5; y: 5; width: 165; height: 22
        text: lobby.tr("search for player ...")
        onActiveFocusChanged: if (activeFocus && text === lobby.tr("search for player ...")) text = ""
        onTextChanged: lobby.rebuildPlayers()
    }
    WComboBox {
        id: comboBox_gameListFilter; objectName: "comboBox_gameListFilter"
        x: 177; y: 5; width: 416; height: 22
        model: [lobby.tr("0 - No game list filter"), lobby.tr("1 - Show open games"),
                lobby.tr("2 - Show open & non-full games"), lobby.tr("3 - Show open & non-full & non-private games"),
                lobby.tr("4 - Show open & non-full & private games"), lobby.tr("5 - Show open & non-full & ranking games")]
        onActivated: { lobby.cs.writeInt("DlgGameLobbyGameListFilterIndex", currentIndex); SettingsManager.saveConfig() }
        onCurrentIndexChanged: lobby.rebuildGames()
    }
    WTreeWidget {
        id: treeView_NickList; objectName: "treeView_NickList"
        x: 5; y: 31; width: 165; height: 484
        headers: [lobby.tr("Available Players")]
        columnWidths: [100]     // (stretched to the width)
        sortIndicator: false
        rowHeight: lobby.rowPx; headerRowHeight: lobby.rowPx
        // flags in 3:2
        iconHeight: Math.round(14 * lobby.zoom); iconWidth: Math.round(iconHeight * 1.5)
    }
    WComboBox {
        id: comboBox_nickListFilter; objectName: "comboBox_nickListFilter"
        x: 5; y: 519; width: 165; height: 22
        model: [lobby.tr("Sort alphabetically"), lobby.tr("Sort by country"), lobby.tr("Display idle players")]
        onActivated: {
            lobby.cs.writeInt("DlgGameLobbyNickListSortFilterIndex", currentIndex); SettingsManager.saveConfig()
        }
        // "idle" keeps the order chosen before, also the one restored at the start
        onCurrentIndexChanged: {
            if (currentIndex !== 2) lobby.lastNickSortCountry = currentIndex === 1
            lobby.rebuildPlayers()
        }
    }
    WTreeWidget {
        id: treeView_GameList; objectName: "treeView_GameList"
        x: 177; y: 31; width: 416; height: 248
        headers: [lobby.trImpl("Game"), lobby.trImpl("Players"), lobby.trImpl("State"),
                  lobby.trImpl("T"), lobby.trImpl("P"), lobby.trImpl("Time")]
        rowHeight: lobby.rowPx; headerRowHeight: lobby.rowPx
        iconWidth: lobby.iconPx; iconHeight: lobby.iconPx
        // the name gets the room the other columns (and a scroll bar) leave
        columnWidths: {
            var z = lobby.zoom, w = [58, 68, 27, 27, 56].map(function(c) { return Math.round(c * z) })
            var others = w.reduce(function(a, b) { return a + b }, 0)
            var bar = rows.length * rowHeight > height - 2 - headerHeight ? 14 : 0
            return [Math.max(Math.round(130 * z), width - 2 - bar - others)].concat(w)
        }
        sortOnHeaderClick: true
        onHeaderClicked: function(col) {
            if (col === sortColumn) sortAscending = !sortAscending
            else { sortColumn = col; sortAscending = true }
            lobby.cs.writeInt("DlgGameLobbyGameListSortingSection", sortColumn)
            lobby.cs.writeInt("DlgGameLobbyGameListSortingOrder", sortAscending ? 0 : 1)
            SettingsManager.saveConfig()
            lobby.rebuildGames()
        }
        onActivated: function(row) {
            if (lobby.inGame) return
            lobby.selectedGameId = lobby.games[row] ? lobby.games[row].gameId : 0
            lobby.refreshGameInfo()
        }
        onDoubleClicked: function(row) { lobby.joinSelected() }
    }
    WLabel {
        id: label_spectate; objectName: "label_spectate"
        x: 177; y: 283; width: 61; height: 24
        textFormat: Text.RichText
        text: "<a href='https://www.pokerth.net/live'><b>" + lobby.trImpl("Spectate") + "</b></a>"
        onLinkActivated: function(link) { ExtLink.open(link) }
    }
    WPushButton {
        id: pushButton_CreateGame; objectName: "pushButton_CreateGame"
        x: 389; y: 283; width: 108; height: 24
        label: lobby.tr("&Create Game")
        icon.source: "qrc:/gfx/list_add.png"
        onClicked: createDialog.start(lobby.guestMode, Lobby.myPlayerName)
    }
    WPushButton {
        id: pushButton_JoinGame; objectName: "pushButton_JoinGame"
        x: 503; y: 283; width: 90; height: 24
        enabled: false
        label: lobby.tr("&Join Game")
        icon.source: "qrc:/gfx/go-next-view.png"
        onClicked: lobby.joinSelected()
    }
    WGroupBox {
        id: groupBox_lobbyChat; objectName: "groupBox_lobbyChat"
        x: 177; y: 311; width: 416; height: 230
        title: lobby.tr("Lobby-Chat")
        // The community "suggest" for BBC/WEC invite games (logic shared with
        // the modern waiting room), as in the widget client: compact at the
        // top right above the chat history, which moves one row down
        // (placeSuggest; the button is not part of the .ui form).
        WPushButton {
            id: pushButton_suggest; objectName: "pushButton_suggest"
            visible: communitySuggest.canSuggest
            enabled: !communitySuggest.busy
            text: qsTranslate("GameWaitPage", "Suggest players")
            onClicked: communitySuggest.run()
            onVisibleChanged: formLayout.relayoutLater()
        }
        WTextBrowser {
            id: textBrowser_ChatDisplay; objectName: "textBrowser_ChatDisplay"
            x: 10; y: 22; width: 396; height: 170
            chatSource: Lobby
            chatDark: palette.base.hslLightness < 0.5
            chatTranslator: Lobby.chatTranslator
            onLinkActivated: function(link) { ExtLink.open(link) }
        }
        WLineEdit {
            id: lineEdit_ChatInput; objectName: "lineEdit_ChatInput"
            x: 10; y: 192; width: 396; height: 28
            rightPadding: lobbyChatTools.actionsWidth
            enabled: !lobby.guestMode
            text: lobby.guestMode ? lobby.trImpl("Chat is only available to registered players.") : ""
            onAccepted: {
                if (lobby.guestMode || text.trim() === "") return
                Lobby.sendChatMessage(text)
                lobbyChatTools.sent(text)
                text = ""
            }
            Keys.onPressed: (event) => lobbyChatTools.handleKey(event)
            ChatEmojiTools {
                id: lobbyChatTools; input: lineEdit_ChatInput; enabled: parent.enabled
                renderScale: lobby.zoom
                historyEdit: textBrowser_ChatDisplay.textEdit
                nickList: { var _r = Lobby.playerListRevision; return Lobby.playerNickList() }
                historyStore: Config.StaticData.lobbyChatHistory
            }
        }
    }
    WGroupBox {
        id: groupBox_GameInfo; objectName: "groupBox_GameInfo"
        x: 600; y: 5; width: 270; height: 536
        title: lobby.tr("Game Info")
        enabled: false
        WTabWidget {
            id: tabWidget_playerSpectators; objectName: "tabWidget_playerSpectators"
            x: 9; y: 22; width: 252; height: 222
            tabs: [lobby.trImpl("Players (%1)").arg(0), lobby.trImpl("Spectators (%1)").arg(0)]
            Item {
                id: tab_players; objectName: "tab_players"
                x: 2; y: 26; width: 248; height: 194
                visible: tabWidget_playerSpectators.currentIndex === 0
                WTreeWidget {
                    id: treeWidget_connectedPlayers; objectName: "treeWidget_connectedPlayers"
                    rowHeight: lobby.rowPx; indent: 6
                    iconWidth: lobby.iconPx; iconHeight: lobby.iconPx
                    x: 0; y: 0; width: 248; height: 194
                    headers: [""]; headerVisible: false; sortIndicator: false
                    columnWidths: [100]     // (stretched to the width)
                    onActivated: function(row) { pushButton_Kick.enabled = lobby.isGameAdmin }
                }
            }
            Item {
                id: tab_spectators; objectName: "tab_spectators"
                x: 2; y: 26; width: 248; height: 194
                visible: tabWidget_playerSpectators.currentIndex === 1
                WTreeWidget {
                    id: treeWidget_connectedSpectators; objectName: "treeWidget_connectedSpectators"
                    rowHeight: lobby.rowPx; indent: 6
                    iconWidth: lobby.iconPx; iconHeight: lobby.iconPx
                    x: 0; y: 0; width: 248; height: 194
                    headers: [""]; headerVisible: false; sortIndicator: false
                    columnWidths: [100]     // (stretched to the width)
                }
            }
        }
        WScrollArea {
            id: scrollArea_gameInfos; objectName: "scrollArea_gameInfos"
            x: 9; y: 245; width: 252; height: 213
            Item {
                id: scrollAreaWidgetContents; objectName: "scrollAreaWidgetContents"
                x: 1; y: 1; width: 250; height: 211
                component InfoLabel: WLabel {
                    verticalAlignment: Text.AlignTop; wrapMode: Text.WordWrap
                }
                component DescLabel: WLabel {
                    verticalAlignment: Text.AlignTop; horizontalAlignment: Text.AlignRight; wrapMode: Text.WordWrap
                }
                DescLabel { id: label_gameType; objectName: "label_gameType"; visible: false
                            text: lobby.tr("Game type:") }
                Item {
                    id: label_typeIcon; objectName: "label_typeIcon"
                    property string text: " "
                    Image { id: typeIcon; anchors.right: parent.right; width: 16; height: 16 }
                }
                InfoLabel { id: label_typeText; objectName: "label_typeText"; text: " " }
                DescLabel { id: label_gameDesc2; objectName: "label_gameDesc2"; visible: false; text: lobby.tr("Start Cash:") }
                InfoLabel { id: label_StartCash; objectName: "label_StartCash"; color: palette.link }
                DescLabel { id: label_gameDesc3; objectName: "label_gameDesc3"; visible: false; text: lobby.tr("First small blind:") }
                InfoLabel { id: label_SmallBlind; objectName: "label_SmallBlind"; color: palette.link }
                DescLabel { id: label_gameDesc4; objectName: "label_gameDesc4"; visible: false; text: lobby.tr("Blinds raise interval:") }
                InfoLabel { id: label_blindsRaiseIntervall; objectName: "label_blindsRaiseIntervall"; color: palette.link }
                DescLabel { id: label_gameDesc5; objectName: "label_gameDesc5"; visible: false; text: lobby.tr("Blinds raise mode:") }
                InfoLabel { id: label_blindsRaiseMode; objectName: "label_blindsRaiseMode"; color: palette.link }
                DescLabel { id: label_gameDesc6; objectName: "label_gameDesc6"; visible: false; text: lobby.tr("Manual blinds list:") }
                InfoLabel { id: label_blindsList; objectName: "label_blindsList"; color: palette.link }
                DescLabel { id: label_gameDesc7; objectName: "label_gameDesc7"; visible: false; text: lobby.tr("Timing:") }
                InfoLabel { id: label_GameTiming; objectName: "label_GameTiming"; color: palette.link }
            }
        }
        // autoStartTimerOverlay: centred over the game infos
        Rectangle {
            objectName: "autoStartOverlay"
            visible: autoStartTimer.running
            z: 1
            anchors.centerIn: scrollArea_gameInfos
            width: Math.round(190 * lobby.zoom); height: Math.round(50 * lobby.zoom)
            color: Qt.rgba(1, 1, 1, 210 / 255)
            border.color: Qt.darker(lobby.palette.window, 1.4)
            WLabel {
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                textFormat: Text.RichText
                font.pixelSize: Math.round(11 * lobby.zoom)
                color: "#008B00"
                text: lobby.trImpl("The game will start in<br><b>%1</b> seconds.").arg(autoStartTimer.counter)
            }
        }
        WCheckBox {
            id: checkBox_fillUpWithComputerOpponents; objectName: "checkBox_fillUpWithComputerOpponents"
            visible: false
            iconSource: "qrc:/gfx/swbuttonlocalgame.png"
            text: lobby.tr("Fill up with computer opponents")
        }
        WPushButton {
            id: pushButton_StartGame; objectName: "pushButton_StartGame"
            visible: false; enabled: false
            label: lobby.tr("&Start Game")
            icon.source: "qrc:/gfx/dialog_ok_apply.png"
            onClicked: Lobby.startGame(checkBox_fillUpWithComputerOpponents.checked)
            // blinkingStartButtonAnimation(): a full game waits for the admin
            property bool blink: false
            Timer {
                interval: 1000; repeat: true
                running: lobby.visible && lobby.gameIsFull && pushButton_StartGame.visible && pushButton_StartGame.enabled
                onRunningChanged: pushButton_StartGame.blink = false
                onTriggered: pushButton_StartGame.blink = !pushButton_StartGame.blink
            }
            palette.button: blink ? "#ff0000" : lobby.palette.button
            palette.buttonText: blink ? "#ffffff" : enabled ? lobby.palette.buttonText : lobby.palette.disabled.buttonText
        }
        WPushButton {
            id: pushButton_Kick; objectName: "pushButton_Kick"
            visible: false; enabled: false
            label: lobby.tr("&Kick Player")
            icon.source: "qrc:/gfx/list-remove.png"
            onClicked: {
                var r = treeWidget_connectedPlayers.rows[treeWidget_connectedPlayers.currentRow]
                if (r && r.cols[0] === Lobby.myPlayerName)
                    msg.warning(lobby.trImpl("Server Error"), lobby.trImpl("You should not kick yourself from this game!"))
                else if (r) Lobby.kickPlayer(r.playerId)
                enabled = false
            }
        }
        WPushButton {
            id: pushButton_Leave; objectName: "pushButton_Leave"
            visible: false
            label: lobby.tr("&Leave Game")
            icon.source: "qrc:/gfx/go-previous-view.png"
            enabled: !lobby.startPending && !Lobby.rejoinWaiting
            onClicked: Lobby.leaveGame()
        }
    }
    WLabel {
        id: label_connectedPlayersCounter; objectName: "label_connectedPlayersCounter"
        text: lobby.trImpl("connected players: %1").arg(lobby.connectedPlayers)
    }
    // (the widget client swaps these two names; the texts are what counts)
    WLabel {
        id: label_runningGamesCounter; objectName: "label_runningGamesCounter"
        text: " | " + lobby.trImpl("open games: %1").arg(lobby.openGames)
    }
    WLabel {
        id: label_openGamesCounter; objectName: "label_openGamesCounter"
        text: " | " + lobby.trImpl("running games: %1").arg(lobby.runningGames)
    }
    WLabel {
        id: label_rankings; objectName: "label_rankings"
        textFormat: Text.RichText
        text: "<a href='http://online-ranking.pokerth.net'>" + lobby.trImpl("Click here to view the online rankings") + "</a>"
        onLinkActivated: function(link) { ExtLink.open(link) }
    }
    WLabel {
        id: label_pokerthDotNet; objectName: "label_pokerthDotNet"
        textFormat: Text.RichText
        text: "<a href='https://www.pokerth.net'>https://www.pokerth.net</a>"
        onLinkActivated: function(link) { ExtLink.open(link) }
    }
    // ---- private messages (classic addition: the inbox link) ------------
    readonly property int unreadPm: Lobby.unreadPrivateMessages
    function mailboxHtml(iconPath) {
        var t = unreadPm > 0 ? qsTranslate("PrivateMessageDialog", "Messages (%1)").arg(unreadPm)
                             : qsTranslate("PrivateMessageDialog", "Messages")
        return "<img src='" + iconPath + "' width='16' height='16' align='middle'>&nbsp;<a href='#mailbox'>"
               + (unreadPm > 0 ? "<b>" + t + "</b>" : t) + "</a>"
    }
    onUnreadPmChanged: formLayout.relayoutLater()
    // The geometry comes from the rich text with the icon (collectState); the
    // icon is drawn as an image of its own, so the link text keeps the baseline
    // of the other link labels in this row (an inline <img align=middle>
    // shifts it).
    WLabel {
        id: label_mailbox; objectName: "label_mailbox"
        textFormat: Text.RichText
        leftPadding: 16 + mailboxSpace.advanceWidth
        text: {
            var t = lobby.unreadPm > 0 ? qsTranslate("PrivateMessageDialog", "Messages (%1)").arg(lobby.unreadPm)
                                       : qsTranslate("PrivateMessageDialog", "Messages")
            return "<a href='#mailbox'>" + (lobby.unreadPm > 0 ? "<b>" + t + "</b>" : t) + "</a>"
        }
        onLinkActivated: lobby.mailboxRequested("")
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TextMetrics { id: mailboxSpace; font: label_mailbox.font; text: "\u00a0" }
        Image {
            x: 0; anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16
            source: "qrc:/gfx/mail.png"
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lobby.mailboxRequested("") }
            // unread badge as on the modern client's inbox icon (pokerth.qml)
            Rectangle {
                visible: lobby.unreadPm > 0
                anchors.top: parent.top; anchors.right: parent.right
                anchors.topMargin: -7; anchors.rightMargin: -4
                width: Math.max(14, unreadText.implicitWidth + 6); height: 14
                radius: 7
                color: "#e05050"     // Theme.colorDanger of the modern client
                border.color: lobby.palette.window; border.width: 1
                Text {
                    id: unreadText
                    anchors.centerIn: parent
                    text: lobby.unreadPm > 9 ? "9+" : lobby.unreadPm
                    color: "#ffffff"
                    font.pixelSize: 9; font.bold: true
                    renderType: Text.NativeRendering
                }
            }
        }
    }
    // gameLobbyDialogImpl::showNickListContextMenu()
    Menu {
        id: nickMenu
        property var player: null
        // QMenu grows with its longest entry ("Send private message to <nick>")
        width: { var w = 200
                 for (var i = 0; i < count; ++i) { var it = itemAt(i); if (it) w = Math.max(w, it.implicitWidth) }
                 return w + leftPadding + rightPadding }
        readonly property bool canIgnore: !!player && !player.isGuest && player.playerName !== Lobby.myPlayerName
        readonly property bool ignored: { var _r = Lobby.playerIgnoreListRevision
                                          return !!player && Lobby.isPlayerIgnored(player.playerId) }
        MenuItem {
            icon.source: "qrc:/gfx/mail.png"; icon.color: "transparent"
            readonly property bool can: !!nickMenu.player && !lobby.guestMode && !nickMenu.player.isGuest
                                        && nickMenu.player.playerName !== Lobby.myPlayerName
            enabled: can
            text: can ? qsTranslate("gameLobbyDialogImpl", "Send private message to %1").arg(nickMenu.player.playerName)
                      : qsTranslate("gameLobbyDialogImpl", "Send private message ...")
            onTriggered: lobby.mailboxRequested(nickMenu.player.playerName)
        }
        // invite-only game: Lobby.canInviteFromCurrentGame as on the modern client
        MenuItem {
            icon.source: "qrc:/gfx/list_add_user.png"; icon.color: "transparent"
            readonly property bool can: !!nickMenu.player && Lobby.canInviteFromCurrentGame
                                        && !nickMenu.player.isGuest
                                        && nickMenu.player.playerName !== Lobby.myPlayerName
            enabled: can
            text: can ? qsTranslate("gameLobbyDialogImpl", "Invite %1").arg(nickMenu.player.playerName)
                      : qsTranslate("gameLobbyDialogImpl", "Invite player ...")
            onTriggered: Lobby.invitePlayer(nickMenu.player.playerId)
        }
        MenuItem {
            icon.source: "qrc:/gfx/im-ban-user.png"; icon.color: "transparent"
            readonly property bool can: nickMenu.canIgnore && !nickMenu.ignored
            enabled: can
            text: can ? qsTranslate("gameLobbyDialogImpl", "Ignore %1").arg(nickMenu.player.playerName)
                      : qsTranslate("gameLobbyDialogImpl", "Ignore player ...")
            onTriggered: confirmBox.ask(qsTranslate("PlayerListItem", "Are you sure you want to ignore \"%1\"?").arg(nickMenu.player.playerName),
                                        function(id) { Lobby.ignorePlayer(id) }, nickMenu.player.playerId)
        }
        MenuItem {
            icon.source: "qrc:/gfx/dialog_ok_apply.png"; icon.color: "transparent"
            readonly property bool can: nickMenu.canIgnore && nickMenu.ignored
            enabled: can
            text: can ? qsTranslate("gameLobbyDialogImpl", "Unignore %1").arg(nickMenu.player.playerName)
                      : qsTranslate("gameLobbyDialogImpl", "Unignore player ...")
            onTriggered: confirmBox.ask(qsTranslate("PlayerListItem", "Are you sure you want to unignore \"%1\"?").arg(nickMenu.player.playerName),
                                        function(id) { Lobby.unignorePlayer(id) }, nickMenu.player.playerId)
        }
        // nickListPlayerInfoSubMenu: where the player sits right now
        Menu {
            id: nickInfoMenu
            title: qsTranslate("gameLobbyDialogImpl", "Player infos ...")
            icon.source: "qrc:/gfx/dialog-information.png"; icon.color: "transparent"
            width: Math.max(150, nickInfoItem.implicitWidth) + leftPadding + rightPadding
            MenuItem {
                id: nickInfoItem
                text: { var _r = Lobby.gameListRevision
                        if (!nickMenu.player) return ""
                        var g = Lobby.playerInGameName(nickMenu.player.playerId)
                        return g !== "" ? qsTranslate("gameLobbyDialogImpl", "%1 is playing in \"%2\".").arg(nickMenu.player.playerName).arg(g)
                                        : qsTranslate("gameLobbyDialogImpl", "%1 is not playing at the moment.").arg(nickMenu.player.playerName) }
            }
        }
        // gameLobbyDialogImpl::openPlayerStats1(): the profile on pokerth.net
        MenuItem {
            icon.source: "qrc:/gfx/view-statistics.png"; icon.color: "transparent"
            enabled: !!nickMenu.player && !nickMenu.player.isGuest
            text: qsTranslate("PlayerListItem", "Show player stats")
            onTriggered: lobby.openPlayerStats(nickMenu.player.playerName)
        }
        // nickListAdminSubMenu: server admins only, never on oneself
        Menu {
            id: nickAdminMenu
            title: qsTranslate("gameLobbyDialogImpl", "Admin action ...")
            MenuItem {
                text: qsTranslate("gameLobbyDialogImpl", "Total kickban")
                enabled: !!nickMenu.player && nickMenu.player.playerName !== Lobby.myPlayerName
                onTriggered: confirmBox.ask(qsTranslate("gameLobbyDialogImpl", "Are you sure you want to total kickban the player: \"%1\"?")
                                                .arg(nickMenu.player.playerName),
                                            function(id) { Lobby.adminBanPlayer(id) }, nickMenu.player.playerId)
            }
        }
    }
    // gameLobbyDialogImpl::showConnectedPlayersContextMenu(): not for guests
    Menu {
        id: connectedMenu
        property string playerName: ""
        width: connectedStatsItem.implicitWidth + leftPadding + rightPadding
        MenuItem {
            id: connectedStatsItem; objectName: "connectedStatsItem"
            icon.source: "qrc:/gfx/view-statistics.png"; icon.color: "transparent"
            text: qsTranslate("PlayerListItem", "Show player stats")
            onTriggered: lobby.openPlayerStats(connectedMenu.playerName)
        }
    }
    Connections {
        target: treeWidget_connectedPlayers
        function onContextMenuRequested(row, x, y) {
            var r = treeWidget_connectedPlayers.rows[row]
            if (!r || r.isGuest) return
            connectedMenu.playerName = r.cols[0]
            var p = treeWidget_connectedPlayers.mapToItem(lobby.contentItem, x + 5, y)
            connectedMenu.popup(p.x, p.y)
        }
    }
    function openPlayerStats(nick) {
        ExtLink.open("https://www.pokerth.net/redirect_user_profile.php?nick=" + encodeURIComponent(nick))
    }
    // gameLobbyDialogImpl::showGameListContextMenu()
    Menu {
        id: gameMenu
        property var game: null
        width: { var w = 200
                 for (var i = 0; i < count; ++i) { var it = itemAt(i); if (it) w = Math.max(w, it.implicitWidth) }
                 return w + leftPadding + rightPadding }
        MenuItem {
            id: reportGameItem
            icon.source: "qrc:/gfx/emblem-important.png"; icon.color: "transparent"
            text: qsTranslate("gameLobbyDialogImpl", "Report inappropriate game name")
            onTriggered: confirmBox.ask(qsTranslate("gameLobbyDialogImpl", "Are you sure you want to report the game name:\n\"%1\" as inappropriate?")
                                            .arg(gameMenu.game.gameName),
                                        function(id) { Lobby.reportGameName(id) }, gameMenu.game.gameId)
        }
        Menu {
            id: gameAdminMenu
            title: qsTranslate("gameLobbyDialogImpl", "Admin action ...")
            MenuItem {
                text: qsTranslate("gameLobbyDialogImpl", "Close game")
                enabled: !!gameMenu.game && gameMenu.game.gameId !== Lobby.currentGameId
                onTriggered: confirmBox.ask(qsTranslate("gameLobbyDialogImpl", "Are you sure you want to close the game:\n\"%1\"?")
                                                .arg(gameMenu.game.gameName),
                                            function(id) { Lobby.adminCloseGame(id) }, gameMenu.game.gameId)
            }
        }
    }
    // MyMessageBox::question(): Yes runs the action
    WMessageBox {
        id: confirmBox
        title: qsTranslate("gameLobbyDialogImpl", "PokerTH - Question")
        iconSource: "image://classicicon/question"
        buttons: ["yes", "no"]
        property var action: null
        property var arg: null
        function ask(t, fn, a) { text = t; action = fn; arg = a; open() }
        onAccepted: if (action) action(arg)
    }
    // the admin sub menus only for server admins (menuAction()->setVisible)
    function showAdminMenu(menu, sub, show) {
        var at = -1
        for (var i = 0; i < menu.count; ++i) if (menu.menuAt(i) === sub) at = i
        if (show && at < 0) menu.addMenu(sub)
        else if (!show && at >= 0) menu.takeMenu(at)
    }
    Connections {
        target: treeView_NickList
        function onContextMenuRequested(row, x, y) {
            nickMenu.player = lobby.players[row] || null
            if (!nickMenu.player) return
            lobby.showAdminMenu(nickMenu, nickAdminMenu, Lobby.isCurrentPlayerAdmin)
            var p = treeView_NickList.mapToItem(lobby.contentItem, x, y)
            nickMenu.popup(p.x, p.y)
        }
    }
    Connections {
        target: treeView_GameList
        function onContextMenuRequested(row, x, y) {
            gameMenu.game = lobby.games[row] || null
            // guests may not report; a guest without admin rights gets no menu
            if (!gameMenu.game || (lobby.guestMode && !Lobby.isCurrentPlayerAdmin)) return
            reportGameItem.enabled = !lobby.guestMode
            reportGameItem.visible = !lobby.guestMode
            reportGameItem.height = lobby.guestMode ? 0 : reportGameItem.implicitHeight
            lobby.showAdminMenu(gameMenu, gameAdminMenu, Lobby.isCurrentPlayerAdmin)
            var p = treeView_GameList.mapToItem(lobby.contentItem, x, y)
            gameMenu.popup(p.x, p.y)
        }
    }

    WMessageBox { id: msg }
    ConnectionStalledBanner { }
}
