import QtQuick

// The way back into a running game after a lost connection (startWindowImpl::
// callRejoinPossibleDialog): the question and its answer, without a view.
// The server offers it with the login (InitAck.rejoinGameId →
// Lobby.rejoinOfferGameId). Closing the view without a choice counts as "no",
// so that the offer does not pop up again; only the first answer counts.
QtObject {
    id: offer

    property bool answered: true

    readonly property string title: qsTranslate("LobbyPage", "Rejoin possible")
    readonly property string text: qsTranslate("LobbyPage", "There is an existing session with a previous game.<br>Do you want to rejoin this game?")

    // A function: a binding may still be old in Lobby.onRejoinOfferChanged.
    function available() { return Lobby.rejoinOfferGameId !== 0 }
    // the view is about to open
    function ask() { answered = false }
    function answer(accepted) {
        if (answered) return
        answered = true
        if (accepted) Lobby.acceptRejoin()
        else Lobby.declineRejoin()
    }
}
