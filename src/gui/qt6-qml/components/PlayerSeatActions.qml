import QtQuick
import "textutils.js" as TextUtils

// PlayerActions for a fellow player at the table – the logic of the seat
// context menu (MyAvatarLabel of the Qt widgets client), shared by the modern
// opponent box (GamePlayerBox) and the classic seat (classic/components/SeatBox).
//
// The actions only apply in a network game: only there does seatData carry a
// playerId (local games/CPU opponents: 0 → no actions).
PlayerActions {
    id: actions

    // GameTable.players[seatIndex]
    property var seatData: null
    property int seatIndex: -1

    playerName: seatData ? (seatData.name || "") : ""
    playerId: seatData ? (seatData.playerId || 0) : 0
    isGuest: !!seatData && !!seatData.isGuest
    readonly property bool isComputer: !!seatData && !!seatData.isComputer
    // (no signal of its own: looked up again whenever the seat changes)
    readonly property bool _internet: { seatData; return GameTable.isInternetGameRunning() }

    // Only in an internet game and only if the player has set an (existing)
    // avatar – as in MyAvatarLabel. seatData.avatar is only set when a file is
    // present. Guests are not allowed to report (the server rejects it too).
    readonly property bool canReportAvatar:
        !isSelf && !Lobby.isMyPlayerGuest && _internet && !!seatData && !!seatData.avatar
    // The own, purely local note (stars + text), stored like the widgets
    // client in "PlayerTooltips"; only in an internet game, where a permanent
    // account is behind the name. Only for a taken seat: a player who left
    // the table takes the stars along (the seat data is then empty).
    readonly property bool canEditNote:
        playerName !== "" && !isGuest && !isSelf && !isComputer && _internet
    readonly property bool hasActions:
        playerId !== 0 && !isComputer
        && (canIgnore || canUnignore || canShowStats || canReportAvatar || canEditNote)

    // The nick is a link to pokerth.net (MyNameLabel): only in an internet
    // game, not for guests and computer players.
    readonly property bool hasNickLink:
        playerName !== "" && !isGuest && !isComputer && _internet
    // The link target as in MyNameLabel: the table view with all active players
    // in a ranking game, otherwise the player's profile. A function, so that
    // the table view lists the players of the moment of the click.
    function nickLink() {
        if (!hasNickLink) return ""
        var ranking = Lobby.currentGameInfo().gameType === 4 // GAME_TYPE_RANKING
        return ranking ? GameTable.tableStatsUrl() : TextUtils.profileUrl(playerName)
    }

    readonly property int rating: {
        SettingsManager.playerNotesRevision
        return canEditNote ? SettingsManager.playerRating(playerName) : 0
    }
    readonly property string note: {
        SettingsManager.playerNotesRevision
        return canEditNote ? SettingsManager.playerNote(playerName) : ""
    }

    function reportAvatar() { GameTable.reportAvatar(seatIndex) }
    function setNote(text) { SettingsManager.setPlayerNote(playerName, text, rating) }
    function setRating(stars) { SettingsManager.setPlayerNote(playerName, note, stars) }
}
