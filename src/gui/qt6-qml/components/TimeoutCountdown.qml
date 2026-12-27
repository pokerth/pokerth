import QtQuick

// The AFK timeout warning (timeoutMsgBoxImpl of the Qt widgets client): the
// countdown and its texts, without a view. The modern popup and the classic
// message box show it; the beep comes from LobbyHandler::onTimeoutWarning.
QtObject {
    id: countdown

    // The warning is on the screen: only then does the countdown run.
    property bool shown: false
    property int reason: 0          // NetTimeoutReason
    property int remainingSec: 0
    property bool expired: false

    readonly property string title: qsTranslate("pokerth", "Timeout Warning")
    // The texts 1:1 as in timeoutMsgBoxImpl::timerRefresh.
    readonly property string text: {
        if (expired)
            return reason === 2
                   ? qsTranslate("pokerth", "Timeout expired. You are being removed from the game.")
                   : qsTranslate("pokerth", "Timeout expired. You will be disconnected.")
        if (reason === 1)
            return qsTranslate("pokerth", "You are game-admin of an open game which will time out in %1 seconds.").arg(remainingSec)
        if (reason === 2)
            return qsTranslate("pokerth", "You did not act in the game recently. You will be removed from the game in %1 seconds.").arg(remainingSec)
        return qsTranslate("pokerth", "Your connection is about to time out due to inactivity in %1 seconds.").arg(remainingSec)
    }
    readonly property string hint: qsTranslate("pokerth", "Please click \"OK\" to stop the countdown!")

    function start(theReason, sec) {
        reason = theReason
        remainingSec = sec
        expired = false
    }
    // OK: resets the inactivity timer of the server
    function stop() { if (!expired) Lobby.resetNetworkTimeout() }

    property Timer _timer: Timer {
        interval: 1000
        repeat: true
        running: countdown.shown && !countdown.expired
        onTriggered: {
            if (countdown.remainingSec > 0) countdown.remainingSec--
            if (countdown.remainingSec <= 0) countdown.expired = true
        }
    }
}
