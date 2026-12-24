import QtQuick
import QtQuick.Templates as T

// Geometry of a widget client form from Qt's own layouts (ClassicFormGeometry):
// every item of the window whose objectName is a widget of the .ui form gets
// that widget's rectangle, relative to its nearest named ancestor. So a classic
// window follows the widget client's layouts in every language, and when it
// is resized or a tab page changes.
//
//   FormLayout { form: "gameLobbyDialog"; window: dlg
//                collectState: function(st) { st["label_x"] = { text: ... } } }
//
// The state tells the form what the widget dialog changes at run time:
// { visible, text, items (combo box), currentIndex (tab/stack) } per widget;
// the current index of every tab widget is added automatically.
Item {
    id: fl
    visible: false
    property string form
    property var window
    property var collectState: null
    property bool layingOut: false
    // after every placement: for controls the .ui form does not know, which
    // the window then fits into the form's rectangles
    signal placed()
    // A window whose font grows with its size: fontFor(w, h) names the wanted
    // pixel size, minFontPx the one at the minimum window size. fontPx is the
    // size of the last layout (the window binds its font to it). Fixed sizes
    // of the form grow in proportion.
    property var fontFor: null
    property int minFontPx: 0
    property int fontPx: minFontPx

    function relayout(w, h) {
        if (!window) return
        var st = {}
        if (collectState) collectState(st)
        collectTabs(window.contentItem, st)
        function lay(px) {
            return ClassicMode.forms.layout(form, st, w || 0, h || 0, px, px > 0 ? px / minFontPx : 1)
        }
        var px = fontFor && w && h ? Math.max(minFontPx, fontFor(w, h)) : minFontPx
        var r = lay(px)
        if (!r.items) return
        // the minimum window size is the one of the smallest font, else a
        // large window could not be made small again; and the larger font
        // must not enlarge the window
        if (px > minFontPx) {
            var smallest = lay(minFontPx)
            while (px > minFontPx && (r.dialog.w > w || r.dialog.h > h))
                r = --px > minFontPx ? lay(px) : smallest
            r.dialog.minW = smallest.dialog.minW; r.dialog.minH = smallest.dialog.minH
        }
        fontPx = px
        layingOut = true
        window.minimumWidth = r.dialog.minW; window.minimumHeight = r.dialog.minH
        window.width = r.dialog.w; window.height = r.dialog.h
        place(window.contentItem, r.items, 0, 0)
        layingOut = false
        placed()
    }
    // later, for changes of content (texts, visibility) while shown
    function relayoutLater() { if (window && window.visible) timer.restart() }

    function collectTabs(item, st) {
        for (var i = 0; i < item.children.length; ++i) {
            var c = item.children[i]
            if (c.objectName && c.tabs !== undefined && c.currentIndex !== undefined)
                st[c.objectName] = Object.assign(st[c.objectName] || {}, { currentIndex: c.currentIndex })
            collectTabs(c, st)
        }
    }
    // Controls are leaves: their internals (Fusion's IconLabel names its text
    // "label") must not be taken for widgets of the form.
    function isLeaf(c) {
        return c instanceof T.AbstractButton || c instanceof T.ComboBox
            || c instanceof T.SpinBox || c instanceof T.Slider
            || c instanceof T.TextField || c instanceof T.TextArea
            || c instanceof T.ScrollBar || c instanceof T.Popup
    }
    // ox/oy: window position of the nearest named ancestor's origin
    function place(item, items, ox, oy) {
        for (var i = 0; i < item.children.length; ++i) {
            var c = item.children[i], g = c.objectName ? items[c.objectName] : undefined
            if (g) {
                c.x = g.x - ox; c.y = g.y - oy; c.width = g.w; c.height = g.h
                if (!isLeaf(c)) place(c, items, g.x, g.y)
            } else if (!isLeaf(c)) {
                // a Flickable's content item moves with the scroll position:
                // its content is placed in content coordinates (WScrollArea)
                var scrolled = item.contentItem === c && item.contentY !== undefined
                place(c, items, ox + (scrolled ? 0 : c.x), oy + (scrolled ? 0 : c.y))
            }
        }
    }

    // resizing follows the layouts (the widget dialogs are resizable)
    Timer { id: timer; interval: 50; onTriggered: fl.relayout(fl.window.width, fl.window.height) }
    Connections {
        target: fl.window
        function onWidthChanged() { if (!fl.layingOut) fl.relayoutLater() }
        function onHeightChanged() { if (!fl.layingOut) fl.relayoutLater() }
    }
    // a tab widget's minimum size follows its current page (QStackedLayout)
    function watchTabs(item) {
        for (var i = 0; i < item.children.length; ++i) {
            var c = item.children[i]
            if (c.objectName && c.tabs !== undefined && c.currentIndexChanged !== undefined)
                c.currentIndexChanged.connect(fl.relayoutLater)
            watchTabs(c)
        }
    }
    Component.onCompleted: if (window) watchTabs(window.contentItem)
}
