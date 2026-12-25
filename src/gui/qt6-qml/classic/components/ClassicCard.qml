import QtQuick

// MyCardsPixmapLabel of the widget table (48 x 76):
//  - flip (startFlipCards): the flip side shrinks horizontally in steps
//    of 40 ms down to <= 10 %, then the front grows back from 0 (step by
//    game speed: <=4 0.1, <=6 0.2, <=8 0.25, <=10 0.5; speed 11 none)
//  - fade (startFadeOut): opacity 1 -> 0.25 in steps of 40 ms (<=4 0.01,
//    <=7 0.02, <=10 0.04; speed 11 none); stays until faded is cleared
//  - anti-peek (fastFlipCards): the front is hidden behind the flip side
//    while not peeking
//  - deal (dealFlopCards1..6 & co.): the board card lies face down first
//    and is turned over later; before that the slot is still empty
Item {
    id: c
    width: 48; height: 76

    property int card: -1
    property url flipside
    property int speed: 4            // guiGameSpeed
    property bool faded: false       // startFadeOut was called
    property int fadeSpeed: speed    // own fold: startFadeOut(10)
    property bool hideFront: false   // anti-peek: show the flip side instead
    readonly property url frontSource: card >= 0 ? (ClassicStyle.cardDir, ClassicStyle.card(card)) : ""

    // --- flip --------------------------------------------------------------
    property int phase: 0            // 0 none, 1 shrinking flip side, 2 growing front,
                                     // -1 not dealt yet, 3 dealt face down
    readonly property bool dealing: card >= 0 && phase !== 0
    property real size1: 1.0
    property real size2: 0.0
    property real flipStep: 0.1
    function startFlip() {
        dealTimer.stop()
        stopFade()
        if (speed >= 11) { phase = 0; return }
        flipStep = speed <= 4 ? 0.1 : speed <= 6 ? 0.2 : speed <= 8 ? 0.25 : 0.5
        size1 = 1.0; size2 = 0.0
        phase = 1
        flipTimer.restart()
    }
    Timer {
        id: flipTimer
        interval: 40; repeat: true
        onTriggered: {
            if (c.size1 > 0.1) { c.size1 -= c.flipStep; return }
            if (c.phase === 1) { c.phase = 2; return }
            if (c.size2 < 0.95) { c.size2 += c.flipStep; return }
            c.phase = 0
            stop()
            if (c.faded) c.beginFade()
        }
    }

    // --- deal --------------------------------------------------------------
    // backAfter ms: the flip side appears; flipAfter ms: it is turned over
    // (with the flip animation, or at once without it)
    function deal(backAfter, flipAfter, animate) {
        flipTimer.stop(); stopFade()
        dealTimer.backAt = backAfter; dealTimer.flipAt = flipAfter; dealTimer.animate = animate
        dealTimer.start0 = Date.now()
        phase = backAfter > 0 ? -1 : 3
        if (flipAfter <= 0) { dealTimer.turn(); return }
        dealTimer.restart()
    }
    Timer {
        id: dealTimer
        property int backAt: 0
        property int flipAt: 0
        property bool animate: true
        property real start0: 0
        interval: 10; repeat: true
        function turn() {
            stop()
            if (animate) c.startFlip()
            else { c.phase = 0; if (c.faded) c.beginFade() }
        }
        onTriggered: {
            var elapsed = Date.now() - start0
            if (c.phase === -1 && elapsed >= backAt) c.phase = 3
            if (elapsed >= flipAt) turn()
        }
    }

    // --- fade --------------------------------------------------------------
    property real frameOpacity: 1.0
    function stopFade() { fadeTimer.stop(); frameOpacity = 1.0 }
    // the showdown fade follows the flip (postRiverRunAnimation2 -> 3)
    onFadedChanged: if (!faded) stopFade(); else if (phase === 0) beginFade()
    function beginFade() {
        if (fadeSpeed >= 11) return
        fadeTimer.step = fadeSpeed <= 4 ? 0.01 : fadeSpeed <= 7 ? 0.02 : 0.04
        frameOpacity = 1.0
        fadeTimer.restart()
    }
    Timer {
        id: fadeTimer
        property real step: 0.01
        interval: 40; repeat: true
        onTriggered: { if (c.frameOpacity > 0.25) c.frameOpacity -= step; else stop() }
    }
    onCardChanged: if (card < 0) { flipTimer.stop(); dealTimer.stop(); phase = 0 }

    // normal paint (and the fade, which draws the same picture translucent)
    Image {
        anchors.fill: parent
        visible: c.phase === 0
        opacity: c.frameOpacity
        source: c.card < 0 || c.hideFront ? c.flipside : c.frontSource
    }
    Image {
        anchors.fill: parent
        visible: c.phase === 1 || c.phase === 3
        source: c.flipside
        transform: Scale { origin.x: c.width / 2; xScale: Math.max(0, c.size1) }
    }
    Image {
        anchors.fill: parent
        visible: c.phase === 2
        source: c.frontSource
        transform: Scale { origin.x: c.width / 2; xScale: Math.max(0, c.size2) }
    }
}
