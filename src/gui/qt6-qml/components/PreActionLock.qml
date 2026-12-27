import QtQuick

// When may an action be noted before the own turn? The one place for the rule,
// used by the modern GameActionBar and the classic table.
//
// Closed after the own action and from the end of a betting round until the new
// board cards are turned over: a click that comes too late must not be
// remembered for the next round, and the buttons must not carry the amounts of
// the round that is over. An opponent's (re-)raise opens the lock again.
QtObject {
    id: lock

    // New board cards are being turned over (bound by the table).
    property bool boardDealing: false

    // false after the own action / at the end of a round, true at the start of
    // a round, on the own turn or on a raise of an opponent
    property bool preSelectEnabled: true
    // from the last action of a betting round until the values of the next one
    // are there (roundValuesReady), it is my turn or a new hand begins
    property bool roundEnded: false

    // The round as a whole is open (also for the action on the own turn).
    readonly property bool roundOpen: !GameTable.showdownActive && !boardDealing && !roundEnded
    // An action may be noted, as far as the round is concerned (whether I can
    // still act in this hand is GameTable.canAct).
    readonly property bool open: roundOpen && preSelectEnabled

    // The own action has been sent.
    function close() { preSelectEnabled = false }
    function release() { preSelectEnabled = true; roundEnded = false }

    // The revealing is finished → the round is running
    onBoardDealingChanged: if (!boardDealing) preSelectEnabled = true

    // The same signals of GameTable, passed on when the lock has followed (which
    // of two receivers of one signal comes first is not defined). A table acts
    // on its turn here: a noted action may end the betting round at once, and
    // that must close the lock again.
    signal awaitingMyActionChanged()
    signal myTurnChanged()
    signal meInActionTriggered()

    // The board cards of the current round are on the table and turned over.
    function _boardIsUp() {
        var cards = ({ "Flop": 3, "Turn": 4, "River": 5 })[GameTable.phaseText] || 0
        return !boardDealing && GameTable.boardCards.filter(function(c) { return c >= 0 }).length >= cards
    }

    property Connections _game: Connections {
        target: GameTable
        function onHandNumberChanged() { lock.release() }
        // The authoritative turn window of the engine and the display's: no
        // leftover lock may block a running turn.
        function onAwaitingMyActionChanged() {
            if (GameTable.awaitingMyAction) lock.release()
            lock.awaitingMyActionChanged()
        }
        function onMyTurnChanged() {
            if (GameTable.myTurn) lock.release()
            lock.myTurnChanged()
        }
        // The own turn is settled (a noted action runs now): nothing can be
        // noted until an opponent raises or the next round starts.
        function onMeInActionTriggered() {
            lock.roundEnded = false
            lock.meInActionTriggered()
            lock.close()
        }
        function onBettingRoundEnded() { lock.close(); lock.roundEnded = true }
        // Every phase change is a round boundary. Preflop there is nothing to
        // turn over; flop/turn/river open when the new cards are turned over
        // (onBoardDealingChanged), at once if they already are.
        function onPhaseTextChanged() { lock.preSelectEnabled = lock._boardIsUp() }
        // The amounts of the new round are final.
        function onRoundValuesReady() {
            lock.roundEnded = false
            if (GameTable.phaseText === "Preflop") lock.preSelectEnabled = true
        }
        function onShowdownActiveChanged() { if (GameTable.showdownActive) lock.close() }
        // An opponent has bet or raised: I have to decide again – if I still can
        // (not after a fold/all-in or in the round end window, canAct). Pure
        // calls and checks leave callAmount at 0 and do not open the lock.
        // (Not on callAmountChanged: that fires after the own action as well,
        // with stale values.)
        function onRefreshActionTriggered() {
            if (GameTable.callAmount > 0 && !GameTable.myTurn && GameTable.canAct) lock.release()
        }
        // The check/call was not sent, the engine demands more: still my turn.
        function onActionRejected(requiredAmount, expectedAmount) { lock.preSelectEnabled = true }
    }
}
