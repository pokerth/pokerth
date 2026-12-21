.pragma library
// Classic mode: the decisions of the widget game table (gameTableImpl),
// ported 1:1. Input is ClassicTable.handState() (raw engine values).

// PLAYER_ACTION_* and BUTTON_* (game_defs.h)
var ACTION_NONE = 0, ACTION_FOLD = 1, ACTION_ALLIN = 6
var BUTTON_SMALL_BLIND = 2, BUTTON_BIG_BLIND = 3

function amount(v) {
    return "$" + String(v).replace(/\B(?=(\d{3})+(?!\d))/g, ",")
}

// gameTableImpl::getMyCallAmount()
function myCallAmount(s) {
    if (s.myCash + s.mySet <= s.highestSet)
        return s.myCash
    return s.highestSet - s.mySet
}

// gameTableImpl::getMyBetAmount(): the value on the bet/raise button, at least
// the minimum raise (capped by the cash).
function myBetAmount(s, betRaiseText) {
    var betValue = parseInt(String(betRaiseText).replace(/[^0-9]/g, "")) || 0
    var minimum = s.highestSet - s.mySet + s.minimumRaise
    if (betValue < minimum)
        return Math.min(minimum, s.myCash)
    return betValue
}

/**
 * gameTableImpl::provideMyActions(mode).
 * str: {raise, bet, call, check, fold, allIn} (style I18N or English).
 * last: {betRaise, callCheck, foldCheckable} – current button state.
 * Returns {disabled, fold, betRaise, callCheck, allIn, sliderMin, sliderMax,
 *          isRaise, isBet, checkable}.
 */
function provideMyActions(s, mode, str, last) {
    var r = { disabled: false, fold: "", betRaise: "", callCheck: "", allIn: "",
              sliderEnabled: true, sliderMin: 0, sliderMax: 0,
              isRaise: false, isBet: false, checkable: last.foldCheckable }
    if (s.myAction === ACTION_ALLIN || s.myAction === ACTION_FOLD || s.myCash === 0
            || (mode !== 0 && s.mySet === s.highestSet && s.myAction !== ACTION_NONE)
            || !s.mySessionActive) {
        r.disabled = true
        r.sliderEnabled = false
        r.checkable = false
        return r
    }

    if (s.round === 0) {
        if (s.myCash + s.mySet > s.highestSet && !s.fullBetRule)
            r.betRaise = str.raise + "\n" + amount(myBetAmount(s, last.betRaise))
        if (s.mySet === s.highestSet && s.myButton === BUTTON_BIG_BLIND) {
            r.callCheck = str.check
        } else {
            var call = myCallAmount(s)
            r.callCheck = call === 0 ? str.check : str.call + "\n" + amount(call)
        }
        r.fold = str.fold
        if (!s.fullBetRule)
            r.allIn = str.allIn
    } else {
        r.fold = (s.highestSet === 0 && last.foldCheckable) ? str.check + " /\n" + str.fold : str.fold
        if (s.highestSet === 0) {
            r.callCheck = str.check
            r.betRaise = str.bet + "\n" + amount(myBetAmount(s, last.betRaise))
        }
        if (s.highestSet > 0 && s.highestSet > s.mySet) {
            var c = myCallAmount(s)
            r.callCheck = c === 0 ? str.check : str.call + "\n" + amount(c)
            if (s.myCash + s.mySet > s.highestSet && !s.fullBetRule)
                r.betRaise = str.raise + "\n" + amount(myBetAmount(s, last.betRaise))
        }
        if (!s.fullBetRule)
            r.allIn = str.allIn
    }

    if (mode === 0) {
        if (s.myAction !== ACTION_FOLD && s.myAction !== ACTION_ALLIN) {
            r.betRaise = str.bet + "\n" + amount(myBetAmount(s, last.betRaise))
            r.callCheck = str.check
            if ((s.activePlayers > 2 && s.myButton === BUTTON_SMALL_BLIND)
                    || (s.activePlayers <= 2 && s.myButton === BUTTON_BIG_BLIND))
                r.fold = str.fold
            else
                r.fold = str.check + " /\n" + str.fold
            r.allIn = str.allIn
        } else {
            r.betRaise = r.callCheck = r.fold = r.allIn = ""
            r.sliderEnabled = false
            r.checkable = false
        }
    }

    if (r.betRaise === "")
        r.sliderEnabled = false

    if (r.betRaise.indexOf(str.raise) === 0) {
        r.sliderMin = s.highestSet - s.mySet + s.minimumRaise
        r.sliderMax = s.myCash
        r.isRaise = true
    } else if (r.betRaise.indexOf(str.bet) === 0) {
        r.sliderMin = s.smallBlind * 2
        r.sliderMax = s.myCash
        r.isBet = true
    }
    return r
}
