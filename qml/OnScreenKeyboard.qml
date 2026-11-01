import QtQuick

// D-pad friendly keyboard. Physical keyboards type directly as well, and
// so does Steam's own keyboard (STEAM + X, or the ⌨ key). Ctrl+V or the
// Paste key inserts the clipboard.
// Moving off an edge emits exitUp/exitDown/exitLeft/exitRight so the parent
// can move focus elsewhere.
FocusScope {
    id: kb
    property string text: ""
    property bool shift: false
    property string doneLabel: qsTr("Done")
    signal done()
    signal exitUp()
    signal exitDown()
    signal exitLeft()
    signal exitRight()

    property int row: 1
    property int col: 0
    // Set while the user types on a physical keyboard; Enter then submits.
    property bool typing: false

    readonly property var layout: [
        "1234567890".split(""),
        "qwertyuiop".split(""),
        "asdfghjkl'".split(""),
        "zxcvbnm,.-".split(""),
        ["⇧", "space", "⌫", "⌨", "paste", "clear", "done"],
    ]
    readonly property var specialWidths: ({ "⇧": 1, "space": 2.3, "⌫": 1.2, "⌨": 1, "paste": 1.3, "clear": 1.2, "done": 2 })
    readonly property real keySize: Theme.px(44)
    readonly property real gap: Theme.px(6)

    implicitWidth: 10 * keySize + 9 * gap
    implicitHeight: layout.length * keySize + (layout.length - 1) * gap

    function label(k) {
        if (k === "space") return qsTr("Space")
        if (k === "clear") return qsTr("Clear")
        if (k === "paste") return qsTr("Paste")
        if (k === "done") return doneLabel
        return shift && k.length === 1 ? k.toUpperCase() : k
    }
    function press(k) {
        if (k === "⇧") shift = !shift
        else if (k === "space") text += " "
        else if (k === "⌫") text = text.slice(0, -1)
        else if (k === "clear") text = ""
        else if (k === "paste") paste()
        else if (k === "⌨") Qt.openUrlExternally("steam://open/keyboard")
        else if (k === "done") done()
        else { text += shift ? k.toUpperCase() : k; shift = false }
    }
    // Clipboard text, read through a hidden text editor.
    function paste() {
        clip.text = ""
        clip.paste()
        var t = clip.text.replace(/[\r\n\t]+/g, " ").trim()
        if (t !== "") { text += t; typing = true }
    }
    TextEdit { id: clip; visible: false }

    // Column in the target row closest to the current key's centre.
    function nearestCol(fromRow, fromCol, toRow) {
        var x = keyCenter(fromRow, fromCol)
        var best = 0, bestD = 1e9
        for (var c = 0; c < layout[toRow].length; ++c) {
            var d = Math.abs(keyCenter(toRow, c) - x)
            if (d < bestD) { bestD = d; best = c }
        }
        return best
    }
    function keyWidth(k) { return k.length === 1 && specialWidths[k] === undefined ? keySize : keySize * specialWidths[k] + gap * (specialWidths[k] - 1) }
    function keyCenter(r, c) {
        var x = 0
        for (var i = 0; i < c; ++i) x += keyWidth(layout[r][i]) + gap
        return x + keyWidth(layout[r][c]) / 2
    }

    Column {
        spacing: kb.gap
        Repeater {
            model: kb.layout.length
            Row {
                id: keyRow
                property int r: index
                spacing: kb.gap
                Repeater {
                    model: kb.layout[keyRow.r]
                    Rectangle {
                        readonly property bool cur: kb.activeFocus && kb.row === keyRow.r && kb.col === index
                        width: kb.keyWidth(modelData)
                        height: kb.keySize
                        radius: Theme.px(6)
                        color: cur ? Theme.text : (modelData === "done" ? Theme.accent : (modelData === "⇧" && kb.shift ? Theme.surfaceHi : Qt.rgba(1, 1, 1, 0.08)))
                        Icon {
                            visible: modelData === "⌨"
                            anchors.centerIn: parent
                            name: "keyboard"
                            size: Theme.px(22)
                            color: parent.cur ? Theme.bg : Theme.text
                        }
                        Text {
                            visible: modelData !== "⌨"
                            anchors.centerIn: parent
                            text: kb.label(modelData)
                            color: parent.cur ? Theme.bg : (modelData === "done" ? Theme.accentText : Theme.text)
                            font.family: Theme.font
                            font.pixelSize: modelData.length > 1 ? Theme.fontSmall : Theme.fontBody
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { kb.typing = false; kb.row = keyRow.r; kb.col = index; kb.forceActiveFocus(); kb.press(modelData) }
                        }
                    }
                }
            }
        }
    }

    Keys.onPressed: (e) => {
        if ((e.key === Qt.Key_V && (e.modifiers & Qt.ControlModifier))
            || (e.key === Qt.Key_Insert && (e.modifiers & Qt.ShiftModifier))) {
            paste(); e.accepted = true; return
        }
        if (e.key !== Qt.Key_Return && e.key !== Qt.Key_Enter && e.key !== Qt.Key_Backspace)
            typing = false
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter:
            if (typing) done(); else press(layout[row][col])
            break
        case Qt.Key_Left: if (col === 0) exitLeft(); else col--; break
        case Qt.Key_Right: if (col === layout[row].length - 1) exitRight(); else col++; break
        case Qt.Key_Up:
            if (row === 0) exitUp()
            else { col = nearestCol(row, col, row - 1); row-- }
            break
        case Qt.Key_Down:
            if (row === layout.length - 1) exitDown()
            else { col = nearestCol(row, col, row + 1); row++ }
            break
        case Qt.Key_Backspace: case Qt.Key_F2: text = text.slice(0, -1); break   // X deletes
        case Qt.Key_F1: text += " "; break                                          // Y types space
        case Qt.Key_Menu: case Qt.Key_F10: done(); break
        default:
            if (e.text.length === 1 && e.text >= " " && e.modifiers !== Qt.ControlModifier) {
                text += e.text
                typing = true
                e.accepted = true
                return
            }
            e.accepted = false
            return
        }
        e.accepted = true
    }
}
