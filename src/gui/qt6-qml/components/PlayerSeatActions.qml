import QtQuick

// What may be done with a fellow player at the table, and doing it – the
// logic of the seat context menu (MyAvatarLabel of the Qt widgets client),
// shared by the modern opponent box (GamePlayerBox) and the classic seat
// (classic/components/SeatBox). The menus and confirmations stay with each
// layout; this only decides and acts.
//
// The actions only apply in a network game: only there does seatData carry a
// playerId (local games/CPU opponents: 0 → no actions).
QtObject {
    id: actions

    // GameTable.players[seatIndex]
    property var seatData: null
    property int seatIndex: -1

    readonly property bool _lobby: typeof Lobby !== "undefined" && !!Lobby
    readonly property bool _game: typeof GameTable !== "undefined" && !!GameTable
    readonly property bool _settings: typeof SettingsManager !== "undefined" && !!SettingsManager

    readonly property string playerName: seatData ? (seatData.name || "") : ""
    readonly property bool isComputer: seatData && seatData.isComputer !== undefined ? seatData.isComputer : false
    readonly property int playerId: seatData && seatData.playerId !== undefined ? seatData.playerId : 0
    readonly property bool isGuest: seatData && seatData.isGuest !== undefined ? seatData.isGuest : false
    readonly property bool isSelf: playerId !== 0 && _lobby && playerId === Lobby.myPlayerId

    readonly property bool ignored: {
        var _rev = _lobby ? Lobby.playerIgnoreListRevision : 0
        return _lobby && playerId !== 0 ? Lobby.isPlayerIgnored(playerId) : false
    }
    readonly property bool canIgnore: !isGuest && !isSelf && !ignored
    readonly property bool canUnignore: !isGuest && !isSelf && ignored
    readonly property bool canShowStats: !isGuest
    // Only in an internet game and only if the player has set an (existing)
    // avatar – as in MyAvatarLabel. seatData.avatar is only set when a file is
    // present. Guests are not allowed to report (the server rejects it too).
    readonly property bool canReportAvatar:
        !isSelf && !(_lobby && Lobby.isMyPlayerGuest)
        && _game && GameTable.isInternetGameRunning()
        && !!(seatData && seatData.avatar && seatData.avatar !== "")
    // The own, purely local note (stars + text), stored like the widgets
    // client in "PlayerTooltips"; only in an internet game, where a permanent
    // account is behind the name. Only for a taken seat: a player who left
    // the table takes the stars along (the seat data is then empty).
    readonly property bool canEditNote:
        playerName !== "" && !isGuest && !isSelf && !isComputer && _game && GameTable.isInternetGameRunning()
    readonly property bool hasActions:
        playerId !== 0 && !isComputer
        && (canIgnore || canUnignore || canShowStats || canReportAvatar || canEditNote)

    // The nick is a link to pokerth.net (MyNameLabel): only in an internet
    // game, not for guests and computer players.
    readonly property bool hasNickLink:
        playerName !== "" && !isGuest && !isComputer && _game && GameTable.isInternetGameRunning()
    // The link target as in MyNameLabel: the table view with all active players
    // in a ranking game, otherwise the player's profile. A function, so that
    // the table view lists the players of the moment of the click.
    function nickLink() {
        if (!hasNickLink) return ""
        var ranking = _lobby && Lobby.currentGameInfo().gameType === 4 // GAME_TYPE_RANKING
        return ranking ? GameTable.tableStatsUrl()
                       : "https://www.pokerth.net/redirect_user_profile.php?nick=" + encodeURIComponent(playerName)
    }

    readonly property int rating: {
        var _rev = _settings ? SettingsManager.playerNotesRevision : 0
        return canEditNote && _settings ? SettingsManager.playerRating(playerName) : 0
    }
    readonly property string note: {
        var _rev = _settings ? SettingsManager.playerNotesRevision : 0
        return canEditNote && _settings ? SettingsManager.playerNote(playerName) : ""
    }

    function ignore() { if (_lobby) Lobby.ignorePlayer(playerId) }
    function unignore() { if (_lobby) Lobby.unignorePlayer(playerId) }
    function showStats() { if (_lobby) Lobby.showPlayerStats(playerId) }
    function reportAvatar() { if (_game) GameTable.reportAvatar(seatIndex) }
    function setNote(text) { if (_settings) SettingsManager.setPlayerNote(playerName, text, rating) }
    function setRating(stars) { if (_settings) SettingsManager.setPlayerNote(playerName, note, stars) }
}
