import QtQuick

// Emoji reactions at the table (a port from the web client), without a view:
// sent through the game chat as "/emoji 🎉"; received ones are intercepted by
// GameHandler::appendChat and reported as GameTable.reactionReceived. The own
// reaction plays at once, its server echo is dropped. The table plays the
// animation (GameReactionFx) at the seat play() names.
QtObject {
    id: reactions

    // Only in network games, where human opponents play along.
    property bool networkGame: false
    readonly property bool enabled: networkGame && SettingsManager.configRevision >= 0
                                    && SettingsManager.readConfigInt("DisableEmojiReactions") === 0

    // seatIndex: GameTable.players, -1 = the sender is not seated (a spectator)
    signal play(int seatIndex, string emoji)

    property string _lastOwn: ""
    property double _lastOwnTime: 0

    function send(emoji) {
        _lastOwn = emoji
        _lastOwnTime = Date.now()
        play(0, emoji)
        GameTable.sendChat("/emoji " + emoji)
    }

    property Connections _game: Connections {
        target: GameTable
        function onReactionReceived(playerName, emoji) {
            if (!reactions.enabled) return
            var idx = -1
            for (var i = 0; i < GameTable.players.length && idx < 0; i++)
                if (GameTable.players[i].name !== "" && GameTable.players[i].name === playerName) idx = i
            if (idx <= 0 && emoji === reactions._lastOwn && Date.now() - reactions._lastOwnTime < 3000)
                return
            reactions.play(idx, emoji)
        }
    }
}
