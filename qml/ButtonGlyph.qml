import QtQuick

// The control for an action, drawn the way the current input device labels
// it. `btn` names the action's gamepad button: "A", "B", "X", "Y", "☰",
// "LB", "RB", "LB/RB", "VIEW" (the View/Select button), "◀▶", "▲▼".
//   gamepad:  Steam Deck (A B X Y, L1 R1), Xbox (coloured A B X Y, LB RB),
//             PlayStation (✕ ○ □ △, L1 R1), Nintendo (labels swapped to
//             match their positions, L R)
//   keyboard: Enter, Esc, F2, F1, F10, PgUp, PgDn
//   remote:   OK, Back, the coloured keys, CH−/CH+
Rectangle {
    id: root
    property string btn
    property real size: Theme.px(24)

    readonly property string mode: keyInjector.inputMode
    readonly property string style: gamepad.style

    readonly property var keyboardNames: ({ "A": "Enter", "B": "Esc", "X": "F2", "Y": "F1", "☰": "F10", "VIEW": "F3",
                                            "LB": "PgUp", "RB": "PgDn", "LB/RB": "PgUp/PgDn", "◀▶": "← →", "▲▼": "↑ ↓" })
    readonly property var remoteNames: ({ "A": "OK", "B": "Back", "X": "●", "Y": "●", "☰": "●", "VIEW": "●",
                                          "LB": "CH−", "RB": "CH+", "LB/RB": "CH−/+", "◀▶": "◀ ▶", "▲▼": "▲ ▼" })
    readonly property var remoteColors: ({ "X": "#3FA34D", "Y": "#D9363E", "☰": "#2F6FD6", "VIEW": "#E8C030" })

    readonly property bool isMouse: btn === "click" || btn === "hold" || btn === "right"
    readonly property string label: {
        if (isMouse) return ({ "click": qsTr("Click"), "hold": qsTr("Hold click"), "right": qsTr("Right-click") })[btn]
        if (mode === "keyboard") return keyboardNames[btn] || btn
        if (mode === "remote") return remoteNames[btn] || btn
        switch (style) {
        case "playstation":
            return ({ "A": "✕", "B": "○", "X": "□", "Y": "△", "LB": "L1", "RB": "R1", "LB/RB": "L1/R1", "VIEW": "Create" })[btn] || btn
        case "nintendo":
            // Same positions, Nintendo's letters.
            return ({ "A": "B", "B": "A", "X": "Y", "Y": "X", "LB": "L", "RB": "R", "LB/RB": "L/R", "VIEW": "−" })[btn] || btn
        case "steamdeck":
            return ({ "LB": "L1", "RB": "R1", "LB/RB": "L1/R1", "VIEW": "View" })[btn] || btn
        }
        return btn === "VIEW" ? "View" : btn
    }
    readonly property color fill: {
        if (isMouse) return Theme.surfaceHi
        if (mode === "keyboard") return Qt.rgba(1, 1, 1, 0.85)   // a light key, like the Deck button, with dark ink
        if (mode === "remote") return remoteColors[btn] || Theme.surfaceHi
        switch (style) {
        case "playstation":
            return ({ "A": "#7DA7E8", "B": "#E8707A", "X": "#D88FCF", "Y": "#5FC4A8" })[btn] || Theme.surfaceHi
        case "xbox": case "generic":
            return ({ "A": "#5DBB4A", "B": "#E0473F", "X": "#3F7FE0", "Y": "#E8B730" })[btn] || Theme.surfaceHi
        }
        // Steam Deck and Nintendo: plain light buttons.
        return Qt.rgba(1, 1, 1, 0.85)
    }
    readonly property color ink: Qt.colorEqual(fill, Qt.rgba(1, 1, 1, 0.85)) ? "#14161A" : "white"

    width: Math.max(height, glyphText.implicitWidth + Theme.px(10))
    height: size
    radius: label.length > 1 ? Theme.shape.sm : height / 2
    color: fill

    // The letter's own ink is centred, on whole pixels: centring the text's box (advance and line height) left a letter
    // like A off centre.
    TextMetrics { id: ink; font: glyphText.font; text: root.label }
    Text {   // own font: sized to the key's shape, not a text role
        id: glyphText
        // A circle's letter leaves its odd half pixel on the right (chosen for the A); a key's label (Enter, F10) is
        // measured a little narrow at its left edge, so it rounds up, or it would sit a pixel left.
        readonly property real centred: root.width / 2 - (ink.tightBoundingRect.x + ink.tightBoundingRect.width / 2)
        x: root.label.length > 1 ? Math.ceil(centred) : Math.floor(centred)
        y: Math.round(root.height / 2 - (ink.tightBoundingRect.y + ink.tightBoundingRect.height / 2) - baselineOffset)
        text: root.label
        color: root.ink
        font.family: Theme.font
        font.pixelSize: root.size * 0.5
        font.weight: Font.Bold
    }
}
