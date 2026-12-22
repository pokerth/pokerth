import QtQuick
import QtQuick.Controls.Fusion

// QLabel (plain text, vertically centred as in a layout cell). Rich text
// labels with links show the pointing hand over a link, as QLabel does.
Label {
    id: lbl
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    HoverHandler {
        enabled: lbl.textFormat !== Text.PlainText
        cursorShape: lbl.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
    }
}
