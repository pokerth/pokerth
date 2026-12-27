import QtQuick
import QtQuick.Controls.Fusion

// QMenu: as wide as its longest entry (translations, player names), at least
// minimumWidth. (A Fusion Menu keeps its own width and cuts the texts.)
Menu {
    id: menu
    property int minimumWidth: 200
    width: {
        var w = minimumWidth
        for (var i = 0; i < count; ++i) {
            var it = itemAt(i)
            if (it) w = Math.max(w, it.implicitWidth)
        }
        return w + leftPadding + rightPadding
    }
    // an entry with its icon in the original colours
    component Entry: MenuItem { icon.color: "transparent" }

    // menuAction()->setVisible() of a sub menu
    function showSubMenu(sub, show) {
        var at = -1
        for (var i = 0; i < count; ++i) if (menuAt(i) === sub) at = i
        if (show && at < 0) addMenu(sub)
        else if (!show && at >= 0) takeMenu(at)
    }
}
