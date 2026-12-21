import QtQuick
import QtQuick.Controls.Fusion

// QTextBrowser (Fusion): sunken frame on the base colour, rich text with the
// document margin of 4 px, a vertical scroll bar while the text overflows.
// autoScroll keeps the end in view when text is added (chat displays).
Rectangle {
    id: tb
    property string text
    property int textFormat: TextEdit.RichText
    property bool autoScroll: true
    signal linkActivated(string link)

    color: enabled ? palette.base : palette.window
    border.color: Qt.darker(palette.window, 1.3)
    clip: true

    // the vertical bar takes 14 px from the text width: decided after the
    // text has its height (a direct binding would loop: width ↔ height)
    property bool vbar: false
    function updateBar() { vbar = edit.implicitHeight > flick.height }

    function scrollToEnd() {
        flick.contentY = Math.max(0, flick.contentHeight - flick.height)
    }

    Flickable {
        id: flick
        x: 1; y: 1
        width: tb.width - 2; height: tb.height - 2
        contentWidth: width
        contentHeight: edit.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: WScrollBar { policy: tb.vbar ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        onHeightChanged: Qt.callLater(tb.updateBar)

        TextEdit {
            id: edit
            width: flick.width - (tb.vbar ? 14 : 0)
            onImplicitHeightChanged: Qt.callLater(tb.updateBar)
            padding: 4
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.Wrap
            textFormat: tb.textFormat
            text: tb.text
            font: tb.Window.window ? tb.Window.window.font : Qt.application.font
            color: tb.enabled ? tb.palette.text : tb.palette.disabled.text
            onLinkActivated: function(link) { tb.linkActivated(link) }
            HoverHandler { cursorShape: edit.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
        }
    }
    onTextChanged: if (autoScroll) Qt.callLater(scrollToEnd)
}
