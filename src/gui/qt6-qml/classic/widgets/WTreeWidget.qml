import QtQuick
import QtQuick.Controls.Fusion

// QTreeWidget as a flat list with header (Fusion): rows of columns,
// optional icon in column 0 and 2, one current row.
// rows: [{ cols: ["a", "b"], icon0: url, icon2: url, tip: "" }, ...]
Rectangle {
    id: tv
    property var headers: []
    property var columnWidths: []
    property var rows: []
    property int currentRow: -1
    property int sortColumn: 0
    property bool sortIndicator: true
    property bool sortAscending: true
    signal activated(int row)
    color: enabled ? palette.base : palette.window
    border.color: Qt.darker(palette.window, 1.3)
    clip: true

    // QTreeWidget::resizeColumnToContents() for every column when the rows
    // change: the widest of header section and cells (icon 16 + 4, margins 3)
    property bool resizeToContents: false
    FontMetrics { id: tfm; font: tv.Window.window ? tv.Window.window.font : Qt.application.font }
    function fitColumns() {
        var w = []
        for (var c = 0; c < headers.length; ++c) {
            var m = Math.ceil(tfm.advanceWidth(headers[c])) + 6 + (sortIndicator && c === sortColumn ? 15 : 0)
            for (var r = 0; r < rows.length; ++r) {
                var cell = ((rows[r].cols || [])[c] || "")
                var ic = (c === 0 && rows[r].icon0) || (c === 2 && rows[r].icon2)
                m = Math.max(m, Math.ceil(tfm.advanceWidth(cell)) + 6 + (ic ? 20 : 0))
            }
            w.push(m)
        }
        columnWidths = w
    }
    onRowsChanged: if (resizeToContents) fitColumns()
    onCurrentRowChanged: if (currentRow >= 0) view.positionViewAtIndex(currentRow, ListView.Contain)
    onHeadersChanged: if (resizeToContents) fitColumns()

    readonly property int headerHeight: 18
    readonly property int rowHeight: 18

    function colX(i) { var x = 0; for (var k = 0; k < i; ++k) x += (columnWidths[k] || 100); return x }

    readonly property int totalWidth: colX(headers.length)
    Row {
        id: header
        x: 1 - view.contentX; y: 1
        Repeater {
            model: tv.headers
            Rectangle {
                width: index === tv.headers.length - 1 ? Math.max(tv.columnWidths[index] || 100, tv.width - 2 - tv.colX(index))
                                                       : (tv.columnWidths[index] || 100)
                height: tv.headerHeight
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.lighter(tv.palette.button, 1.05) }
                    GradientStop { position: 1; color: Qt.darker(tv.palette.button, 1.02) }
                }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.darker(tv.palette.window, 1.2) }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.darker(tv.palette.window, 1.2) }
                Text {
                    x: 3; anchors.verticalCenter: parent.verticalCenter
                    text: modelData
                    font: tv.Window.window ? tv.Window.window.font : Qt.application.font
                    color: tv.enabled ? tv.palette.buttonText : tv.palette.disabled.buttonText
                    width: parent.width - 6; elide: Text.ElideRight
                }
                Canvas {   // sort indicator
                    visible: tv.sortIndicator && index === tv.sortColumn
                    width: 9; height: 5
                    anchors.right: parent.right; anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    onPaint: { var c = getContext("2d"); c.reset(); c.fillStyle = tv.enabled ? "#505050" : "#b0b0b0"
                               c.beginPath(); if (tv.sortAscending) { c.moveTo(0, 0); c.lineTo(9, 0); c.lineTo(4.5, 5) }
                               else { c.moveTo(0, 5); c.lineTo(9, 5); c.lineTo(4.5, 0) } c.closePath(); c.fill() }
                }
            }
        }
    }
    ListView {
        id: view
        x: 1; y: 1 + tv.headerHeight
        width: tv.width - 2; height: tv.height - 2 - tv.headerHeight
        clip: true
        model: tv.rows
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.AutoFlickIfNeeded
        contentWidth: Math.max(width, tv.totalWidth)
        // QAbstractScrollArea: a scroll bar stays visible while the content overflows
        ScrollBar.vertical: ScrollBar { policy: view.contentHeight > view.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        ScrollBar.horizontal: ScrollBar { policy: view.contentWidth > view.width ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        delegate: Rectangle {
            id: rowItem
            required property int index
            required property var modelData
            width: view.contentWidth; height: tv.rowHeight
            readonly property bool sel: index === tv.currentRow
            color: sel ? (tv.enabled ? tv.palette.highlight : Qt.darker(tv.palette.window, 1.25)) : "transparent"
            Repeater {
                model: tv.headers.length
                Item {
                    x: tv.colX(index); width: tv.columnWidths[index] || 100; height: rowItem.height
                    readonly property url ic: index === 0 ? (rowItem.modelData.icon0 || "") : index === 2 ? (rowItem.modelData.icon2 || "") : ""
                    Image { id: icon; x: 3; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16
                            sourceSize.width: 16; sourceSize.height: 16
                            source: parent.ic; visible: parent.ic != ""; opacity: tv.enabled ? 1 : 0.4 }
                    Text {
                        x: icon.visible ? 23 : 3
                        anchors.verticalCenter: parent.verticalCenter
                        text: (rowItem.modelData.cols || [])[index] || ""
                        font: tv.Window.window ? tv.Window.window.font : Qt.application.font
                        color: rowItem.sel ? tv.palette.highlightedText : (tv.enabled ? tv.palette.text : tv.palette.disabled.text)
                    }
                }
            }
            MouseArea { anchors.fill: parent; onClicked: { tv.currentRow = rowItem.index; tv.activated(rowItem.index) } }
        }
    }
}
