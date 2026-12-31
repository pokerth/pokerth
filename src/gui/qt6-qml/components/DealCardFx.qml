import QtQuick

import "../config" as Config

// Dealing animation – after the web client (animateCardDeal): the hole cards
// fly face down from the centre of the table to the seats, two rounds, starting
// with the player after the dealer.
//
// Unlike in the web client the cards at a seat only appear once they have
// landed: the seat boxes bind their dealtCards to `dealt`. The own cards are
// turned over on landing (AvatarCardRow).
//
// It fills the zoom content of the table, so that it scales and pans with it.
Item {
    id: root

    // The seat box (SeatBox) of a seat, null if nobody is drawn there.
    property var boxForSeat: function(seat) { return null }
    // The box of my own seat: all cards fly in the size of its (large) cards.
    property SeatBox ownBox: null
    // Where the cards come from (the community cards).
    property Item source: null

    // Per seat: how many of the two hole cards lie there already.
    readonly property var allDealt: [2, 2, 2, 2, 2, 2, 2, 2, 2, 2]
    property var dealt: allDealt

    // The pace: one card after the other, so that the eye can follow them around
    // the table. Local games deal faster if the game speed is above the default
    // (speed unit 70 ms), with the same rhythm.
    readonly property int stepMs: 150
    readonly property int flightMs: 450
    readonly property int defaultSpeedUnit: 70
    property real _pace: 1.0

    property var _flights: []
    property var _actionsAtDeal: []
    property int _landed: 0

    // speedUnit: the pacing unit of a local game (0 = no pauses at all), -1 in
    // network games.
    function deal(speedUnit) {
        finish()
        if (!Config.Parameters.dealAnimation || !visible || !GameTable || speedUnit === 0)
            return
        _pace = speedUnit < 0 ? 1.0 : Math.min(1.0, speedUnit / defaultSpeedUnit)

        var players = GameTable.players
        var dealer = 0
        for (var i = 0; i < players.length; i++)
            if (players[i].button === 1) dealer = i
        var seats = []
        for (var k = 1; k <= players.length; k++) {
            var seat = (dealer + k) % players.length
            if (players[seat].name !== "" && players[seat].active && boxForSeat(seat))
                seats.push(seat)
        }
        if (seats.length === 0)
            return

        var state = allDealt.slice()
        var list = []
        for (var card = 0; card < 2; card++) {
            for (var s = 0; s < seats.length; s++) {
                state[seats[s]] = 0
                list.push({ seat: seats[s], card: card, delay: Math.round(list.length * stepMs * _pace),
                            tilt: Math.random() * 16 - 8 })
            }
        }
        dealt = state
        _actionsAtDeal = players.map(function(p) { return p.action })
        _flights = list
    }

    // Show all cards at once (the hand goes on, the page is left …).
    function finish() {
        _flights = []
        _landed = 0
        dealt = allDealt
    }

    function _setDealt(seat, count) {
        if (dealt[seat] >= count)
            return
        var state = dealt.slice()
        state[seat] = count
        dealt = state
    }

    // The game does not wait for the animation: whoever has to act (me) or has
    // acted already gets the cards at once.
    function _catchUp() {
        if (_flights.length === 0)
            return
        if (GameTable.myTurn || (GameTable.timeoutSeatId === 0 && !GameTable.spectating))
            _setDealt(0, 2)
        var players = GameTable.players
        for (var i = 0; i < players.length; i++)
            // (a blind can put a player all-in right at the start)
            if (players[i].action > 0 && players[i].action !== _actionsAtDeal[i])
                _setDealt(i, 2)
    }

    function _land(seat, card) {
        _setDealt(seat, card + 1)
        _landed++
        // Not from within the animation of the card that would be deleted.
        if (_landed === _flights.length)
            Qt.callLater(_cleanUp)
    }

    function _cleanUp() {
        if (_flights.length > 0 && _landed === _flights.length)
            finish()
    }

    onVisibleChanged: if (!visible) finish()

    Connections {
        target: (typeof GameTable !== "undefined") ? GameTable : null
        function onHoleCardsDealt(speedUnit) { root.deal(speedUnit) }
        function onMyTurnChanged() { root._catchUp() }
        function onTimeoutChanged() { root._catchUp() }
        function onPlayersChanged() { root._catchUp() }
        function onHoleCardsRevealed(seatId) { root.finish() }
        function onBoardCardCountChanged() { if (GameTable.boardCardCount > 0) root.finish() }
    }

    Repeater {
        model: root._flights
        delegate: CardImage {
            id: flight
            required property var modelData
            property rect from
            property rect to
            property real progress: 0
            property bool flying: false

            // Not if the card lies at the seat already (_catchUp).
            visible: flying && root.dealt[modelData.seat] <= modelData.card
            // The size of my own cards, shrinking to the size of the cards at the
            // seat on the last part of the way. Size and render scale are those
            // of my own cards, so that both use the same raster of the card back.
            property real ownWidth: 0
            readonly property real shrink: Math.max(0, (progress - 0.7) / 0.3)
            cardIndex: -1
            transformOrigin: Item.Center
            x: from.x + (to.x - from.x) * progress + (to.width - width) / 2
            y: from.y + (to.y - from.y) * progress + (to.height - height) / 2
            scale: width > 0 ? (ownWidth + (to.width - ownWidth) * shrink) / width : 1
            rotation: modelData.tilt * (1 - progress)

            // The positions are read only now: at the first hand the page has
            // just been opened and is not laid out yet when the cards are dealt.
            function takeOff() {
                var box = root.boxForSeat(modelData.seat)
                if (!box || !root.source || !root.ownBox)
                    return
                var own = root.ownBox.cardItem(0)
                width = own.width
                height = own.height
                renderScale = root.ownBox.cardRenderScale
                ownWidth = own.mapToItem(root, 0, 0, own.width, own.height).width
                var target = box.cardItem(modelData.card)
                to = target.mapToItem(root, 0, 0, target.width, target.height)
                var c = root.source.mapToItem(root, root.source.width / 2, root.source.height / 2)
                from = Qt.rect(c.x - to.width / 2, c.y - to.height / 2, to.width, to.height)
                flying = true
            }

            SequentialAnimation {
                running: true
                PauseAnimation { duration: flight.modelData.delay }
                ScriptAction { script: flight.takeOff() }
                NumberAnimation {
                    target: flight; property: "progress"
                    from: 0; to: 1
                    duration: Math.round(root.flightMs * root._pace)
                    easing.type: Easing.OutQuad
                }
                ScriptAction {
                    script: {
                        flight.flying = false
                        root._land(flight.modelData.seat, flight.modelData.card)
                    }
                }
            }
        }
    }
}
