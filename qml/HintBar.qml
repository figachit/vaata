import QtQuick

// Bottom hint strip: [{btn: "A", text: "Play"}, ...]. Glyphs follow the
// last input used (see ButtonGlyph): controller, keyboard or TV remote.
// Hints are clickable: a click sends the same key as the button would
// (`key` in a hint overrides it; direction hints aren't clickable).
Row {
    id: root
    property var hints: []
    // Hidden unless the app decided hints would help (see Main.qml); set for
    // hints that are the only prompt for an action (e.g. "Next episode").
    property bool always: false
    readonly property bool shown: always || app.hintsShown
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 250 } }
    // While hidden (and faded out) there are no hint items to rebuild: the
    // hints of a page change on every step of a list.
    readonly property bool built: shown || opacity > 0
    // The pages anchor to the bar: it keeps its height (a glyph's) with no items.
    height: built ? implicitHeight : Theme.px(24)
    spacing: Theme.pad(22)

    readonly property var buttonKeys: ({ "A": Qt.Key_Return, "B": Qt.Key_Escape, "X": Qt.Key_F2, "Y": Qt.Key_F1,
                                         "☰": Qt.Key_Menu, "VIEW": Qt.Key_F3, "LB": Qt.Key_PageUp, "RB": Qt.Key_PageDown })

    Repeater {
        model: root.built ? root.hints : []
        Item {
            id: hint
            readonly property int key: modelData.key || root.buttonKeys[modelData.btn] || 0
            width: content.width
            height: content.height
            opacity: hintMouse.pressed ? 0.6 : 1

            Row {
                id: content
                spacing: Theme.pad(8)
                ButtonGlyph {
                    btn: modelData.btn
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: modelData.text
                    color: (hintMouse.containsMouse && app.hoverAt(hintMouse)) ? Theme.text : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            MouseArea {
                id: hintMouse
                enabled: hint.key !== 0 && root.shown
                anchors { fill: parent; margins: -Theme.px(8) }
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: keyInjector.tap(hint.key)
            }
        }
    }
}
