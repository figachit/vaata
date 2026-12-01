import QtQuick
import QtQuick.Templates as T

// Bottom hint strip: [{btn: "A", text: "Play"}, ...]. Glyphs follow the
// last input used (see ButtonGlyph): controller, keyboard or TV remote.
// Hints are buttons (Qt Quick Controls): a click sends the same key as the
// button would (`key` in a hint overrides it; direction hints aren't
// clickable). While the mouse is in use the bar shows, so an action that only
// has a key can be clicked.
Row {
    id: root
    property var hints: []
    // Hidden unless the app decided hints would help (see Main.qml); set for
    // hints that are the only prompt for an action (e.g. "Next episode").
    property bool always: false
    readonly property bool shown: always || app.hintsShown || keyInjector.mouseActive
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
        T.AbstractButton {
            id: hint
            required property var modelData
            readonly property int key: modelData.key || root.buttonKeys[modelData.btn] || 0
            readonly property string hintText: modelData.text
            readonly property bool hoverLook: hovered && app.hoverAt(hint)
            enabled: key !== 0 && root.shown
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            padding: 0
            // The templates have no size of their own.
            implicitWidth: contentItem.implicitWidth
            implicitHeight: contentItem.implicitHeight
            // A wider target than the glyph and the words.
            containmentMask: Item { x: -Theme.px(8); y: -Theme.px(8); width: hint.width + 2 * Theme.px(8); height: hint.height + 2 * Theme.px(8) }
            opacity: pressed ? 0.6 : 1
            Accessible.role: key !== 0 ? Accessible.Button : Accessible.StaticText
            Accessible.name: hintText
            onClicked: keyInjector.tap(hint.key)
            contentItem: Row {
                id: content
                spacing: Theme.pad(8)
                ButtonGlyph {
                    btn: hint.modelData.btn
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: hint.hintText
                    color: hint.hoverLook ? Theme.text : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            HoverHandler { enabled: hint.key !== 0; cursorShape: Qt.PointingHandCursor }
        }
    }
}
