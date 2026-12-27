import QtQuick
import "textutils.js" as TextUtils

// An incoming invitation to an invite-only game (gameLobbyDialogImpl::
// showInvitationDialog): the question and its answer, without a view.
// The view opens on received() and calls answer(); when it closes for another
// reason (Escape, the window's X) it calls answer(false), so that the inviter
// gets an answer and the LobbyHandler does not reject all further invitations
// as "busy". Only the first answer counts.
QtObject {
    id: invitation

    property int gameId: 0
    property string gameName: ""
    property string fromName: ""
    property bool answered: true

    readonly property string title: qsTranslate("LobbyPage", "Game invitation")
    readonly property string text:
        qsTranslate("LobbyPage", "You have been invited to the game <b>%1</b> by <b>%2</b>.<br>Would you like to join this game?")
            .arg(TextUtils.escapeHtml(gameName)).arg(TextUtils.escapeHtml(fromName))

    signal received()

    function answer(accepted) {
        if (answered) return
        answered = true
        if (accepted) Lobby.acceptGameInvitation(gameId)
        else Lobby.rejectGameInvitation(gameId, 0)      // 0 = DENY_GAME_INVITATION_NO
    }
    // the session is gone: nobody waits for an answer any more
    function drop() { answered = true }

    property Connections _lobby: Connections {
        target: Lobby
        function onGameInvitationReceived(gameId, gameName, fromName) {
            invitation.gameId = gameId
            invitation.gameName = gameName
            invitation.fromName = fromName
            invitation.answered = false
            invitation.received()
        }
    }
    // a destroyed popup emits no closed()
    Component.onDestruction: answer(false)
}
