import QtQuick

// The mouse wheel on the bet amount (the slider and the amount field of the
// modern GameActionBar and of the classic table): one wheel step = half a
// big blind (one small blind) up or down, as in other poker software. The
// amount snaps to whole steps and stays within [minimum, maximum]; the
// maximum (all-in) is reached exactly.
//
// Put it into the control and apply the result:
//   BetWheel { amount: x; minimum: a; maximum: b; bigBlind: GameTable.bigBlind
//              onStepped: (v) => x = v }
WheelHandler {
    id: wheel
    property int amount: 0
    property int minimum: 0
    property int maximum: 0
    property int bigBlind: 0
    signal stepped(int value)

    // the handler only reports, the caller sets the amount
    target: null
    enabled: maximum > 0 && maximum >= minimum
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    // touchpads deliver small deltas: count whole steps of 120 (one notch)
    property real _acc: 0

    function next(value, steps) {
        // half a big blind (a small blind; at least one chip)
        var st = Math.max(1, Math.round(bigBlind / 2))
        var v = value
        if (steps > 0) {
            if (v >= maximum) return maximum
            v = (Math.floor(v / st) + steps) * st
        } else if (steps < 0) {
            v = (Math.ceil(v / st) + steps) * st
        }
        return Math.max(minimum, Math.min(maximum, v))
    }

    onWheel: (event) => {
        var d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
        if (event.inverted) d = -d
        _acc += d
        var steps = _acc > 0 ? Math.floor(_acc / 120) : Math.ceil(_acc / 120)
        if (steps === 0) return
        _acc -= steps * 120
        var v = next(amount, steps)
        if (v !== amount) stepped(v)
    }
}
