import QtQuick

import "../config" as Config

// The community "suggest" in the waiting room (ported from the legacy
// bbcbot), shared by the modern GameWaitPage and the classic
// StartNetworkGameDialog: may I suggest players for this table, and doing it.
//
// Two kinds of audience may suggest, in an invite game (GameType 3) and only
// with the community settings enabled:
//   • the CREATOR of their own table – their type comes EXPLICITLY from the
//     preset (Config.BotSuggest.createdSuggestType, set when creating);
//   • every COMMUNITY ADMIN at a foreign table of their community (BBC step
//     or WEC) – there the type is not known and is derived from the game
//     settings (Config.BotSuggest.suggestTypeForGameInfo; the table name is
//     freely editable and is deliberately NOT consulted).
// The admin match (bbcadmins.txt / wecadmins.txt) runs asynchronously and
// only once the purely local fingerprint already delivers a suggest type – at
// all other tables the feature costs no request.
QtObject {
    id: suggest

    // Lobby.currentGameInfo() of the table
    property var info: ({})
    property bool isGameAdmin: false

    readonly property bool _lobby: typeof Lobby !== "undefined" && !!Lobby

    readonly property bool enabled: Config.Parameters.showCommunityContent
        && Config.Parameters.showCommunitySuggest
        && ((info && info.gameType) || 1) === 3
    // The type of your own (created) table or the type recognised from the settings.
    readonly property string ownType:
        (isGameAdmin && Config.BotSuggest.isSuggestType(Config.BotSuggest.createdSuggestType))
        ? Config.BotSuggest.createdSuggestType : ""
    readonly property string tableType: enabled ? Config.BotSuggest.suggestTypeForGameInfo(info) : ""
    // For foreign admins every recognised community type (BBC step, WEC) is
    // enabled; Config.BotSuggest picks the responsible admin list by the type.
    readonly property bool needsAdminCheck: enabled
        && ownType.length === 0
        && Config.BotSuggest.isSuggestType(tableType)
        && !(_lobby && Lobby.isMyPlayerGuest)
    property bool communityAdmin: false
    readonly property string effectiveType: ownType.length > 0
        ? ownType : (communityAdmin ? tableType : "")
    readonly property bool canSuggest: enabled && effectiveType.length > 0
    property bool busy: false

    // A mere change of the type (step ⇄ WEC) has to re-match as well: the two
    // communities keep separate admin lists.
    onNeedsAdminCheckChanged: resolveAdmin()
    onTableTypeChanged: resolveAdmin()
    Component.onCompleted: resolveAdmin()

    // It is only started on a change to "foreign community table". The cache
    // and the failure throttling live in Config.BotSuggest, so entering again
    // usually costs no network.
    function resolveAdmin() {
        // An admin flag set earlier only applies to the type it was
        // determined for – otherwise a BBC admin would enable the button at a
        // foreign WEC table (and the other way round).
        communityAdmin = false
        if (!needsAdminCheck || !_lobby)
            return
        var gameId = Lobby.currentGameId
        var type = tableType
        Config.BotSuggest.isCommunityAdmin(type, Lobby.myPlayerName, function(isAdmin) {
            // A late hit after a table change must not enable the button.
            if (suggest._lobby && Lobby.currentGameId === gameId && suggest.tableType === type)
                suggest.communityAdmin = isAdmin
        })
    }

    function run() {
        if (!_lobby || busy || effectiveType.length === 0)
            return
        busy = true
        Config.BotSuggest.suggestForType(effectiveType,
            Lobby.idlePlayerNames(), Lobby.playingPlayerEntries(),
            function(ok, message) {
                suggest.busy = false
                // Only show it locally at the trigger (like the PM reply of the
                // bbcbot to the requester) – do not broadcast it into the lobby.
                if (ok && message.length > 0)
                    Lobby.postLocalChatNote(message)
            })
    }
}
