import QtQuick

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
        if (mode === "keyboard") return Qt.rgba(1, 1, 1, 0.85)
        if (mode === "remote") return remoteColors[btn] || Theme.surfaceHi
        switch (style) {
        case "playstation":
            return ({ "A": "#7DA7E8", "B": "#E8707A", "X": "#D88FCF", "Y": "#5FC4A8" })[btn] || Theme.surfaceHi
        case "xbox": case "generic":
            return ({ "A": "#5DBB4A", "B": "#E0473F", "X": "#3F7FE0", "Y": "#E8B730" })[btn] || Theme.surfaceHi
        }
        return Qt.rgba(1, 1, 1, 0.85)
    }
    readonly property color ink: Qt.colorEqual(fill, Qt.rgba(1, 1, 1, 0.85)) ? "#14161A" : "white"

    width: Math.max(height, glyphText.implicitWidth + Theme.px(10))
    height: size
    radius: label.length > 1 ? Theme.shape.sm : height / 2
    color: fill

    // By the letter's own ink: centring the text's box left an A off centre.
    TextMetrics { id: ink; font: glyphText.font; text: root.label }
    // A word by its capitals, or the tail of a g pushes it up.
    readonly property bool isWord: label.toLowerCase() !== label.toUpperCase()
    TextMetrics { id: rise; font: glyphText.font; text: root.isWord ? "H" : root.label }
    Text {   // own font: sized to the key's shape, not a text role
        id: glyphText
        // A circle's odd half pixel goes right (chosen for the A). A label is measured a little narrow at its left,
        // so it rounds up.
        readonly property real centred: root.width / 2 - (ink.tightBoundingRect.x + ink.tightBoundingRect.width / 2)
        x: root.label.length > 1 ? Math.ceil(centred) : Math.floor(centred)
        y: Math.round(root.height / 2 - (rise.tightBoundingRect.y + rise.tightBoundingRect.height / 2) - baselineOffset)
        text: root.label
        color: root.ink
        font.family: Theme.font
        font.pixelSize: root.size * 0.5
        font.weight: Font.Bold
    }
}
