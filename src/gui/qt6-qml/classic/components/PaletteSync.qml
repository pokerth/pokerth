import QtQuick

// Writes the application palette (light/dark from the DarkMode setting, see
// DarkModeHelper) into a classic window: Quick Controls windows take their
// colours from the platform theme instead of QApplication::setPalette(), so
// "light" would stay dark on a dark desktop (and the other way round).
// Applied when the window is created and on every palette change.
QtObject {
    id: sync
    required property var window
    function apply() {
        if (!window) return
        var p = ClassicMode.palette
        for (var g in p)
            for (var role in p[g])
                window.palette[g][role] = p[g][role]
    }
    Component.onCompleted: apply()
    property Connections watcher: Connections {
        target: ClassicMode
        function onPaletteChanged() { sync.apply() }
    }
}
