import QtQuick

// Bottom hint strip: [{btn: "A", text: "Play"}, ...]. Glyphs follow the
// last input used (see ButtonGlyph): controller, keyboard or TV remote.
// The mouse gets no hints.
Row {
    id: root
    property var hints: []
    // Hidden unless the app decided hints would help (see Main.qml); set for
    // hints that are the only prompt for an action (e.g. "Next episode").
    property bool always: false
    readonly property bool shown: !keyInjector.mouseActive && (always || app.hintsShown)
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 250 } }
    // While hidden (and faded out) there are no hint items to rebuild: the
    // hints of a page change on every step of a list.
    readonly property bool built: shown || opacity > 0
    // The pages anchor to the bar: it keeps its height (a glyph's) with no items.
    height: built ? implicitHeight : Theme.px(24)
    spacing: Theme.pad(22)

    Repeater {
        model: root.built ? root.hints : []
        Row {
            id: hint
            required property var modelData
            readonly property string hintText: modelData.text
            readonly property bool isHold: modelData.hold === true
            readonly property alias holdLabel: holdWord
            spacing: Theme.pad(8)
            Accessible.role: Accessible.StaticText
            Accessible.name: isHold ? qsTr("Hold") + " " + hintText : hintText
            // A hold entry: "Hold" before its button.
            Text {
                id: holdWord
                visible: hint.isHold
                text: qsTr("Hold")
                color: Theme.textFaint
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                anchors.verticalCenter: parent.verticalCenter
            }
            ButtonGlyph {
                btn: hint.modelData.btn
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: hint.hintText
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
