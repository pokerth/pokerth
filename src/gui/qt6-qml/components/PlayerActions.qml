import QtQuick

// What may be done with another player, and doing it – shared by the player
// lists of the lobby (PlayerListItem, the classic LobbyDialog) and, with the
// additions of PlayerSeatActions, by the seats at the table. The menus and
// confirmations stay with each layout; this only decides and acts.
QtObject {
    id: actions

    property int playerId: 0
    property string playerName: ""
    property bool isGuest: false

    readonly property bool isSelf: playerId !== 0 && playerId === Lobby.myPlayerId
    // a registered other player
    readonly property bool _other: !isSelf && !isGuest

    readonly property bool ignored: {
        Lobby.playerIgnoreListRevision
        return playerId !== 0 && Lobby.isPlayerIgnored(playerId)
    }
    readonly property bool canIgnore: _other && !ignored
    readonly property bool canUnignore: _other && ignored
    readonly property bool canShowStats: !isGuest
    // Private message: guests are not allowed to chat at all on the server side –
    // neither as a sender nor as a RECIPIENT. Players at a RUNNING table get
    // their messages once the game is over (the server holds them back).
    readonly property bool canSendPm: _other && !Lobby.isMyPlayerGuest
    // Into the own invite-only game.
    readonly property bool canInvite: _other && Lobby.canInviteFromCurrentGame
    readonly property bool inAnyGame: { Lobby.gameListRevision; return Lobby.isPlayerInAnyGame(playerId) }
    // server admins, never on oneself
    readonly property bool canBan: Lobby.isCurrentPlayerAdmin && !isSelf

    // The game the player sits in, "" = none. A function: it looks through all
    // games, so only ask while somebody sees it.
    function inGameName() {
        Lobby.gameListRevision
        return Lobby.playerInGameName(playerId)
    }

    function invite() { Lobby.invitePlayer(playerId) }
    function ignore() { Lobby.ignorePlayer(playerId) }
    function unignore() { Lobby.unignorePlayer(playerId) }
    function showStats() { Lobby.showPlayerStats(playerId) }
    function ban() { Lobby.adminBanPlayer(playerId) }
}
