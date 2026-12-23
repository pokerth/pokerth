import QtQuick
import QtQuick.Controls.Fusion

import "qrc:/components/externallink.js" as ExtLink

// The right-click edit menu of QLineEdit / QTextBrowser (Fusion QMenu) for a
// classic text control: cut / copy / paste / select all, plus open / copy
// link over a link of a read-only display. The texts are the modern chat's
// (context ChatBox), so they are translated once.
//
// Put it into the text control:   WTextMenuArea { target: myField }
//
// It takes the right press itself: Qt then sends no context menu event, so
// newer Qt versions (6.9+) do not open their own menu of TextField/TextArea
// on top of this one - the same menu with every Qt version. Left button,
// hover and touch pass through to the control.
MouseArea {
    id: area
    // the TextInput / TextEdit based control
    required property Item target
    readonly property bool editable: !!target && !target.readOnly
    property string link: ""

    // false: a display with its own right-click handling (ChatHistory:
    // contextMenuRequested) calls popupFor(link); the area then covers
    // nothing, so it neither takes presses nor hides the link cursor of the
    // display's HoverHandler
    property bool takesPress: true
    function popupFor(l) {
        // the chat's translate symbol is a pseudo link, no real one
        link = (l && l.indexOf("pokerthtranslate:") !== 0) ? l : ""
        menu.popup()
    }

    anchors.fill: takesPress ? parent : undefined
    enabled: takesPress
    acceptedButtons: Qt.RightButton
    cursorShape: Qt.IBeamCursor
    onPressed: (mouse) => {
        // a read-only display must not take the focus from a chat input
        if (editable) target.forceActiveFocus()
        popupFor(target.linkAt ? target.linkAt(mouse.x, mouse.y) : "")
    }

    // QML has no clipboard API: an invisible TextEdit copies the link
    TextEdit { id: clip; visible: false }

    component Entry: MenuItem {
        height: visible ? implicitHeight : 0
    }
    Menu {
        id: menu
        Entry {
            text: qsTranslate("ChatBox", "Open link")
            visible: area.link !== ""
            onTriggered: ExtLink.open(area.link)
        }
        Entry {
            text: qsTranslate("ChatBox", "Copy link")
            visible: area.link !== ""
            onTriggered: { clip.text = area.link; clip.selectAll(); clip.copy(); clip.text = "" }
        }
        MenuSeparator { visible: area.link !== ""; height: visible ? implicitHeight : 0 }
        Entry {
            text: qsTranslate("ChatBox", "Cut")
            visible: area.editable
            enabled: area.target.selectedText.length > 0
            onTriggered: area.target.cut()
        }
        Entry {
            text: qsTranslate("ChatBox", "Copy")
            enabled: area.target.selectedText.length > 0
            onTriggered: area.target.copy()
        }
        Entry {
            text: qsTranslate("ChatBox", "Paste")
            visible: area.editable
            enabled: area.target.canPaste
            onTriggered: area.target.paste()
        }
        MenuSeparator {}
        Entry {
            text: qsTranslate("ChatBox", "Select all")
            enabled: area.target.length > 0
            onTriggered: area.target.selectAll()
        }
    }
}
