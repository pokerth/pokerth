import QtQuick
import QtQuick.Controls
import QtQuick.Templates as T

import "linedocument.js" as Doc

// The message history of a chat - ONE contiguous rich text document in a
// Flickable, with the scroll, hover and link logic of the modern ChatBox.
// Shared by every chat/log display: the modern ChatBox and the classic
// layout's displays (ChatLog, WTextBrowser) use THIS component and only set
// the look (colours, font, padding, scroll bar), so all fixes apply to both.
//
// Sources (one of them):
//   • chatSource: GameTable or Lobby (chatLog / chatLine(i) and the line
//     signals chatLineAppended / chatLinesRemoved / chatLineChanged /
//     chatReset). lineFor / documentLines can map them (nick colours, the
//     dark lobby colours).
//   • logModel: GameTable.gameLog (html, lineAppended(html), linesRemoved, htmlChanged)
//   • text: a fixed document (about texts, the mailbox history)
// htmlFilter is applied to every line / document of the first two (the
// classic render scale).
Item {
    id: hist

    // ── API ──────────────────────────────────────────────────────────────
    property var chatSource: null
    property var lineFor: function(i) { return hist.chatSource.chatLine(i) }
    property var documentLines: function() { return hist.chatSource.chatLog }
    property var logModel: null
    property string text
    property var htmlFilter: function(html) { return html }
    // the handler's ChatTranslator: the globe symbol on the line under the mouse
    property var chatTranslator: null
    // keep the end in view when text is added (false: never scroll by itself)
    property bool autoScroll: true
    // scrolled back: return to the end after 15 s without a gesture. Not in the
    // game log (both layouts): reading an earlier hand takes longer, scrolling
    // to the end follows along again.
    property bool returnToEnd: !logModel
    // "at the end" with this tolerance (subpixels, lines wrapping later)
    property real endTolerance: 4
    // A fixed free space for the vertical scroll bar (see msgText.width).
    property real scrollGutter: 14
    // The vertical scroll bar; a caller may set its own (look) - it is
    // attached to the Flickable here, its pressed state is watched here.
    property T.ScrollBar scrollBar: ScrollBar {
        policy: msgFlick.contentHeight > msgFlick.height + 4
                ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
    }
    // right click: contextMenuRequested(link) (false: the caller brings its own menu)
    property bool contextMenuTap: true

    readonly property alias textEdit: msgText
    readonly property alias flickable: msgFlick
    readonly property alias translateHover: hover
    readonly property bool following: msgFlick.autoScroll

    signal linkActivated(string link)
    signal contextMenuRequested(string link)

    // An external jump to the end = "follow along again".
    function scrollToEnd() { msgFlick.scrollToBottom() }
    // Load the whole document anew (e.g. lineFor / documentLines changed).
    function reload() { _reload() }

    // ── The translate symbol only on the line under the mouse cursor ──────
    ChatTranslateHover {
        id: hover
        translator: hist.chatTranslator
        textEdit: msgText
    }
    function _updateHoverLine(x, y) { hover.update(x, y) }
    function _clearHoverLine() { hover.clear() }

    // A new message (or a symbol being shown/hidden) shifts all
    // positions behind it → discard the cached line range.
    // Load the whole history - only while the box really is visible (see msgText).
    function _reload() {
        hover.reset()
        if (logModel)
            msgText.text = hist.visible ? hist.htmlFilter(logModel.html) : ""
        else if (chatSource)
            msgText.text = hist.visible ? hist.htmlFilter(Doc.documentFor(hist.documentLines())) : ""
        else
            msgText.text = hist.text
    }
    onChatSourceChanged: _reload()
    onLogModelChanged: _reload()
    onTextChanged: if (!logModel && !chatSource) _reload()

    // scrolled back: the text stays where the reader is
    function _linesRemoved(count) {
        hover.reset()
        var h0 = msgText.contentHeight
        Doc.removeLines(msgText, count)
        if (!msgFlick.autoScroll) {
            msgFlick.savedContentY = Math.max(0, msgFlick.savedContentY - (h0 - msgText.contentHeight))
            if (!msgFlick.moving && !hist.scrollBar.pressed)
                msgFlick.restoreScroll()
        }
    }
    Connections {
        target: hist.chatSource
        function onChatReset() { hist._reload() }
        function onChatLineAppended(index) {
            if (!hist.visible) return
            hover.reset()
            Doc.appendLine(msgText, hist.htmlFilter(hist.lineFor(index)))
        }
        function onChatLinesRemoved(count) {
            if (hist.visible) hist._linesRemoved(count)
        }
        function onChatLineChanged(index) {
            if (!hist.visible) return
            hover.reset()
            if (!Doc.replaceLine(msgText, index, hist.htmlFilter(hist.lineFor(index))))
                hist._reload()
        }
    }
    Connections {
        target: hist.logModel
        function onHtmlChanged() { hist._reload() }
        function onLineAppended(html) {
            if (!hist.visible) return
            hover.reset()
            Doc.appendLine(msgText, hist.htmlFilter(html))
        }
        function onLinesRemoved(count) {
            if (hist.visible) hist._linesRemoved(count)
        }
    }

    // If the box disappears (a page change lobby/waiting room – both hang off the
    // same translator), a symbol would otherwise stay on the line the mouse
    // passed over last.
    onVisibleChanged: { if (!visible) _clearHoverLine(); if (logModel || chatSource) _reload() }
    Component.onDestruction: _clearHoverLine()

    // ── The message history: ONE contiguous rich text document ──
    // Like the QTextBrowser of the widgets client (chattools.cpp) – instead of a
    // ListView with one TextEdit per line. The advantages: continuous mouse
    // selection over ALL messages (instead of an isolated selection per line)
    // and native, reliable link handling.
    Flickable {
        id: msgFlick
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: msgText.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        ScrollBar.vertical: hist.scrollBar
        // The bar's place at the right edge, fixed here: the attached layout
        // places it only while it is visible, a bar that starts hidden
        // (visible: size < 1) stayed at x = 0 above the text.
        Binding { target: hist.scrollBar; property: "x"; value: msgFlick.width - hist.scrollBar.width }
        Binding { target: hist.scrollBar; property: "y"; value: 0 }
        Binding { target: hist.scrollBar; property: "height"; value: msgFlick.height }
        // Dragging the scrollbar handle sets contentY directly and produces
        // NO movementStarted/Ended signals of the Flickable – which is why
        // it is attached to the same evaluation by hand here.
        Connections {
            target: hist.scrollBar
            function onPressedChanged() {
                hist.scrollBar.pressed ? msgFlick.userScrollStarted() : msgFlick.userScrollEnded()
            }
        }

        // Auto-scroll: it pauses when scrolling up, the position is kept on new
        // lines (the text is replaced completely → the view would
        // otherwise jump), after 15 s of inactivity it goes back to the end.
        property bool autoScroll: true
        property real savedContentY: 0
        Timer {
            id: autoScrollTimer
            interval: 15000
            onTriggered: { msgFlick.autoScroll = true; msgFlick.scrollToBottom() }
        }
        // While scrolling, the lines travel under the standing mouse cursor
        // – the translate symbol has to follow the new line.
        // Delayed, so that this does not run per frame during a flick.
        Timer {
            id: hoverRecheckTimer
            interval: 60
            onTriggered: if (msgHover.hovered)
                             hist._updateHoverLine(msgHover.point.position.x,
                                                   msgHover.point.position.y)
        }
        // Stick to the end. pinBottom() checks autoScroll itself, so that a
        // deferred (Qt.callLater) call does nothing if the user has
        // scrolled away meanwhile.
        function pinBottom() {
            if (autoScroll) contentY = Math.max(0, contentHeight - height)
        }
        // An external jump to the end = "follow along again": first switch autoScroll on,
        // then pin.
        function scrollToBottom() { autoScroll = true; autoScrollTimer.stop(); pinBottom() }
        function restoreScroll() {
            contentY = Math.min(savedContentY, Math.max(0, contentHeight - height))
        }
        // With auto-scroll, pull to the end TWICE: immediately (contentHeight is
        // already the new value in the change handler) AND once via Qt.callLater.
        // The reason: QQuickTextEdit only updates its implicitHeight in the
        // polish phase and QQuickFlickable updates its INTERNAL
        // scroll limit (max. contentY) only there as well. Depending on the
        // order, the immediate setting is clamped downwards by the limit that is still
        // old – then the callLater applies AFTER the polish to the final
        // limit. One of the two passes always lands correctly; setting
        // it twice to the same final value has no consequence.
        // That was the bug: with a pure Qt.callLater the line typed last stayed
        // below the visible area until the next message.
        function followBottom() {
            // Do not touch anything at all during a running user gesture.
            if (!hist.autoScroll || moving || hist.scrollBar.pressed)
                return
            if (autoScroll) { pinBottom(); Qt.callLater(pinBottom) }
            // Paused: keep the remembered position while the text is replaced
            // completely.
            else restoreScroll()
        }
        // Hang off contentHeight: it fires on EVERY height change – a new line,
        // rich text lines wrapping asynchronously and a complete replacement of the text.
        onContentHeightChanged: followBottom()
        // A resize (e.g. a changed number of players) – treat it the same way.
        onHeightChanged: followBottom()

        // ── Derive the auto-scroll state ONLY from real user gestures ─────
        // This used to hang off onContentYChanged (filtered via `moving`).
        // That was the second source of errors: `moving` also applies to the
        // position correction that the Flickable performs itself on EVERY
        // height change (fixupY after setContentHeight – e.g. when the
        // translate symbol makes a line wrap or the emoji
        // picker opens). Such an intermediate value inevitably does not lie
        // at the lower edge → autoScroll flipped to false although the
        // user had done nothing. After that restoreScroll() held the view
        // just above the end: the last line stayed cut off
        // until the 15 s timer or the next message caught it
        // again – and enlarging the box only "repaired" it
        // when savedContentY slipped above the new lower limit in the process.
        // Now: a gesture begins → pause, the gesture has come to REST →
        // decide once, cleanly.
        function userScrollStarted() {
            autoScroll = false
            autoScrollTimer.stop()
        }
        function userScrollEnded() {
            savedContentY = contentY
            // Check with a tolerance instead of an exact atYEnd: close to the end is enough
            // (subpixels/rich text lines growing asynchronously), so that the
            // auto-scroll reliably kicks in again at the lower edge.
            autoScroll = contentY >= contentHeight - height - hist.endTolerance
            if (autoScroll) { autoScrollTimer.stop(); pinBottom() }
            else if (hist.returnToEnd && hist.autoScroll) autoScrollTimer.restart()
        }
        onMovementStarted: userScrollStarted()
        onMovementEnded: userScrollEnded()

        // While scrolling, the lines travel under the standing mouse cursor
        // – independently of who scrolled.
        onContentYChanged: if (hist.chatTranslator) hoverRecheckTimer.restart()

        // A read-only TextEdit holds the whole history as ONE HTML document.
        // The individual chat lines are already finished rich text, each a
        // paragraph of its own (linedocument.js).
        TextEdit {
            id: msgText
            // A fixed free space for the scrollbar – NOT depending on whether
            // it is currently needed. Otherwise the text width would hang off
            // msgFlick.contentHeight, that off msgText.implicitHeight and
            // that in turn (QQuickTextEdit recomputes immediately in
            // geometryChange) off the text width: a real, synchronous binding
            // cycle. QML aborts the re-entrant evaluation in that case, and
            // depending on the entry point contentHeight stays at the OLD
            // value while the document is already taller – the
            // scrollbar then stands at the end, the last line is cut off
            // nevertheless, and only the next message (or a
            // resize) recomputes. A constant gutter = a deterministic
            // wrap, as in the GameInfoPanel.
            width: msgFlick.width - hist.scrollGutter
            // Build the document ONLY while the box really is visible.
            // The same history hangs in several displays at the same time
            // (the lobby chat: LobbyPage compact + wide + GameWaitPage), and the
            // LobbyPage stays below the waiting room in the StackView. An
            // invisible TextEdit parses its rich text completely anew all the same
            // – so every chat line would have paid for two dead document rebuilds
            // whose cost grows with the length of the history.
            // `visible` is the EFFECTIVE visibility (an invisible
            // parent ⇒ false); when it is shown again the history is caught up
            // in one go (_reload), afterwards it follows line by line.
            Component.onCompleted: hist._reload()
            textFormat: TextEdit.RichText
            wrapMode: TextEdit.Wrap
            readOnly: true
            selectByMouse: true
            persistentSelection: true
            // The history must NEVER take the keyboard focus: every
            // press on the text (a selection, drag scrolling, a link/globe tap)
            // would otherwise take it away from the input field – the message
            // already typed would stay, but Enter would go nowhere.
            // The mouse selection keeps working without the focus (persistent
            // selection keeps it visible), the input field intercepts Ctrl+C.
            activeFocusOnPress: false
            // IMPORTANT: do NOT open links via onLinkActivated. The TextEdit
            // lies in a Flickable whose childMouseEventFilter intercepts the press
            // (flick detection) – which is why onLinkActivated never fires
            // (just as little as a MouseArea.onClicked). A TapHandler, by contrast,
            // takes part in the grab competition and detects the click reliably,
            // while a drag (a text selection) hands it back to the TextEdit.
            //
            // Hover/the cursor keep working natively (the Flickable only filters
            // mouse buttons, no hover events) → hoveredLink is set.
            HoverHandler {
                id: msgHover
                cursorShape: msgText.hoveredLink !== ""
                             ? Qt.PointingHandCursor : Qt.IBeamCursor
                // The translate symbol follows the mouse cursor from line to line.
                onPointChanged: hist._updateHoverLine(point.position.x,
                                                      point.position.y)
                // Hide it when leaving – but not while something is
                // selected: resetting the text would discard the selection
                // shortly before it is copied.
                onHoveredChanged: if (!hovered && msgText.selectedText.length === 0)
                                      hist._clearHoverLine()
            }
            // A left click: determine the link via the TAP POSITION (linkAt), NOT
            // via hoveredLink – the latter is cleared on the press (the press/selection
            // grab) and would already be "" in onTapped.
            TapHandler {
                id: linkTap
                acceptedButtons: Qt.LeftButton
                onTapped: {
                    const link = msgText.linkAt(linkTap.point.position.x,
                                                linkTap.point.position.y)
                    if (link === "") {
                        // Without a mouse (touch) there is no hover: a tap on
                        // the line brings out its translate symbol.
                        hist._updateHoverLine(linkTap.point.position.x,
                                              linkTap.point.position.y)
                        return
                    }
                    // The globe symbol is a pseudo link "pokerthtranslate:<id>".
                    // Do NOT open it externally, but have the line translated.
                    if (hover.handleLink(link)) {
                        // The tap on the symbol must not leave a text selection
                        // behind. callLater: clean up after the line has been re-rendered.
                        msgText.deselect()
                        Qt.callLater(msgText.deselect)
                    } else {
                        hist.linkActivated(link)
                    }
                }
            }
            // A right click: report the link under the cursor (for "open link" /
            // "copy link"); the translate pseudo link is no real link.
            TapHandler {
                id: ctxTap
                enabled: hist.contextMenuTap
                acceptedButtons: Qt.RightButton
                // Qt ignores acceptedButtons for finger touches: without the
                // device filter every tap on a touchscreen opens the menu.
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onTapped: {
                    const l = msgText.linkAt(ctxTap.point.position.x,
                                             ctxTap.point.position.y)
                    hist.contextMenuRequested(l.indexOf("pokerthtranslate:") === 0 ? "" : l)
                }
            }
        }
    }
}
