import QtQuick
import QtQuick.Window
import QtQuick.Controls.Fusion

import "../components"
import "../widgets"
import "../components/classic.js" as C
import "../components/tablelogic.js" as L
import "qrc:/components" as Shared

// The game table of the widget client (gametable.ui, gameTableImpl) at its
// native geometry (1024x621, positions dumped from the widget client).
// Coordinates are relative to the central widget (window y - 19).
//
// Unlike the widget client the window is always resizable (also for styles
// with IfFixedWindowSize, e.g. danuxi1): the 1024x602 (danuxi1: 1024x581) layout is drawn on a
// canvas that is scaled uniformly to the window, the table picture scales
// with it, anchored bottom centre like in the widget client.
ApplicationWindow {
    id: table
    PaletteSync { window: table }
    objectName: "classicGameTable"
    readonly property bool fixedStyle: (ClassicStyle.table.IfFixedWindowSize || 0) !== 0
    // gameTableImpl::restoreGameTableGeometry(): full screen, or the saved size
    // when it lies within the style's minimum/maximum size, otherwise the
    // style's (fixed or minimum) size. Unlike the widget client the saved size
    // also applies to fixed-size styles, as the classic table always scales.
    // config value for bindings: re-evaluated whenever the config was written
    // (settings dialog saved), so the table follows settings without restart
    function cfg(k) { SettingsManager.configRevision; return SettingsManager.readConfigInt(k) }
    readonly property bool showChance: cfg("ShowCardsChanceMonitor") !== 0
    // shown/hidden by the View actions (null: follow ShowRightToolBox)
    property var rightShown: null
    // gameTableImpl::switchLogWindow/switchAwayWindow/switchChanceWindow
    // gameTableImpl::switchChatWindow() / switchHelpWindow(): show the left
    // tool box on that tab, hide it when that tab is already shown
    function switchLeftTab(i) {
        if (i >= leftTabs.tabs.length)
            return
        if (!leftToolBox.visible) {
            leftTabs.currentIndex = i
            leftToolBox.visible = true
        } else if (leftTabs.currentIndex === i) {
            leftToolBox.visible = false
        } else {
            leftTabs.currentIndex = i
        }
        if (leftToolBox.visible) tabSwitchAction()
    }
    // gameTableImpl::tabSwitchAction(): the chat tab puts the cursor into the
    // chat line. Only when the player switches, not as the table opens: a
    // focused chat line keeps the focus from the bet field (focusBetField).
    function tabSwitchAction() {
        if (netMode && leftTabs.currentIndex === 1) chatInput.forceActiveFocus()
        else if (chatInput.activeFocus) canvas.forceActiveFocus()
    }
    // the focus is in a text control (chat line, bet field, note): Ctrl+A /
    // Ctrl+C / Ctrl+X are select all / copy / cut there, as QLineEdit's
    // standard keys win over the table's menu shortcuts in the widget client
    readonly property bool textFocus: {
        var f = table.activeFocusItem
        return !!f && f.cursorPosition !== undefined && f.selectedText !== undefined
    }
    function switchRightTab(i) {
        if (i >= rightTabs.tabs.length)
            return
        if (!rightToolBox.visible) {
            rightTabs.currentIndex = i
            rightShown = true
        } else if (rightTabs.currentIndex === i) {
            rightShown = false
        } else {
            rightTabs.currentIndex = i
        }
    }
    // gameTableImpl::applySettings(): after the settings dialog, values that
    // can also be toggled at the table (View menu) are set again
    function applySettings() {
        leftToolBox.visible = cfg("ShowLeftToolBox") !== 0
        rightToolBox.visible = cfg("ShowRightToolBox") !== 0
    }
    function styleNum(k, d) { var v = parseInt(ClassicStyle.table[k]); return isNaN(v) ? d : v }
    readonly property size initialSize: {
        var minW = styleNum("MinimumWindowWidth", 1024), minH = styleNum("MinimumWindowHeight", 621)
        var maxW = styleNum("MaximumWindowWidth", 1980), maxH = styleNum("MaximumWindowHeight", 1200)
        var w = SettingsManager.readConfigInt("GameTableWidthSave"), h = SettingsManager.readConfigInt("GameTableHeightSave")
        if (w >= minW && w <= maxW && h >= minH && h <= maxH) {
            // clamped to the available desktop like the widget client (not
            // for the 800x600 virtual screen of the offscreen UI tests)
            if (Qt.platform.pluginName === "offscreen") return Qt.size(w, h)
            return Qt.size(Math.min(w, Screen.desktopAvailableWidth || w), Math.min(h, Screen.desktopAvailableHeight || h))
        }
        if (fixedStyle)
            return Qt.size(styleNum("FixedWindowWidth", 1024), styleNum("FixedWindowHeight", 621))
        return Qt.size(Math.max(1024, minW), Math.max(621, minH))
    }
    width: initialSize.width
    height: initialSize.height
    Component.onCompleted: {
        GameTable.setChatPaletteOverride(chatPalette)
        width = initialSize.width; height = initialSize.height     // fixed from now on
        if (SettingsManager.readConfigInt("GameTableFullScreenSave"))
            table.visibility = Window.FullScreen
        // Taken over from the modern layout while it is my turn: meInAction
        // was already signalled, so offer the buttons from the current state.
        if (GameTable.myTurn || GameTable.awaitingMyAction) {
            table.buttonsCheckable = false
            table.provide(-1)
        }
    }
    // gameTableImpl::saveGameTableGeometry()
    function saveGeometry() {
        var cs = ClassicMode.settings
        if (table.visibility === Window.FullScreen) {
            cs.writeInt("GameTableFullScreenSave", 1)
        } else {
            cs.writeInt("GameTableFullScreenSave", 0)
            cs.writeInt("GameTableHeightSave", table.height)
            cs.writeInt("GameTableWidthSave", table.width)
        }
        SettingsManager.saveConfig()
    }
    minimumWidth: 640
    minimumHeight: 375

    // Height of the central widget the style was made for: 602 (1024x621
    // window), danuxi1 is fixed to 1024x600, i.e. 581. The widget layouts
    // squeeze their spacers then; the offsets below are measured from the
    // widget client at 581 and interpolated in between.
    readonly property int baseHeight: Math.max(581, Math.min(602,
        (fixedStyle ? (ClassicStyle.table.FixedWindowHeight || 621) : 621) - 19))
    // the scaled canvas of the 1024 x baseHeight layout
    readonly property real canvasScale: Math.min(contentItem.width / 1024, contentItem.height / baseHeight)
    // gameTableImpl::initGui(): the game name in network and internet games,
    // then the version (the .ui title "PokerTH 0.6-beta" is only a placeholder)
    title: {
        GameTable.players; table.visible   // re-evaluated when a game starts
        var name = (!GameTable.isLocalGameRunning() && typeof Lobby !== "undefined" && Lobby)
                   ? Lobby.currentGameName() : ""
        return (name ? name + " - " : "")
             + qsTranslate("gameTableImpl", "PokerTH %1 - The Open-Source Texas Holdem Engine")
                   .arg(SettingsManager ? SettingsManager.appVersion() : "")
    }
    font.family: C.fontFamily
    font.pixelSize: C.fontPx

    readonly property var st: ClassicStyle.table
    readonly property var players: GameTable.players
    readonly property int activePlayerCount: {
        var n = 0
        for (var i = 0; i < players.length; ++i) if (players[i] && players[i].active) ++n
        return n
    }

    signal closeRequested()
    signal settingsRequested()
    // this client hosts the network game
    property bool lanHost: false
    // gameTableImpl::closeGameTable() (window, menu) and
    // leaveCurrentNetworkGame() (the "Lobby" button): a network game asks first
    function askClose(lobbyButton) {
        if (netMode === 1 && lanHost) { hostQuestion.open(); return }
        if (netMode !== 0) {
            leaveQuestion.messageId = lobbyButton ? 1 : 13     // MESSAGE_CONTENT
            if (leaveQuestion.wanted()) { leaveQuestion.open(); return }
        }
        closeRequested()
    }
    WMessageBox {
        id: hostQuestion
        title: qsTranslate("gameTableImpl", "Closing PokerTH during network game")
        text: qsTranslate("gameTableImpl", "You are the hosting server. Do you want to close PokerTH anyway?")
        iconSource: "image://classicicon/warning"
        buttons: ["yes", "no"]
        onAccepted: table.closeRequested()
    }
    WMessageBox {
        id: leaveQuestion
        title: messageId === 1 ? qsTranslate("gameTableImpl", "PokerTH - Internet Game Message")
                               : qsTranslate("gameTableImpl", "PokerTH - Leave Game?")
        text: messageId === 1 ? qsTranslate("pokerth", "Attention! Do you really want to leave the current game\nand go back to the lobby?")
                              : qsTranslate("gameTableImpl", "Note: Closing this window will leave the current game and return you to the lobby.\nPokerTH itself will NOT be closed.\n\nDo you really want to leave the game?")
        iconSource: "qrc:/gfx/logoChip3D.png"; iconSize: 50
        buttons: ["yes", "no"]
        onAccepted: table.closeRequested()
    }

    // gameTableImpl::networkGameModification(): 0 local, 1 network (LAN),
    // 2 internet game: the chat tab, the break button (hidden / "Lobby")
    property int netMode: 0
    readonly property bool guest: netMode === 2 && Lobby.isMyPlayerGuest

    // chat and history in the colours of the widget table style
    readonly property var chatPalette: ({
        text: st.ChatLogTextColor || "#F0F0F0", accent: st.ChatTextNickNotifyColor || "#FFFF00",
        winner: st.LogWinnerMainPotColor || "#FFFF00", winnerSide: st.LogWinnerSidePotColor || "#FFFF00",
        board: st.LogPlayerSitsOutColor || "#FFFF00" })
    onChatPaletteChanged: GameTable.setChatPaletteOverride(chatPalette)
    Component.onDestruction: GameTable.setChatPaletteOverride({})

    // poker strings of the style (gameTableImpl::refreshGameTableStyle)
    // the style's action texts (I18NString); re-read when the style changes
    readonly property var str: { ClassicStyle.table; ClassicStyle.dontTranslate; return ({
        raise: ClassicStyle.i18n("ActionRaise", "Raise"), bet: ClassicStyle.i18n("ActionBet", "Bet"),
        call: ClassicStyle.i18n("ActionCall", "Call"), check: ClassicStyle.i18n("ActionCheck", "Check"),
        fold: ClassicStyle.i18n("ActionFold", "Fold"), allIn: ClassicStyle.i18n("ActionAllIn", "All-In"),
        pot: ClassicStyle.i18n("Pot", "Pot"), total: ClassicStyle.i18n("Total", "Total"),
        bets: ClassicStyle.i18n("Bets", "Bets"), game: ClassicStyle.i18n("Game", "Game"),
        hand: ClassicStyle.i18n("Hand", "Hand"), preflop: ClassicStyle.i18n("Preflop", "Preflop"),
        flop: ClassicStyle.i18n("Flop", "Flop"), turn: ClassicStyle.i18n("Turn", "Turn"),
        river: ClassicStyle.i18n("River", "River")
    }) }

    // ---- the action buttons (provideMyActions / myButtonsCheckable) -------
    property var acts: ({ fold: "", betRaise: "", callCheck: "", allIn: "", sliderEnabled: false,
                          sliderMin: 0, sliderMax: 0, isRaise: false, isBet: false, disabled: true })
    property bool buttonsCheckable: false
    property int playingMode: 0      // 0 manual, 1 auto check/call, 2 auto check/fold

    // meInAction: called for the own turn (gameTableImpl::meInAction), else
    // for the pre-actions while others act (provideMyActions)
    // ---- seat context menu (MyAvatarLabel) --------------------------------
    property string tipPlayer: ""
    function openSeatMenu(actions, x, y) {
        seatMenu.act = actions
        seatMenu.popup(x, y)
    }
    // startChangePlayerTip(): the edit tab next to the chat
    function editTip(name) {
        tipPlayer = name
        tipInput.text = SettingsManager.playerNote(name)
        leftTabs.currentIndex = 2
        tipInput.forceActiveFocus()
    }
    // setPlayerTip(): the rating stays, the tab goes
    function saveTip() {
        SettingsManager.setPlayerNote(tipPlayer, tipInput.text, SettingsManager.playerRating(tipPlayer))
        tipPlayer = ""
        leftTabs.currentIndex = 1
    }
    Menu {
        id: seatMenu
        property var act: null
        // as wide as the widest entry (translations), and inside the window
        margins: 0
        // (a MenuItem's implicitWidth already follows the menu width, so
        // measure the texts: + icon, spacing and paddings)
        implicitWidth: {
            var w = 150
            for (var i = 0; i < count; ++i) {
                var it = itemAt(i)
                if (it && it.visible) w = Math.max(w, Math.ceil(seatMenuFm.advanceWidth(it.text)) + 60)
            }
            return w
        }
        FontMetrics { id: seatMenuFm; font: seatMenu.font }
        MenuItem {
            icon.source: "qrc:/gfx/user_properties.png"; icon.color: "transparent"
            text: qsTranslate("GamePlayerBox", "Note about player ...")
            enabled: !!seatMenu.act && seatMenu.act.canEditNote
            onTriggered: table.editTip(seatMenu.act.playerName)
        }
        MenuItem {
            icon.source: "qrc:/gfx/im-ban-user.png"; icon.color: "transparent"
            text: qsTranslate("GamePlayerBox", "Ignore player")
            enabled: !!seatMenu.act && seatMenu.act.canIgnore
            onTriggered: seatQuestion.ask(seatMenu.act, "ignore")
        }
        MenuItem {
            icon.source: "qrc:/gfx/dialog_ok_apply.png"; icon.color: "transparent"
            text: qsTranslate("GamePlayerBox", "Unignore player")
            enabled: !!seatMenu.act && seatMenu.act.canUnignore
            onTriggered: seatQuestion.ask(seatMenu.act, "unignore")
        }
        MenuItem {
            icon.source: "qrc:/gfx/emblem-important.png"; icon.color: "transparent"
            text: qsTranslate("GamePlayerBox", "Report inappropriate avatar")
            visible: !!seatMenu.act && seatMenu.act.canReportAvatar
            height: visible ? implicitHeight : 0
            onTriggered: seatQuestion.ask(seatMenu.act, "report")
        }
    }
    // QML has no clipboard API: an invisible TextEdit copies the link
    TextEdit { id: nickLinkClip; visible: false }
    // the context menu of a QLabel link (the nick at the seat)
    Menu {
        id: nickMenu
        property string link: ""
        margins: 0
        MenuItem {
            objectName: "nickCopyLink"
            text: qsTranslate("ChatBox", "Copy link")
            onTriggered: { nickLinkClip.text = nickMenu.link; nickLinkClip.selectAll(); nickLinkClip.copy(); nickLinkClip.text = "" }
        }
    }
    WMessageBox {
        id: seatQuestion
        property var act: null
        property string kind: ""
        buttons: ["yes", "no"]
        iconSource: "image://classicicon/question"
        function ask(a, k) {
            act = a; kind = k
            var n = a.playerName
            title = kind === "ignore" ? qsTranslate("GamePlayerBox", "Ignore player")
                  : kind === "unignore" ? qsTranslate("GamePlayerBox", "Unignore player")
                  : qsTranslate("GamePlayerBox", "Report inappropriate avatar")
            text = kind === "ignore" ? qsTranslate("GamePlayerBox", "Are you sure you want to ignore \"%1\"?").arg(n)
                 : kind === "unignore" ? qsTranslate("GamePlayerBox", "Are you sure you want to unignore \"%1\"?").arg(n)
                 : qsTranslate("GamePlayerBox", "Are you sure you want to report the avatar of \"%1\" as inappropriate?").arg(n)
            open()
        }
        onAccepted: {
            if (kind === "ignore") act.ignore()
            else if (kind === "unignore") act.unignore()
            else if (kind === "report") act.reportAvatar()
        }
    }

    function provide(mode, meInAction) {
        var s = ClassicTable.handState()
        if (s.round === undefined) return
        var r = L.provideMyActions(s, mode, str, { betRaise: betRaiseBtn.text, foldCheckable: foldBtn.checkable })
        // AccidentallyCallBlocker: block the call button for a second when its text changes
        if (r.callCheck !== callCheckBtn.text && SettingsManager.readConfigInt("AccidentallyCallBlocker")) {
            callCheckBtn.eatEvents = true
            callBlockTimer.restart()
        }
        // the amount prepared so far (GameActionBar.syncRaiseAmount()), and
        // what is being typed at the moment
        var keep = preparedBet
        var field = betSpin.contentItem
        var typed = betSpin.activeFocus && field.text !== betSpin.displayText ? field.text : ""
        acts = r
        // provideMyActions(): really disabled → myButtonsCheckable(false)
        if (r.disabled || !r.checkable)
            buttonsCheckable = false
        if (r.sliderMax > 0) {
            betSlider.from = r.sliderMin
            betSlider.to = r.sliderMax
            betSpin.from = r.sliderMin
            betSpin.to = r.sliderMax
            // as the modern layout: a chosen amount stays, it is only limited
            // to the new range (not taken from the slider and its steps again)
            setBet(Math.max(r.sliderMin, Math.min(keep, r.sliderMax)))
            if (typed !== "") {
                showBetText(typed)
                syncButtonFromText(typed)
            }
        }
        focusBetField(!!meInAction)
    }
    // provideMyActions() / meInAction(): the bet field takes the focus in
    // local games; in network games only with EnableBetInputFocusSwitch and
    // never from someone typing in the chat - otherwise Enter for the chat
    // line would bet ("gl" + Enter raised).
    function focusBetField(meInAction) {
        if (table.netMode) {
            if (!table.cfg("EnableBetInputFocusSwitch"))
                return
            // (meInAction() of the widgets client only checks for an empty
            // chat line: someone who just clicked into it would then type
            // into the bet field, and Enter would bet)
            if (chatInput.activeFocus || (meInAction && !table.guest && chatInput.text !== ""))
                return
        }
        betSpin.forceActiveFocus()
        betSpin.contentItem.selectAll()
    }
    // the amount for bet/raise, 0 = none chosen yet (GameActionBar.raiseAmount)
    property int preparedBet: 0
    function setBet(v) {
        betSlider.value = v
        betSpin.value = v
        showBetText(betSpin.displayText)
        syncButtonFromValue(v)
    }
    // the text of the bet field, also over something typed that the spin box
    // does not know yet. remove()/insert(): an assignment would cut the
    // binding to displayText, the field then keeps showing an old amount.
    function showBetText(t) {
        var field = betSpin.contentItem
        if (field.text === t) return
        field.remove(0, field.length)
        field.insert(0, t)
    }
    function clearButtons() {
        acts = { fold: "", betRaise: "", callCheck: "", allIn: "", sliderEnabled: false,
                 sliderMin: 0, sliderMax: 0, isRaise: false, isBet: false, disabled: true }
        buttonsCheckable = false
        uncheckButtons()
        resetBetControls()
    }
    // gameTableImpl::disableMyButtons() (after my action, next round): slider
    // and spin box back to 0 - otherwise the next turn starts from the last
    // amount (an earlier raise, up to the whole stack) instead of the minimum
    function resetBetControls() {
        betSlider.from = 0
        betSlider.value = 0
        betSpin.from = 0
        betSpin.value = 0
        showBetText(betSpin.displayText)
        preparedBet = 0
    }
    // gameTableImpl::changeSpinBoxBetValue(): slider → spin box in steps
    function syncSpinFromSlider() {
        var v = Math.round(betSlider.value), max = betSlider.to, t
        if (v >= max) { betSpin.value = max; return }
        if (max <= 1000) t = Math.floor(v / 10) * 10
        else if (max <= 10000) t = Math.floor(v / 50) * 50
        else if (max <= 100000) t = Math.floor(v / 500) * 500
        else t = Math.floor(v / 5000) * 5000
        betSpin.value = Math.max(t, betSlider.from)
    }
    // gameTableImpl::spinBoxBetValueChanged(): spin box → button text
    function syncButtonFromSpin() { syncButtonFromValue(betSpin.value) }
    // QSpinBox::keyboardTracking: a typed amount reaches the button with every
    // key, not only when the spin box loses the focus - otherwise a click on
    // Raise right after typing (the field keeps the focus) sends the old value.
    function syncButtonFromText(t) {
        var v = parseInt(String(t).replace(/[^0-9]/g, ""))
        if (!isNaN(v)) syncButtonFromValue(v)
    }
    function syncButtonFromValue(value) {
        if (!acts.sliderEnabled || acts.betRaise === "") return
        var head = acts.betRaise.split("\n")[0]
        var v = Math.max(betSlider.from, Math.min(value, betSlider.to))
        // a NEW object: re-assigning the same one does not notify on newer Qt
        // versions, the button then kept the amount offered with the turn
        var a = Object.assign({}, acts)
        a.betRaise = head + "\n" + L.amount(v)
        acts = a
        preparedBet = v
    }
    function potFraction(f) {
        if (!acts.sliderEnabled || acts.betRaise === "") return
        var t = Math.round(GameTable.totalPot * f)
        wheelBet(Math.max(betSlider.from, Math.min(t, betSlider.to)))
    }
    // the mouse wheel on the bet controls (Shared.BetWheel, as the modern
    // GameActionBar): the amount in big blind steps
    function wheelBet(v) {
        setBet(v)
        if (betSpin.activeFocus) betSpin.contentItem.selectAll()
    }
    readonly property int betValue: parseInt(acts.betRaise.replace(/[^0-9]/g, "")) || 0

    function doFold() {
        if (acts.fold === str.fold) { GameTable.fold(); clearButtons() }
        else if (acts.fold === str.check + " /\n" + str.fold && acts.callCheck === str.check) doCallCheck()
    }
    function doCallCheck() {
        if (acts.callCheck === "") return
        if (GameTable.call(-1)) clearButtons()
    }
    function doBetRaise() {
        if (acts.betRaise === "") return
        GameTable.raise(betValue); clearButtons()
    }
    function doAllIn() {
        if (acts.allIn === str.allIn) { GameTable.allIn(); clearButtons() }
    }

    Timer { id: callBlockTimer; interval: 1000; onTriggered: callCheckBtn.eatEvents = false }

    // ---- pot distribution (gameTableImpl::postRiverRunAnimation3-5) ------
    // After the winner badge (postRiverRunAnimationSpeed/2 + winnerBlinkSpeed)
    // the "Pot" label and the names of the money winners blink: ten steps of
    // winnerBlinkSpeed = gameSpeed*3, hidden on the even ones. The showdown
    // (cards turned over) comes postRiverRunAnimationSpeed (18g) before the
    // winner badge of the widgets client when more than one player is left.
    property bool potBlinkHidden: false
    Timer {
        id: potBlinkTimer
        property int counter: 0
        readonly property int g: (11 - speedSlider.value) * 10     // gameSpeed
        repeat: true
        onTriggered: {
            if (counter >= 10) { stop(); table.potBlinkHidden = false; return }
            table.potBlinkHidden = (counter % 2 === 0)
            counter++
            interval = g * 3
        }
        function begin() {
            stop(); counter = 0; table.potBlinkHidden = false
            // winningHandText is set later in the same GameHandler::onShowdown()
            Qt.callLater(function() {
                if (!GameTable.showdownActive) return
                interval = g * (GameTable.winningHandText !== "" ? 30 : 12); start()
            })
        }
        function end() { stop(); table.potBlinkHidden = false }
    }

    // Native glyphs only at the original size (see ClassicMode.tableTextRender)
    Binding {
        target: ClassicMode; property: "tableTextRender"
        value: Math.abs(table.canvasScale - 1) < 0.001 ? Text.NativeRendering : Text.QtRendering
    }

    // label_WinningCombination shown: the board grid re-lays out (showdown)
    readonly property bool sdLayout: GameTable.winningHandText !== ""

    // ---- Stop / Start (gameTableImpl::breakButtonClicked, local games) -----
    property int breakState: 0          // 0 Stop, 1 stopping (disabled), 2 Start
    property bool breakBlink: false
    property bool currentGameOver: false
    signal newGameRequested()
    function breakButtonClicked() {
        if (netMode === 2) { askClose(true); return }
        if (breakState === 0) {
            breakState = 1
            GameTable.setBreakAfterCurrentHand(true)
        } else if (breakState === 2) {
            breakState = 0
            if (currentGameOver) {
                currentGameOver = false
                newGameRequested()
            } else {
                GameTable.continueToNextHand()
            }
        }
    }
    Timer {
        id: blinkTimer
        interval: 500; repeat: true
        running: table.breakState === 2 && table.netMode === 0
        onRunningChanged: if (!running) table.breakBlink = false
        onTriggered: table.breakBlink = !table.breakBlink
    }

    // F-key / click on an action button: toggles a pre-action while checkable
    function press(btn) {
        if (btn.checkable) { if (btn.text !== "") btn.toggle() }
        else btn.clicked()
    }
    // pushButton*Clicked(true): one pre-action at a time, switches to manual mode
    function preChecked(btn) {
        var all = [foldBtn, callCheckBtn, betRaiseBtn, allInBtn]
        for (var i = 0; i < all.length; ++i)
            if (all[i] !== btn) all[i].checked = false
        playingMode = 0
    }
    // gameTableImpl::updateMyButtonsState(): while an opponent acts the
    // buttons are checkable pre-actions (GameTable.canAct mirrors
    // getPreviousPlayerID() != 0)
    property int lastPreRound: -1
    // The lock of the pre-actions, the same rules as in the modern layout
    // (GameActionBar.preSelectEnabled / roundEnded / boardDealing): closed
    // after the own action and from the end of a betting round until the new
    // board cards are turned over. A click that comes too late must not be
    // remembered for the next round.
    property bool preSelectEnabled: true
    property bool roundEnded: false
    readonly property bool boardDealing: {
        for (var i = 0; i < boardSlots.count; ++i) {
            var slot = boardSlots.itemAt(i)
            if (slot && slot.dealing) return true
        }
        return false
    }
    onBoardDealingChanged: {
        if (!boardDealing) preSelectEnabled = true
        preActionTimer.restart()
    }
    onPreSelectEnabledChanged: preActionTimer.restart()
    onRoundEndedChanged: preActionTimer.restart()
    function uncheckButtons() {
        foldBtn.checked = callCheckBtn.checked = betRaiseBtn.checked = allInBtn.checked = false
    }
    function updatePreActions() {
        if (GameTable.myTurn || GameTable.awaitingMyAction)
            return
        var s = ClassicTable.handState()
        if (s.round === undefined)
            return
        // canAct also drops for a moment right before the own turn (no previous
        // player): the pre-action and the amount must survive that, they only
        // lapse when I cannot act in this hand any more
        // (GameActionBar.onCanActChanged)
        var out = s.myAction === L.ACTION_FOLD || s.myAction === L.ACTION_ALLIN || s.myCash === 0
        if (!preSelectEnabled || roundEnded || boardDealing || GameTable.showdownActive
                || (!GameTable.canAct && out)) {
            if (buttonsCheckable || acts.fold !== "") clearButtons()
            return
        }
        if (!GameTable.canAct)
            return
        if (s.myAction === L.ACTION_ALLIN)
            return
        // mode 0 only from dealFlop/Turn/RiverCards, preflop uses the default
        var mode = (s.round !== lastPreRound && s.round > 0) ? 0 : -1
        lastPreRound = s.round
        var lastCall = callCheckBtn.text, lastBet = parseInt(betRaiseBtn.text.replace(/[^0-9]/g, "")) || 0
        buttonsCheckable = true
        provide(mode)
        if (acts.disabled) uncheckButtons()
        // provideMyActions(): a changed call text or a bet below the new
        // minimum drops the remembered pre-action
        if ((callCheckBtn.checked && callCheckBtn.text !== lastCall)
                || (betRaiseBtn.checked && lastBet < acts.sliderMin))
            uncheckButtons()
    }
    Timer { id: preActionTimer; interval: 0; onTriggered: table.updatePreActions() }

    Connections {
        target: GameTable
        function onMeInActionTriggered() {
            var lastFold = foldBtn.text
            table.buttonsCheckable = false
            table.provide(-1, true)
            // remembered pre-actions (meInAction)
            if (betRaiseBtn.checked) { betRaiseBtn.checked = false; table.doBetRaise() }
            else if (callCheckBtn.checked) { callCheckBtn.checked = false; table.doCallCheck() }
            else if (foldBtn.checked) {
                foldBtn.checked = false
                if (lastFold === table.str.check + " /\n" + table.str.fold && table.acts.callCheck === table.str.check)
                    table.doCallCheck()
                else { GameTable.fold(); table.clearButtons() }
            }
            else if (allInBtn.checked) { allInBtn.checked = false; table.doAllIn() }
            else if (table.playingMode === 1) table.doCallCheck()
            else if (table.playingMode === 2) {
                if (table.acts.callCheck === table.str.check) table.doCallCheck(); else GameTable.fold()
            }
            // no pre-action after the own turn until an opponent raises or the
            // next round starts
            table.roundEnded = false
            table.preSelectEnabled = false
        }
        function onBettingRoundEnded() {
            table.preSelectEnabled = false
            table.roundEnded = true
            table.clearButtons()
        }
        function onRoundValuesReady() {
            table.roundEnded = false
            if (GameTable.phaseText === "Preflop") table.preSelectEnabled = true
        }
        function onPhaseTextChanged() {
            table.uncheckButtons()
            if (!GameTable.myTurn && !GameTable.awaitingMyAction) table.resetBetControls()
            // flop/turn/river: free when the new cards are turned over
            // (onBoardDealingChanged), at once if they already are
            var cards = ({ "Flop": 3, "Turn": 4, "River": 5 })[GameTable.phaseText] || 0
            table.preSelectEnabled = !table.boardDealing
                && GameTable.boardCards.filter(function(c) { return c >= 0 }).length >= cards
            preActionTimer.restart()
        }
        function onRefreshActionTriggered() {
            // an opponent has bet or raised: I have to decide again
            if (GameTable.callAmount > 0 && !GameTable.myTurn && GameTable.canAct) {
                table.preSelectEnabled = true
                table.roundEnded = false
            }
        }
        function onMyTurnChanged() { if (!GameTable.myTurn && !GameTable.awaitingMyAction) table.clearButtons(); preActionTimer.restart() }
        function onCanActChanged() { preActionTimer.restart() }
        function onShowdownActiveChanged() { if (GameTable.showdownActive) potBlinkTimer.begin(); else potBlinkTimer.end() }
        function onHandNumberChanged() {
            potBlinkTimer.end()
            table.uncheckButtons()
            table.resetBetControls()
            table.roundEnded = false
            table.preSelectEnabled = true
        }
        function onHoleCardsRevealed(seatId) { var s = seatBoxes.itemAt(seatId); if (s) s.reveal() }
        // the hand ended with Stop pressed (or PauseBetweenHands): Start blinks
        function onWaitingForNextHandChanged() {
            if (GameTable.waitingForNextHand) table.breakState = 2
            else if (table.breakState === 2 && !table.currentGameOver) table.breakState = 0
        }
        // postRiverRunAnimation6(): the game is over, Start opens a new game
        function onLocalGameFinished(winnerName, winnerSeatId) {
            if (table.netMode !== 0) return
            table.currentGameOver = true
            table.breakState = 2
        }
        function onPlayersChanged() { preActionTimer.restart() }
        function onBoardCardsChanged() { preActionTimer.restart() }
        function onTotalPotChanged() { preActionTimer.restart() }
        function onCallAmountChanged() { preActionTimer.restart() }
    }


    // ---- window background: table.png bottom centre, not scaled ----------
    background: Rectangle {
        // beyond the table picture: its border colour (letterbox of fixed
        // styles, windows larger than the picture)
        color: ClassicStyle.edgeColor(table.st.Table || "")
        clip: true
        // fixed styles (letterbox): continue the picture's surface with tiles
        // of its top left corner, aligned to the picture
        Item {
            visible: table.fixedStyle && tableImage.status === Image.Ready
            readonly property real s: table.canvasScale
            readonly property int tile: 48
            x: tableImage.x - Math.ceil(tableImage.x / (tile * s)) * tile * s
            y: tableImage.y - Math.ceil(tableImage.y / (tile * s)) * tile * s
            width: (parent.width - x) / s + tile; height: (parent.height - y) / s + tile
            scale: s
            transformOrigin: Item.TopLeft
            Image {
                anchors.fill: parent
                source: table.st.Table || ""
                sourceClipRect: Qt.rect(0, 0, parent.tile, parent.tile)
                fillMode: Image.Tile
                smooth: true
            }
        }
        Image {
            id: tableImage
            // bottom centre of the canvas, scaled like the canvas
            width: sourceSize.width * table.canvasScale
            height: sourceSize.height * table.canvasScale
            x: (parent.width - width) / 2
            y: table.menuBar.height + canvas.y + canvas.height * table.canvasScale - height
            smooth: true
            mipmap: table.canvasScale < 1
            source: table.st.Table || ""
        }
    }

    // gameTableImpl::refreshSpectatorsDisplay(): internet games only, top
    // right of the main window (over the menu bar), the count below the icon
    Item {
        objectName: "spectatorIcon"
        parent: Overlay.overlay
        visible: table.netMode === 2 && GameTable.spectatorCount > 0
        x: parent ? parent.width - 33 : 0; y: 2; width: 32; height: 46; z: 1
        Image { source: "qrc:/gfx/spectator.png"; width: 32; height: 32 }
        Text {
            y: 32; width: 32; height: 14
            horizontalAlignment: Text.AlignHCenter
            font.family: C.tf.font2; font.pixelSize: 12; font.bold: true
            color: table.st.MenuTextColor || "#99D500"
            text: GameTable.spectatorCount
        }
        HoverHandler { id: spectatorHover }
        ToolTip.visible: spectatorHover.hovered
        ToolTip.text: "<b>" + qsTranslate("gameTableImpl", "Spectators") + ":</b><br>"
                      + GameTable.spectatorNames.map(function(n) { return n.replace(/&/g, "&amp;").replace(/</g, "&lt;") }).join("<br>")
    }

    menuBar: MenuBar {
        id: menu
        implicitHeight: 19
        font.pixelSize: 12
        leftPadding: 3
        // transparent like the widget client (WA_TranslucentBackground in
        // GameTableStyleReader::setMenuBarStyle): the table picture shows through
        background: Item {}
        delegate: MenuBarItem {
            id: mi
            implicitHeight: 19
            leftPadding: 7; rightPadding: 7; topPadding: 0; bottomPadding: 0
            contentItem: Text {
                textFormat: Text.StyledText
                text: C.mnemonic(mi.text)
                font: mi.font
                color: mi.highlighted || mi.down ? (table.st.MenuBgColor || "#145300") : (table.st.MenuTextColor || "#99D500")
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                color: mi.highlighted || mi.down ? (table.st.MenuTextColor || "#99D500") : "transparent"
            }
        }
        Menu {
            title: qsTranslate("gameTable", "&View")
            Action { text: qsTranslate("gameTable", "Fullscreen"); icon.source: "qrc:/gfx/view-fullscreen.png"; shortcut: "Ctrl+F"
                     onTriggered: table.visibility === Window.FullScreen ? table.showNormal() : table.showFullScreen() }
            Action { text: qsTranslate("gameTable", "Show/Hide Chat Window"); shortcut: "Ctrl+T"
                     onTriggered: table.switchLeftTab(1) }
            Action { text: qsTranslate("gameTable", "Show/Hide Hands Window"); shortcut: "Ctrl+H"
                     onTriggered: table.switchLeftTab(0) }
            Action { text: qsTranslate("gameTable", "Show/Hide Log Window"); shortcut: "Ctrl+L"
                     onTriggered: table.switchRightTab(0) }
            Action { text: qsTranslate("gameTable", "Show/Hide Away Window"); shortcut: table.textFocus ? "" : "Ctrl+A"
                     onTriggered: table.switchRightTab(1) }
            Action { text: qsTranslate("gameTable", "Show/Hide Chance Window"); shortcut: table.textFocus ? "" : "Ctrl+C"
                     onTriggered: table.switchRightTab(2) }
            Action { text: qsTranslate("gameTable", "Close"); icon.source: "qrc:/gfx/application_exit.png"; shortcut: table.textFocus ? "" : "Ctrl+X"
                     onTriggered: table.askClose(false) }
        }
        Menu {
            title: qsTranslate("gameTable", "&Settings")
            Action { text: qsTranslate("gameTable", "Configure PokerTH ..."); icon.source: "qrc:/gfx/systemsettings.png"
                     onTriggered: table.settingsRequested() }
        }
    }

    onClosing: function(close) { close.accepted = false; table.askClose(false) }
    ConnectionStalledBanner { }

    // F-keys (keyPressEvent, AlternateFKeysUserActionMode 0)
    Shortcut { sequence: "F1"; onActivated: table.cfg("AlternateFKeysUserActionMode") ? table.press(allInBtn) : table.press(foldBtn) }
    Shortcut { sequence: "F2"; onActivated: table.cfg("AlternateFKeysUserActionMode") ? table.press(betRaiseBtn) : table.press(callCheckBtn) }
    Shortcut { sequence: "F3"; onActivated: table.cfg("AlternateFKeysUserActionMode") ? table.press(callCheckBtn) : table.press(betRaiseBtn) }
    Shortcut { sequence: "F4"; onActivated: table.cfg("AlternateFKeysUserActionMode") ? table.press(foldBtn) : table.press(allInBtn) }
    // gameTableImpl::keyPressEvent(): F5 show my cards, F6-F8 playing mode
    // (radioButton_manualAction / autoCheckFold / autoCheckCallAny)
    Shortcut { sequence: "F5"; onActivated: if (GameTable.canShowCards) GameTable.showMyCards() }
    // ---- emoji reactions (GamePage of the modern client; gameTableImpl::
    // sendEmojiReaction / showEmojiReaction / playReactionAnimation): sent as
    // "/emoji 🎉" through the game chat, received ones come as
    // GameTable.reactionReceived; the own one plays at once, its server echo
    // is dropped. Only in network games, unless DisableEmojiReactions.
    property string lastOwnReactionEmoji: ""
    property double lastOwnReactionTime: 0
    readonly property bool reactionsEnabled: cfg("DisableEmojiReactions") === 0 && netMode !== 0
    function sendReaction(emoji) {
        lastOwnReactionEmoji = emoji
        lastOwnReactionTime = Date.now()
        playReactionAtSeat(0, emoji)
        GameTable.sendChat("/emoji " + emoji)
    }
    // the anchor: the top centre of the seat box, 6 px above; at least 200 px
    // down, the animation rises ~200 px
    function playReactionAtSeat(seatIdx, emoji) {
        var s = seatBoxes.itemAt(seatIdx)
        if (!s) return
        reactionFx.play(emoji, s.x + s.width / 2, Math.max(s.y - 6, 200))
    }
    Connections {
        target: GameTable
        function onReactionReceived(playerName, emoji) {
            if (!table.reactionsEnabled) return
            var idx = -1
            for (var i = 0; i < table.players.length; i++)
                if (table.players[i] && table.players[i].name !== "" && table.players[i].name === playerName) { idx = i; break }
            if (idx <= 0 && emoji === table.lastOwnReactionEmoji && Date.now() - table.lastOwnReactionTime < 3000)
                return
            if (idx < 0) {
                // the sender is not seated (a spectator): above the board
                reactionFx.play(emoji, canvas.width / 2, 154 + canvas.dBoard + canvas.oy(0.5) - 40)
                return
            }
            table.playReactionAtSeat(idx, emoji)
        }
    }

    Shortcut { sequence: "F6"; onActivated: table.playingMode = 0 }
    Shortcut { sequence: "F7"; onActivated: table.playingMode = 2 }
    Shortcut { sequence: "F8"; onActivated: table.playingMode = 1 }

    Item {
        id: canvas
        // the window's key handling (gameTableImpl::keyPressEvent()): Shift
        // pauses / resumes a local game (pushButton_break); keys the focused
        // control does not take (bet field, chat line) arrive here as well
        focus: true
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Shift && table.netMode === 0 && breakBtn.enabled)
                table.breakButtonClicked()
        }
        // Responsive (resizable styles): the canvas is scaled uniformly and
        // the remaining space (ex/ey, in canvas pixels) is spread like the
        // spacers of the widget layout do it: seats to the edges, board and
        // controls centred, the tool boxes in the bottom corners. Fixed styles
        // (danuxi1: the chairs are painted on the picture) only scale.
        readonly property bool responsive: !table.fixedStyle
        readonly property int ex: responsive ? Math.max(0, Math.floor(table.contentItem.width / table.canvasScale - 1024)) : 0
        readonly property int ey: responsive ? Math.max(0, Math.floor(table.contentItem.height / table.canvasScale - table.baseHeight)) : 0
        function ox(f) { return Math.round(ex * f) }
        function oy(f) { return Math.round(ey * f) }
        // share of the extra space per seat (measured on the widget table for
        // the height: top row 0, seats 3/7 1/3, 2/8 2/3, bottom row 1)
        readonly property var seatFx: [0.5, 0.25, 0, 0, 0.25, 0.5, 0.75, 1, 1, 0.75]
        readonly property var seatFy: [1, 1, 2 / 3, 1 / 3, 0, 0, 0, 1 / 3, 2 / 3, 1]
        width: 1024 + ex; height: table.baseHeight + ey
        readonly property real squeeze: (602 - table.baseHeight) / 21
        readonly property int dBoard: Math.round(-5 * squeeze)
        readonly property int dControls: Math.round(-11 * squeeze)
        readonly property int dToolBox: Math.round(-21 * squeeze)
        readonly property var dSeat: [-11, -11, -7, -4, 0, 0, 0, -4, -7, -11].map(function(d) { return Math.round(d * squeeze) })
        x: (parent.width - width * scale) / 2
        y: (parent.height - height * scale) / 2
        scale: table.canvasScale
        transformOrigin: Item.TopLeft

        // ---- the seats -------------------------------------------------------
        readonly property var seatPos: [[416, 249], [209, 249], [2, 213], [2, 36], [209, 0],
                                        [416, 0], [623, 0], [832, 36], [832, 213], [623, 249]]
        Repeater {
            id: seatBoxes
            model: 10
            SeatBox {
                x: canvas.seatPos[index][0] + canvas.ox(canvas.seatFx[index]); y: canvas.seatPos[index][1] + canvas.dSeat[index] + canvas.oy(canvas.seatFy[index])
                seatId: index
                player: table.players[index] || ({})
                winner: GameTable.winnerSeatIds.indexOf(index) >= 0
                nameHidden: table.potBlinkHidden && GameTable.potWinnerSeatIds.indexOf(index) >= 0
                // network games: refreshGroupbox(id, 2) comes with the PlayersTurn
                // message, together with the timeout animation
                activeSeat: !!(table.players[index] && table.players[index].myTurn) || GameTable.timeoutSeatId === index
                activePlayerCount: table.activePlayerCount
                showBlindButtons: table.cfg("ShowBlindButtons") !== 0
                flipside: ClassicStyle.flipside
                gameSpeed: speedSlider.value
                flipAnimation: table.cfg("ShowFlipCardsAnimation") !== 0
                fadeAnimation: table.cfg("ShowFadeOutCardsAnimation") !== 0
                antiPeek: table.cfg("AntiPeekMode") !== 0
                netMode: table.netMode !== 0
                onAvatarMenuRequested: (actions, mx, my) => {
                    var p = mapToItem(table.contentItem, mx, my)
                    table.openSeatMenu(actions, p.x, p.y)
                }
                onNoteEditRequested: (playerName) => table.editTip(playerName)
                onNickMenuRequested: (link, mx, my) => {
                    var p = mapToItem(table.contentItem, mx, my)
                    nickMenu.link = link
                    nickMenu.popup(table.contentItem, p.x, p.y)
                }
            }
        }

        // the reaction animations (ReactionFxOverlay) above everything on the table
        Shared.GameReactionFx {
            id: reactionFx
            anchors.fill: parent
            z: 100
        }

        // ---- board (groupBox_Board) -----------------------------------------
        component BoardText: Text {
            renderType: ClassicMode.tableTextRender
            font.family: C.tf.font2; font.bold: true; font.pixelSize: C.tf.smallBoard
            color: table.st.BoardSmallTextColor || "#669900"
            verticalAlignment: Text.AlignVCenter
        }
        // label_WinningCombination: the board grid row 1 (colspan 5) holds the
        // renderActionStyleText() pixmap; while it is shown the grid gives it
        // 37 px and the text rows above shrink (gameTableImpl::postRiverRunAnimation2)
        // The pixmap is rendered at the scale of the table (and shown 1/scale), so
        // it stays sharp in a maximised window; at scale 1 it is the widget pixmap.
        Item {
            x: 212 + canvas.ox(0.5); y: (table.sdLayout ? 206 : 229) + canvas.dBoard + canvas.oy(0.5)
            width: 600; height: table.sdLayout ? 37 : 14
            visible: table.sdLayout
            z: 1    // the label is created after the board card labels (above them)
            Image {
                readonly property real s: Math.max(0.25, Math.round(table.canvasScale * 100) / 100)
                x: Math.round((parent.width - implicitWidth / s) / 2)
                y: Math.round((parent.height - implicitHeight / s) / 2)
                width: implicitWidth / s; height: implicitHeight / s
                cache: false; smooth: s !== 1
                source: table.sdLayout ? "image://classicicon/actiontext/" + (Qt.platform.os === "windows" ? 18 : 17)
                                         + "/" + s + "/" + encodeURIComponent(GameTable.winningHandText) : ""
            }
        }
        BoardText { x: 212 + canvas.ox(0.5); y: 155 + canvas.dBoard + canvas.oy(0.5); width: 144; height: table.sdLayout ? 20 : 32; font.pixelSize: C.tf.bigBoard; color: table.st.BoardBigTextColor || "#669900"
                    horizontalAlignment: Text.AlignHCenter; text: table.potBlinkHidden ? "" : table.str.pot }
        BoardText { x: 212 + canvas.ox(0.5); y: (table.sdLayout ? 175 : 187) + canvas.dBoard + canvas.oy(0.5); width: 74; height: table.sdLayout ? 11 : 16; horizontalAlignment: Text.AlignRight; text: table.str.total + ":" }
        BoardText { x: 289 + canvas.ox(0.5); y: (table.sdLayout ? 175 : 187) + canvas.dBoard + canvas.oy(0.5); width: 90; height: table.sdLayout ? 11 : 16; text: L.amount(GameTable.pot) }
        BoardText { x: 212 + canvas.ox(0.5); y: (table.sdLayout ? 188 : 205) + canvas.dBoard + canvas.oy(0.5); width: 74; height: table.sdLayout ? 10 : 16; horizontalAlignment: Text.AlignRight; text: table.str.bets + ":" }
        BoardText { x: 289 + canvas.ox(0.5); y: (table.sdLayout ? 188 : 205) + canvas.dBoard + canvas.oy(0.5); width: 90; height: table.sdLayout ? 10 : 16; text: L.amount(GameTable.totalPot - GameTable.pot) }

        BoardText { x: 670 + canvas.ox(0.5); y: 155 + canvas.dBoard + canvas.oy(0.5); width: 142; height: table.sdLayout ? 20 : 32; font.pixelSize: C.tf.bigBoard; color: table.st.BoardBigTextColor || "#669900"
                    horizontalAlignment: Text.AlignHCenter
                    text: ({ "Preflop": table.str.preflop, "Flop": table.str.flop, "Turn": table.str.turn, "River": table.str.river })[GameTable.phaseText] || "" }
        BoardText { x: 670 + canvas.ox(0.5); y: (table.sdLayout ? 175 : 187) + canvas.dBoard + canvas.oy(0.5); width: 70; height: table.sdLayout ? 11 : 16; horizontalAlignment: Text.AlignRight; text: table.str.game + ":" }
        BoardText { x: 743 + canvas.ox(0.5); y: (table.sdLayout ? 175 : 187) + canvas.dBoard + canvas.oy(0.5); width: 69; height: table.sdLayout ? 11 : 16; text: GameTable.gameId }
        BoardText { x: 670 + canvas.ox(0.5); y: (table.sdLayout ? 188 : 205) + canvas.dBoard + canvas.oy(0.5); width: 70; height: table.sdLayout ? 10 : 16; horizontalAlignment: Text.AlignRight; text: table.str.hand + ":" }
        BoardText { x: 743 + canvas.ox(0.5); y: (table.sdLayout ? 188 : 205) + canvas.dBoard + canvas.oy(0.5); width: 69; height: table.sdLayout ? 10 : 16; text: GameTable.handNumber }

        Repeater {
            id: boardSlots
            model: 5
            Item {
                readonly property bool dealing: boardCard.dealing
                x: 389 + index * 55 + canvas.ox(0.5); y: 154 + canvas.dBoard + canvas.oy(0.5); width: 54; height: 82
                Image {
                    source: index < 3 ? (table.st.CardHolderFlop || "") : index === 3 ? (table.st.CardHolderTurn || "") : (table.st.CardHolderRiver || "")
                }
                // boardCardsArray: turned over when dealt, faded in the showdown
                ClassicCard {
                    id: boardCard
                    x: 3; y: 3
                    card: GameTable.boardCards[index] !== undefined ? GameTable.boardCards[index] : -1
                    visible: card >= 0
                    flipside: ClassicStyle.flipside
                    speed: speedSlider.value
                    faded: table.cfg("ShowFadeOutCardsAnimation") !== 0 && !!GameTable.boardCardFade[index]
                    // dealFlopCards1..6 / dealTurnCards1..2 / dealRiverCards1..2: the
                    // flop cards are laid face down one by one, then turned over one by
                    // one (dealCardsSpeed apart); turn and river likewise on their own
                    property int lastCard: -1
                    onCardChanged: {
                        if (lastCard < 0 && card >= 0) {
                            var d = (11 - speedSlider.value) * 50
                            var k = index < 3 ? index : 0
                            deal(k * d, (index < 3 ? 3 + k : 1) * d, table.cfg("ShowFlipCardsAnimation") !== 0)
                        }
                        lastCard = card
                    }
                }
            }
        }

        // ---- left tool box (Hands) -------------------------------------------
        Item {
            id: leftToolBox
            x: 2; y: 414 + canvas.dToolBox + canvas.ey; width: 260; height: 188
            visible: SettingsManager.readConfigInt("ShowLeftToolBox") !== 0
            Image { source: table.st.ToolBoxBackground || ""; fillMode: Image.Tile; anchors.fill: parent }
            GreenTabWidget {
                id: leftTabs
                x: 4; y: 4; width: 252; height: 180
                // + tab_editTip while a player note is edited, titled with the nick
                tabs: table.netMode ? [qsTranslate("gameTable", "Hands"), qsTranslate("gameTable", "Chat")]
                                      .concat(table.tipPlayer !== "" ? [table.tipPlayer] : [])
                                    : [qsTranslate("gameTable", "Hands")]
                currentIndex: table.netMode ? 1 : 0
                onTabClicked: table.tabSwitchAction()
                Item {
                    // QLabel centring rounds up (measured)
                    Image { id: handRank; source: table.st.HandRanking || ""
                            x: Math.ceil((parent.width - implicitWidth) / 2); y: Math.ceil((parent.height - implicitHeight) / 2) }
                }
                // tab_Chat: textBrowser_Chat, lineEdit_ChatInput (setChatInputStyle)
                Item {
                    ChatLog {
                        id: tableChatLog
                        width: parent.width; height: parent.height - 25
                        chatTranslator: table.netMode ? GameTable.chatTranslator : null
                        renderScale: table.canvasScale
                        readonly property string nickColor: C.nickColor(table.st.ChatLogBgColor || "#1D3B00")
                        chatSource: table.netMode ? GameTable : null
                        lineFilter: function(html) { return C.colorNicks([html], nickColor)[0] }
                        reloadKey: nickColor
                    }
                    TextField {
                        renderType: ClassicMode.tableTextRender
                        id: chatInput
                        // laid out at the table's scale and shown at 1/k (as
                        // ChatLog): typed colour emojis stay sharp when maximised
                        readonly property real k: table.canvasScale > 0 ? table.canvasScale : 1
                        scale: 1 / k
                        transformOrigin: Item.TopLeft
                        y: parent.height - 25; width: parent.width * k; height: 25 * k
                        enabled: !table.guest
                        text: table.guest ? qsTranslate("gameTableImpl", "Chat is only available to registered players.") : ""
                        maximumLength: 120
                        font.family: C.tf.font1; font.pixelSize: (table.st.ChatLogTextSize || 11) * k
                        color: table.st.ChatLogTextColor || "#F0F0F0"
                        leftPadding: 2 * k; rightPadding: tableChatTools.actionsWidth; topPadding: 2 * k; bottomPadding: 0
                        background: Rectangle {
                            color: table.st.ChatLogBgColor || "#1D3B00"
                            Rectangle { width: parent.width; height: 2 * chatInput.k; color: table.st.TabWidgetBorderColor || "#286400" }
                        }
                        onAccepted: { if (text.trim() !== "") { GameTable.sendChat(text); tableChatTools.sent(text) } text = "" }
                        WTextMenuArea { target: chatInput }
                        Keys.onPressed: (event) => tableChatTools.handleKey(event)
                        // ChatTools' emoji action and the table's reaction action
                        ChatEmojiTools {
                            id: tableChatTools
                            historyEdit: tableChatLog.textEdit
                            reactions: table.reactionsEnabled
                            onReactionPicked: (emoji) => table.sendReaction(emoji)
                            input: chatInput
                            renderScale: chatInput.k
                            nickList: table.players.filter(function(p) { return p && p.name !== "" })
                                                   .map(function(p) { return p.name })
                            enabled: chatInput.enabled
                        }
                    }
                }
                // tab_editTip (MyAvatarLabel::startChangePlayerTip): the note
                // about a player, saved by pushButton_tipSave
                Item {
                    TextArea {
                        id: tipInput
                        x: 2; y: 2; width: parent.width - 4; height: parent.height - 33
                        wrapMode: TextEdit.Wrap
                        font.family: C.tf.font1; font.pixelSize: table.st.ChatLogTextSize || 11
                        color: table.st.ChatLogTextColor || "#F0F0F0"
                        background: Rectangle { color: table.st.ChatLogBgColor || "#1D3B00" }
                        WTextMenuArea { target: tipInput }
                    }
                    Button {
                        x: parent.width - width - 2; y: parent.height - height - 2
                        height: 26
                        text: qsTranslate("gameTable", "Save")
                        onClicked: table.saveTip()
                    }
                }
            }
        }

        // ---- controls (groupBoxControls) -------------------------------------
        SpinBox {
            id: betSpin
            objectName: "spinBox_betValue"
            x: 428 + canvas.ox(0.5); y: 399 + canvas.dControls + canvas.ey; width: 73; height: 25
            enabled: table.acts.sliderEnabled
            editable: true
            from: 0; to: 1000000
            font.family: C.tf.font2; font.pixelSize: C.tf.betValue; font.bold: true
            up.indicator: Item {}
            down.indicator: Item {}
            leftPadding: 3; rightPadding: 3
            background: Rectangle {
                color: betSpin.enabled ? (table.st.BetInputBgColor || "#1D3B00") : (table.st.BetInputDisabledBgColor || "#316300")
                border.color: betSpin.activeFocus ? palette.highlight : "#00000000"
            }
            contentItem: TextInput {
                renderType: ClassicMode.tableTextRender
                text: betSpin.displayText
                font: betSpin.font
                color: betSpin.enabled ? (table.st.BetInputTextColor || "#F0F0F0") : (table.st.BetInputDisabledTextColor || "#6d7b5f")
                selectionColor: palette.highlight
                selectedTextColor: palette.highlightedText
                verticalAlignment: Qt.AlignVCenter
                readOnly: !betSpin.editable
                validator: betSpin.validator
                onTextEdited: table.syncButtonFromText(text)
                inputMethodHints: Qt.ImhDigitsOnly
                selectByMouse: true
                // on the input itself: it would otherwise take Return as its
                // own "accepted" and the spin box would never see it.
                // pushButton_BetRaise->click(): before my turn the button is a
                // checkable pre-action, which Enter then ticks
                Keys.onReturnPressed: table.press(betRaiseBtn)
                Keys.onEnterPressed: table.press(betRaiseBtn)
            }
            onValueModified: { betSlider.value = value; table.syncButtonFromSpin() }
            onValueChanged: table.syncButtonFromSpin()
            Shared.BetWheel {
                amount: betSpin.value
                minimum: betSlider.from
                maximum: table.acts.sliderEnabled ? betSlider.to : 0
                bigBlind: GameTable ? GameTable.bigBlind : 0
                onStepped: (v) => table.wheelBet(v)
            }
        }
        ActionButton {
            id: allInBtn
            objectName: "pushButton_AllIn"
            x: 501 + canvas.ox(0.5); y: 399 + canvas.dControls + canvas.ey; width: 95; height: 25
            kind: "AllIn"
            text: table.acts.allIn
            fKeyText: text !== "" ? (table.cfg("AlternateFKeysUserActionMode") ? "F1" : "F4") : ""
            checkable: table.buttonsCheckable
            styleMode: table.buttonsCheckable ? 2 : (text === table.str.allIn ? 0 : 1)
            onClicked: if (!checkable) table.doAllIn()
            onCheckedChanged: if (checked) table.preChecked(this)
        }
        GreenSlider {
            id: betSlider
            objectName: "horizontalSlider_bet"
            x: 428 + canvas.ox(0.5); y: 425 + canvas.dControls + canvas.ey; width: 168; height: 15
            enabled: table.acts.sliderEnabled
            stepSize: 10
            onMoved: table.syncSpinFromSlider()
            Shared.BetWheel {
                amount: betSpin.value
                minimum: betSlider.from
                maximum: table.acts.sliderEnabled ? betSlider.to : 0
                bigBlind: GameTable ? GameTable.bigBlind : 0
                onStepped: (v) => table.wheelBet(v)
            }
        }
        Row {
            x: 430 + canvas.ox(0.5); y: 441 + canvas.dControls + canvas.ey
            spacing: 4
            visible: table.cfg("ShowPotPercentButtons") !== 0
            Repeater {
                model: [[qsTranslate("gameTable", "33%"), 1 / 3], [qsTranslate("gameTable", "50%"), 0.5], [qsTranslate("gameTable", "100%"), 1.0]]
                AbstractButton {
                    id: potBtn
                    width: 52; height: 22
                    enabled: table.acts.sliderEnabled
                    hoverEnabled: true
                    focusPolicy: Qt.NoFocus
                    text: modelData[0]
                    background: Rectangle {
                        radius: 6
                        color: !potBtn.enabled ? "#5a8f5a" : potBtn.down ? "#3d8b40" : potBtn.hovered ? "#45a049" : "#4CAF50"
                    }
                    contentItem: Text {
                        renderType: ClassicMode.tableTextRender
                        text: potBtn.text
                        font.pixelSize: 11; font.bold: true; font.family: C.fontFamily
                        color: potBtn.enabled ? "white" : "#b0d0b0"
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: table.potFraction(modelData[1])
                }
            }
        }
        ActionButton {
            id: betRaiseBtn
            objectName: "pushButton_BetRaise"
            x: 428 + canvas.ox(0.5); y: 464 + canvas.dControls + canvas.ey; width: 168; height: 43
            kind: "BetRaise"
            text: table.acts.betRaise
            fKeyText: text !== "" ? (table.cfg("AlternateFKeysUserActionMode") ? "F2" : "F3") : ""
            checkable: table.buttonsCheckable && !(ClassicTable.handState().fullBetRule)
            styleMode: table.buttonsCheckable ? 2 : (allInBtn.text === table.str.allIn ? 0 : 1)
            onClicked: if (!checkable) table.doBetRaise()
            onCheckedChanged: if (checked) table.preChecked(this)
        }
        ActionButton {
            id: callCheckBtn
            objectName: "pushButton_CallCheck"
            x: 428 + canvas.ox(0.5); y: 508 + canvas.dControls + canvas.ey; width: 168; height: 43
            kind: "CheckCall"
            text: table.acts.callCheck
            fKeyText: text !== "" ? (table.cfg("AlternateFKeysUserActionMode") ? "F3" : "F2") : ""
            checkable: table.buttonsCheckable
            styleMode: table.buttonsCheckable ? 2 : (allInBtn.text === table.str.allIn ? 0 : 1)
            onClicked: if (!checkable) table.doCallCheck()
            onCheckedChanged: if (checked) table.preChecked(this)
        }
        ActionButton {
            id: foldBtn
            objectName: "pushButton_Fold"
            x: 428 + canvas.ox(0.5); y: 552 + canvas.dControls + canvas.ey; width: 168; height: 43
            kind: "Fold"
            text: table.acts.fold
            fKeyText: text !== "" ? (table.cfg("AlternateFKeysUserActionMode") ? "F4" : "F1") : ""
            checkable: table.buttonsCheckable
            styleMode: table.buttonsCheckable ? 2 : (allInBtn.text === table.str.allIn ? 0 : 1)
            onClicked: if (!checkable) table.doFold()
            onCheckedChanged: if (checked) table.preChecked(this)
        }

        // ---- right tool box (Log / Away / Chance, speed, break) --------------
        Item {
            id: rightToolBox
            x: 762 + canvas.ex; y: 414 + canvas.dToolBox + canvas.ey; width: 260; height: 188
            visible: table.rightShown !== null ? table.rightShown : table.cfg("ShowRightToolBox") !== 0
            Image { source: table.st.ToolBoxBackground || ""; fillMode: Image.Tile; anchors.fill: parent }
            GreenTabWidget {
                id: rightTabs
                x: 4; y: 4; width: 252; height: 158
                // the Chance tab only with ShowCardsChanceMonitor (widget: removeTab/insertTab)
                tabs: table.showChance
                      ? [qsTranslate("gameTable", "Log"), qsTranslate("gameTable", "Away"), qsTranslate("gameTable", "Chance")]
                      : [qsTranslate("gameTable", "Log"), qsTranslate("gameTable", "Away")]
                onTabsChanged: if (currentIndex >= tabs.length) currentIndex = 0
                ChatLog { logModel: GameTable.gameLog; renderScale: table.canvasScale }
                Column {
                    topPadding: 9; leftPadding: 9; spacing: 6
                    Repeater {
                        model: [qsTranslate("gameTable", "Manual Action (default)"),
                                qsTranslate("gameTable", "Auto-Check / Auto-Fold"),
                                qsTranslate("gameTable", "Auto-Check / Auto-Call-Any")]
                        RadioButton {
                            id: rb
                            text: modelData
                            checked: index === [0, 2, 1][table.playingMode]
                            onClicked: table.playingMode = [0, 2, 1][index]
                            padding: 0
                            spacing: 4
                            indicator: Image {
                                y: (rb.height - 13) / 2; width: 13; height: 13
                                source: rb.down ? (table.st.RadioButtonPressed || "")
                                      : rb.checked ? (rb.hovered ? table.st.RadioButtonCheckedHover : table.st.RadioButtonChecked) || ""
                                      : (rb.hovered ? table.st.RadioButtonUncheckedHover : table.st.RadioButtonUnchecked) || ""
                            }
                            contentItem: Text {
                                renderType: ClassicMode.tableTextRender
                                leftPadding: 17
                                text: rb.text
                                font.family: C.fontFamily; font.pixelSize: C.fontPx
                                color: table.st.TabWidgetTextColor || "#99D500"
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
                Item {   // tab_Chance: grid margins 1/0/1/1
                    ChanceLabel {
                        x: 1; y: 0; width: parent.width - 2; height: parent.height - 1
                        chance: GameTable.cardsChance
                        folded: GameTable.cardsChanceFolded
                        possibleColor: table.st.ChanceLabelPossibleColor || "#9CD500"
                        impossibleColor: table.st.ChanceLabelImpossibleColor || "#55632F"
                    }
                }
            }
            Text {
                renderType: ClassicMode.tableTextRender
                x: 4; y: 164; width: 42; height: 20
                text: qsTranslate("gameTable", "Speed:")
                color: table.st.SpeedTextColor || "#99D500"
                font.family: C.fontFamily; font.pixelSize: C.fontPx
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                renderType: ClassicMode.tableTextRender
                x: 52; y: 164; width: 18; height: 20
                text: speedSlider.value
                color: table.st.SpeedTextColor || "#99D500"
                font.family: C.fontFamily; font.pixelSize: C.fontPx
                verticalAlignment: Text.AlignVCenter
            }
            GreenSlider {
                id: speedSlider
                objectName: "horizontalSlider_speed"
                x: 76; y: 164; width: 94; height: 20
                // gameTableImpl::initGui(): in network games the minimum is the
                // server's pace (ClientThread: 12 - delayBetweenHandsSec), so the
                // animations never lag behind the game
                readonly property int minSpeed: {
                    GameTable.players; table.visible   // re-evaluated when a game starts
                    if (table.netMode === 0 || typeof Lobby === "undefined" || !Lobby) return 1
                    var d = Lobby.currentGameInfo().delayBetweenHandsSec
                    return (d !== undefined && d < 11) ? 12 - d : 1
                }
                from: minSpeed; to: 11; stepSize: 1; snapMode: Slider.SnapAlways
                value: Math.max(minSpeed, SettingsManager.readConfigInt("GameSpeed") || 4)
                onMinSpeedChanged: value = Math.max(minSpeed, SettingsManager.readConfigInt("GameSpeed") || 4)
                onMoved: SettingsManager.writeConfigInt("GameSpeed", value)
            }
            Button {
                id: breakBtn
                objectName: "pushButton_break"
                x: 176; y: 164; width: 80; height: 20
                visible: table.netMode !== 1
                text: table.netMode === 2 ? qsTranslate("gameTableImpl", "Lobby")
                    : table.breakState === 2 ? qsTranslate("gameTableImpl", "Start") : qsTranslate("gameTableImpl", "Stop")
                enabled: table.netMode === 2 || table.breakState !== 1
                onClicked: table.breakButtonClicked()
                focusPolicy: Qt.NoFocus
                // setBreakButtonStyle(): 0 default/disabled, 1 blink
                palette.button: table.breakBlink ? (table.st.BreakLobbyButtonBgBlinkColor || "#145300")
                              : enabled ? (table.st.BreakLobbyButtonBgColor || "#145300")
                              : (table.st.BreakLobbyButtonBgDisabledColor || "#145300")
                palette.buttonText: table.breakBlink ? (table.st.BreakLobbyButtonTextBlinkColor || "#99D500")
                                  : enabled ? (table.st.BreakLobbyButtonTextColor || "#99D500")
                                  : (table.st.BreakLobbyButtonTextDisabledColor || "#486F3E")
                font.weight: enabled || table.breakBlink ? Font.Normal : Font.Black
                // own label: the Fusion IconLabel has no renderType (sharp when scaled)
                contentItem: Text {
                    renderType: ClassicMode.tableTextRender
                    text: breakBtn.text
                    font: breakBtn.font
                    color: breakBtn.palette.buttonText
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }
        }
    }
}
