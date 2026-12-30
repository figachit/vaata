import QtQuick

Row {
    id: root
    property var hints: []
    property bool always: false
    property bool inDialog: false
    readonly property bool covered: !inDialog && Theme.modalsOpen > 0
    readonly property bool mouseMode: keyInjector.mouseActive
    // Between two tiles the pointer is over nothing: keep the last words, so they don't blink.
    property var lastMouseHints: []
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
    readonly property bool shown: covered ? false : mouseMode ? app.mouseHints.length > 0 && mouseReady : (always || app.hintsShown)
    opacity: shown ? 1 : 0
    Fade on opacity { duration: Theme.dur.fade }
    readonly property bool built: shown || opacity > 0
    // Always as tall as with items, so showing it moves nothing.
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
            Label {
                id: holdWord
                role: "caption"
                visible: hint.isHold
                text: qsTr("Hold")
                color: Theme.textSoft
                anchors.verticalCenter: parent.verticalCenter
            }
            ButtonGlyph {
                btn: hint.modelData.btn
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                role: "caption"
                text: hint.hintText
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
