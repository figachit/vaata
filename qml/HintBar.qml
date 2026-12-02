import QtQuick

// Bottom hint strip: [{btn: "A", text: "Play"}, ...]. Glyphs follow the
// last input used (see ButtonGlyph): controller, keyboard or TV remote.
// The mouse gets the bar only over an item with a hold action (app.mouseHints, set by HoldMouseArea).
Row {
    id: root
    property var hints: []
    // Hidden unless the app decided hints would help (see Main.qml); set for
    // hints that are the only prompt for an action (e.g. "Next episode").
    property bool always: false
    readonly property bool mouseMode: keyInjector.mouseActive
    // The mouse's words last seen. Between two tiles the pointer is over nothing for a moment and app.mouseHints is empty:
    // the bar fades and keeps its words, so the next item's replace them without a blink.
    property var lastMouseHints: []
    // The pointer has rested on an item long enough (Theme.mouseHintDelay) for the bar to show. It stays ready while the
    // pointer only crosses between items, and drops after Theme.mouseHintGrace over nothing.
    property bool mouseReady: false
    Component.onCompleted: lastMouseHints = app.mouseHints
    Connections {
        target: app
        function onMouseHintsChanged() {
            if (app.mouseHints.length > 0) {
                root.lastMouseHints = app.mouseHints
                mouseGrace.stop()
                if (!root.mouseReady && !mouseRest.running) mouseRest.restart()
            } else {
                mouseRest.stop()
                if (root.mouseReady) mouseGrace.restart()
            }
        }
    }
    Timer { id: mouseRest; interval: Theme.mouseHintDelay; onTriggered: root.mouseReady = true }
    Timer { id: mouseGrace; interval: Theme.mouseHintGrace; onTriggered: root.mouseReady = false }
    readonly property bool shown: mouseMode ? app.mouseHints.length > 0 && mouseReady : (always || app.hintsShown)
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 250 } }
    // While hidden (and faded out) there are no hint items to rebuild: the
    // hints of a page change on every step of a list.
    readonly property bool built: shown || opacity > 0
    // The pages anchor to the bar, so it always has the height it has with items (a glyph's, or a line of text when the
    // Interface size makes that taller): showing or hiding it moves nothing.
    FontMetrics { id: lineMetrics; font.family: Theme.font; font.pixelSize: Theme.fontCaption }
    height: Math.max(Theme.px(24), Math.ceil(lineMetrics.height))
    spacing: Theme.pad(22)

    Repeater {
        model: root.built ? (root.mouseMode ? root.lastMouseHints : root.hints) : []
        Row {
            id: hint
            required property var modelData
            readonly property string hintText: modelData.text
            readonly property bool isHold: modelData.hold === true
            height: root.height
            readonly property alias holdLabel: holdWord
            spacing: Theme.pad(8)
            Accessible.role: Accessible.StaticText
            Accessible.name: ({ "click": qsTr("Click"), "hold": qsTr("Hold click"), "right": qsTr("Right-click") })[modelData.btn] ?
                             ({ "click": qsTr("Click"), "hold": qsTr("Hold click"), "right": qsTr("Right-click") })[modelData.btn] + " " + hintText
                             : isHold ? qsTr("Hold") + " " + hintText : hintText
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
