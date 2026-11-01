import QtQuick

// Bottom hint strip: [{btn: "A", text: "Play"}, ...]. Glyphs follow the
// last input used: controller labels (Xbox / PlayStation) or keyboard keys.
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
    spacing: Theme.px(22)

    readonly property bool keyboard: keyInjector.inputMode === "keyboard"
    readonly property var keyNames: ({ "A": "Enter", "B": "Esc", "X": "F2", "Y": "F1", "☰": "F10",
                                       "LB/RB": "PgUp/PgDn", "LB": "PgUp", "◀▶": "← →", "▲▼": "↑ ↓" })
    readonly property var buttonKeys: ({ "A": Qt.Key_Return, "B": Qt.Key_Escape, "X": Qt.Key_F2, "Y": Qt.Key_F1,
                                         "☰": Qt.Key_Menu })

    function glyph(btn) {
        if (keyboard) return keyNames[btn] || btn
        var ps = gamepad.style === "playstation"
        var map = ps ? { "A": "✕", "B": "○", "X": "□", "Y": "△" } : {}
        return map[btn] || btn
    }
    function glyphColor(btn) {
        if (keyboard) return Theme.surfaceHi
        if (gamepad.style === "playstation")
            return { "A": "#7DA7E8", "B": "#E8707A", "X": "#D88FCF", "Y": "#5FC4A8" }[btn] || Theme.surfaceHi
        return { "A": "#5DBB4A", "B": "#E0473F", "X": "#3F7FE0", "Y": "#E8B730" }[btn] || Theme.surfaceHi
    }

    Repeater {
        model: root.hints
        Item {
            id: hint
            readonly property int key: modelData.key || root.buttonKeys[modelData.btn] || 0
            width: content.width
            height: content.height
            opacity: hintMouse.pressed ? 0.6 : 1

            Row {
                id: content
                spacing: Theme.px(8)
                Rectangle {
                    width: Math.max(height, glyphText.implicitWidth + Theme.px(10))
                    height: Theme.px(24)
                    radius: root.glyph(modelData.btn).length > 1 ? Theme.px(6) : height / 2
                    color: root.glyphColor(modelData.btn)
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        id: glyphText
                        anchors.centerIn: parent
                        text: root.glyph(modelData.btn)
                        color: "white"
                        font.pixelSize: Theme.px(12)
                        font.bold: true
                    }
                }
                Text {
                    text: modelData.text
                    color: hintMouse.containsMouse ? Theme.text : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSmall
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
