import QtQuick

// Bottom hint strip: [{btn: "A", text: "Play"}, ...]. Glyphs follow the
// connected controller (Xbox / PlayStation labels), keys otherwise.
Row {
    id: root
    property var hints: []
    spacing: Theme.px(22)

    function glyph(btn) {
        var ps = gamepad.style === "playstation"
        var map = ps ? { "A": "✕", "B": "○", "X": "□", "Y": "△" } : {}
        return map[btn] || btn
    }
    function glyphColor(btn) {
        if (gamepad.style === "playstation")
            return { "A": "#7DA7E8", "B": "#E8707A", "X": "#D88FCF", "Y": "#5FC4A8" }[btn] || Theme.surfaceHi
        return { "A": "#5DBB4A", "B": "#E0473F", "X": "#3F7FE0", "Y": "#E8B730" }[btn] || Theme.surfaceHi
    }

    Repeater {
        model: root.hints
        Row {
            spacing: Theme.px(8)
            Rectangle {
                width: Math.max(height, glyphText.implicitWidth + Theme.px(10))
                height: Theme.px(24)
                radius: modelData.btn.length > 1 ? Theme.px(6) : height / 2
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
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSmall
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
