import QtQuick
import QtQuick.Controls.Fusion

// QTreeWidget/QTreeView as a flat list with header (Fusion): rows of columns,
// optional icons, one current row.
// rows: [{ cols: ["a", "b"], icons: [url, ...] (or icon0/icon2),
//          bg: color, fg: color, italic: bool, bold: bool, tip: "" }, ...]
Rectangle {
    id: tv
    property var headers: []
    property var columnWidths: []
    property var rows: []
    property int currentRow: -1
    property int sortColumn: 0
    property bool sortIndicator: true
    property bool sortAscending: true
    property bool headerVisible: true
    // the header sorts on click (QHeaderView sectionClicked); the owner sorts
    property bool sortOnHeaderClick: false
    signal activated(int row)
    signal doubleClicked(int row)
    signal headerClicked(int column)
    // right click on a row (x/y in the tree's coordinates)
    signal contextMenuRequested(int row, real x, real y)
    color: enabled ? palette.base : palette.window
    border.color: Qt.darker(palette.window, 1.3)
    clip: true

    // QTreeWidget::resizeColumnToContents() for every column when the rows
    // change: the widest of header section and cells (icon + 4, margins 3)
    property bool resizeToContents: false
    FontMetrics { id: tfm; font: tv.Window.window ? tv.Window.window.font : Qt.application.font }
    function fitColumns() {
        var w = []
        for (var c = 0; c < headers.length; ++c) {
            // QHeaderView::sectionSizeFromContents(): with the sort indicator
            // shown every section gets room for it (height + margin)
            var m = sortIndicator ? Math.round(tfm.boundingRect(headers[c]).width) + 30
                                  : Math.ceil(tfm.advanceWidth(headers[c])) + 6
            for (var r = 0; r < rows.length; ++r) {
                var cell = ((rows[r].cols || [])[c] || "")
                var ic = iconOf(rows[r], c)
                m = Math.max(m, Math.ceil(tfm.advanceWidth(cell)) + 6 + (ic ? iconWidth + 4 : 0))
            }
            w.push(m)
        }
        columnWidths = w
    }
    onRowsChanged: if (resizeToContents) fitColumns()
    // QAbstractItemView::scrollTo(): the current row is kept in view – also
    // when it was set while the list had no size yet (a dialog that is filled
    // before it is shown)
    // (the rows are of equal height; the room of the horizontal bar does not count)
    function ensureCurrentVisible() {
        if (currentRow < 0 || view.height <= 0) return
        var h = view.height - view.hbarHeight
        var top = view.originY + currentRow * rowHeight
        if (top < view.contentY) view.contentY = top
        else if (top + rowHeight > view.contentY + h) view.contentY = top + rowHeight - h
    }
    onCurrentRowChanged: {
        Qt.callLater(ensureCurrentVisible)
        selectOnly(currentRow)
    }

    // QAbstractItemView::ExtendedSelection: Ctrl+click adds or removes a row,
    // Shift+click selects up to it; a plain click or a new current row selects
    // only that one
    property bool extendedSelection: false
    property var selectedRows: []
    property int anchorRow: -1
    function selectOnly(row) {
        if (!extendedSelection) return
        anchorRow = row
        selectedRows = row >= 0 ? [row] : []
    }
    function clickSelect(row, modifiers) {
        if (!extendedSelection) return
        if (modifiers & Qt.ShiftModifier && anchorRow >= 0) {
            var l = []
            for (var i = Math.min(anchorRow, row); i <= Math.max(anchorRow, row); ++i) l.push(i)
            selectedRows = l
        } else if (modifiers & Qt.ControlModifier) {
            var at = selectedRows.indexOf(row)
            selectedRows = at < 0 ? selectedRows.concat([row]) : selectedRows.filter(function(r) { return r !== row })
            anchorRow = row
        } else {
            selectOnly(row)
        }
    }
    onHeadersChanged: if (resizeToContents) fitColumns()

    function iconOf(row, c) {
        if (row.icons) return row.icons[c] || ""
        return c === 0 ? (row.icon0 || "") : c === 2 ? (row.icon2 || "") : ""
    }
    property int headerRowHeight: 18
    readonly property int headerHeight: headerVisible ? headerRowHeight : 0
    // the room of a row's icon; a picture keeps its aspect ratio in it
    property int iconWidth: 16
    property int iconHeight: 16
    property int iconFillMode: Image.PreserveAspectFit
    // 18 with icons; QTreeWidget rows without a decoration are 14 px high
    property int rowHeight: 18
    // QTreeView root decoration (rootIsDecorated): the rows start further in
    property int indent: 0

    function colX(i) { var x = 0; for (var k = 0; k < i; ++k) x += (columnWidths[k] || 100); return x }

    readonly property int totalWidth: colX(headers.length)
    Row {
        id: header
        x: 1 - view.contentX; y: 1
        visible: tv.headerVisible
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
                MouseArea {
                    anchors.fill: parent
                    enabled: tv.sortOnHeaderClick
                    onClicked: tv.headerClicked(index)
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
        // QAbstractScrollArea: a scroll bar stays visible while the content
        // overflows and takes its room from the viewport
        readonly property int vbarWidth: contentHeight > height - (tv.totalWidth > width ? 14 : 0) ? 14 : 0
        readonly property int hbarHeight: tv.totalWidth > width - vbarWidth ? 14 : 0
        contentWidth: Math.max(width - vbarWidth, tv.totalWidth)
        // the horizontal bar lies over the last row: that room is no viewport
        bottomMargin: hbarHeight
        onHeightChanged: Qt.callLater(tv.ensureCurrentVisible)
        onCountChanged: Qt.callLater(tv.ensureCurrentVisible)
        ScrollBar.vertical: WScrollBar { policy: view.vbarWidth > 0 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        ScrollBar.horizontal: WScrollBar { policy: view.contentWidth > view.width - view.vbarWidth ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        delegate: Rectangle {
            id: rowItem
            required property int index
            required property var modelData
            // (ListView places its delegates at x 0: the indentation moves the
            // first cell's content; the row background spans the full width)
            width: view.contentWidth; height: tv.rowHeight
            readonly property bool sel: tv.extendedSelection ? tv.selectedRows.indexOf(index) >= 0 : index === tv.currentRow
            // QStandardItem::setToolTip()
            HoverHandler { id: rowHover; enabled: !!rowItem.modelData.tip }
            ToolTip.visible: rowHover.hovered && !!rowItem.modelData.tip
            ToolTip.text: rowItem.modelData.tip || ""
            ToolTip.delay: 500
            color: sel ? (tv.enabled ? tv.palette.highlight : tv.palette.disabled.highlight) : (modelData.bg || "transparent")
            // The text of a row: the palette's text on a selection or a row colour
            // as long as it stays readable there; otherwise black or white by
            // the colour as it shows on the base (translucent row colours such as
            // the lobby's green, the light grey inactive selection of some
            // platform palettes): readable in light and dark mode.
            readonly property color rowText: {
                var pref = sel ? (tv.enabled ? tv.palette.highlightedText : tv.palette.disabled.highlightedText)
                               : (tv.enabled ? tv.palette.text : tv.palette.disabled.text)
                if (!sel && !modelData.bg) return pref
                var c = Qt.color(color), b = tv.palette.base, a = c.a
                function lin(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
                function lum(r, g, bl) { return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(bl) }
                var L = lum(c.r * a + b.r * (1 - a), c.g * a + b.g * (1 - a), c.b * a + b.b * (1 - a))
                var P = lum(pref.r, pref.g, pref.b)
                var cr = (Math.max(L, P) + 0.05) / (Math.min(L, P) + 0.05)
                // 3:1 keeps the platform's usual white on the selection blue
                // (Fusion: 3.95:1); a disabled text may stay dimmer
                if (cr >= (tv.enabled ? 3.0 : 2.5)) return pref
                // the WCAG contrast of black (L+0.05)/0.05 against white 1.05/(L+0.05)
                return (L + 0.05) * (L + 0.05) > 0.0525 ? "black" : "white"
            }
            Repeater {
                model: tv.headers.length
                Item {
                    x: index === 0 ? tv.indent : tv.colX(index)
                    // stretchLastSection: the last column reaches the right edge
                    width: (index === tv.headers.length - 1 ? Math.max(tv.columnWidths[index] || 100, view.contentWidth - tv.colX(index))
                                                            : (tv.columnWidths[index] || 100)) - (index === 0 ? tv.indent : 0)
                    height: rowItem.height
                    readonly property url ic: tv.iconOf(rowItem.modelData, index)
                    Image { id: icon; x: 3; anchors.verticalCenter: parent.verticalCenter; width: tv.iconWidth; height: tv.iconHeight
                            sourceSize.width: tv.iconWidth; sourceSize.height: tv.iconHeight
                            fillMode: tv.iconFillMode
                            source: parent.ic; visible: parent.ic != ""; opacity: tv.enabled ? 1 : 0.4 }
                    Text {
                        x: icon.visible ? tv.iconWidth + 7 : 3
                        anchors.verticalCenter: parent.verticalCenter
                        text: (rowItem.modelData.cols || [])[index] || ""
                        font.family: (tv.Window.window ? tv.Window.window.font : Qt.application.font).family
                        font.pixelSize: (tv.Window.window ? tv.Window.window.font : Qt.application.font).pixelSize
                        font.italic: !!rowItem.modelData.italic
                        font.bold: !!rowItem.modelData.bold
                        width: parent.width - x - 3; elide: Text.ElideRight
                        color: !rowItem.sel && rowItem.modelData.fg ? rowItem.modelData.fg : rowItem.rowText
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: function(mouse) {
                    // (a new current row selects only itself: apply the click to the selection before)
                    var before = tv.selectedRows, anchor = tv.anchorRow
                    tv.currentRow = rowItem.index
                    tv.selectedRows = before; tv.anchorRow = anchor
                    tv.clickSelect(rowItem.index, mouse.modifiers)
                    tv.activated(rowItem.index)
                    if (mouse.button === Qt.RightButton) {
                        var p = mapToItem(tv, mouse.x, mouse.y)
                        tv.contextMenuRequested(rowItem.index, p.x, p.y)
                    }
                }
                onDoubleClicked: tv.doubleClicked(rowItem.index)
            }
        }
    }
}
