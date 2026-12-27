import QtQuick

import "../widgets"

// waitRejoinStartGameMsgBox (gameLobbyDialogImpl): the seat in the running game
// is ours again, the server puts us at the table with the next hand. Shown by
// the internet lobby and by the waiting room of a network game.
WMessageBox {
    modality: Qt.NonModal
    title: "PokerTH"
    text: qsTranslate("GameWaitPage", "Waiting for the start of the next hand to rejoin the game")
    buttons: []
}
