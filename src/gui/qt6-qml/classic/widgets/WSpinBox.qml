import QtQuick
import QtQuick.Controls.Fusion

// QSpinBox (Fusion) with prefix/suffix, drawn as measured on the widget
// client: frame inset by 1 px vertically, outline window.darker(140),
// a 15 px button column with a vertical gradient and small arrows,
// the text left aligned at +5 px, a blue frame with focus.
SpinBox {
    id: sb
    property string prefix: ""
    property string suffix: ""
    editable: true
    leftPadding: 0
    rightPadding: 15
    topPadding: 1
    bottomPadding: 1
    textFromValue: function(value, locale) { return sb.prefix + value + sb.suffix }
    valueFromText: function(text, locale) {
        var t = text
        if (sb.prefix !== "" && t.indexOf(sb.prefix) === 0) t = t.substring(sb.prefix.length)
        if (sb.suffix !== "" && t.lastIndexOf(sb.suffix) === t.length - sb.suffix.length) t = t.substring(0, t.length - sb.suffix.length)
        return parseInt(t) || sb.from
    }
    validator: RegularExpressionValidator { regularExpression: /.*/ }

    readonly property color outline: Qt.darker(palette.window, 1.4)
    readonly property color focusOutline: Qt.darker(palette.highlight, 1.25)
    readonly property int mid: Math.floor(height / 2)

    background: Rectangle {
        y: 1
        width: sb.width
        height: sb.height - 2
        radius: 2
        color: sb.enabled ? sb.palette.base : sb.palette.window
        border.color: sb.activeFocus ? sb.focusOutline : sb.outline
        // inner top shadow of the text field
        Rectangle { x: 1; y: 1; width: parent.width - 16; height: 1
                    color: sb.activeFocus ? Qt.rgba(sb.palette.highlight.r, sb.palette.highlight.g, sb.palette.highlight.b, 0.15)
                                          : Qt.darker(sb.enabled ? sb.palette.base : sb.palette.window, 1.07) }
        // the button column
        Rectangle {
            x: parent.width - 15; y: 1
            width: 14; height: parent.height - 2
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(sb.palette.button, 1.06) }
                GradientStop { position: 1; color: sb.palette.button }
            }
            Rectangle { width: 1; height: parent.height; color: sb.outline }
        }
    }

    up.indicator: Item {
        x: sb.width - 15; y: 1
        width: 15; height: sb.mid - 1
        WSpinArrow { x: 3 + (12 - 8) / 2 + 1; y: sb.mid - 6 - 1; up: true
                     color: sb.palette.buttonText; opacity: sb.value < sb.to ? 1 : 0.4 }
    }
    down.indicator: Item {
        x: sb.width - 15; y: sb.mid
        width: 15; height: sb.height - sb.mid - 1
        WSpinArrow { x: 3 + (12 - 8) / 2 + 1; y: 3; up: false
                     color: sb.palette.buttonText; opacity: sb.value > sb.from ? 1 : 0.4 }
    }

    contentItem: TextInput {
        z: 2
        leftPadding: 5
        text: sb.displayText
        font: sb.font
        color: sb.enabled ? sb.palette.text : sb.palette.disabled.text
        selectionColor: sb.palette.highlight
        selectedTextColor: sb.palette.highlightedText
        horizontalAlignment: Qt.AlignLeft
        verticalAlignment: Qt.AlignVCenter
        readOnly: !sb.editable
        validator: sb.validator
        inputMethodHints: sb.inputMethodHints
        selectByMouse: true
        clip: true
    }
}
