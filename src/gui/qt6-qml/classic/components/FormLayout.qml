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

    function relayout(w, h) {
        if (!window) return
        var st = {}
        if (collectState) collectState(st)
        collectTabs(window.contentItem, st)
        var r = ClassicMode.forms.layout(form, st, w || 0, h || 0)
        if (!r.items) return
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
