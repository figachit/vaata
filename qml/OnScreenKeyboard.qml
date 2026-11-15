import QtQuick

// D-pad keyboard. Physical and Steam keyboards type directly too. Ctrl+V or Paste inserts the clipboard. Editing happens at `cursor` (moved by ◀ ▶); show `displayText` to draw the caret. Moving off an edge emits exitUp, exitDown, exitLeft or exitRight so the parent can move focus.
FocusScope {
    id: kb
    property string text: ""
    property bool shift: false
    // Caret position. Text set from outside puts it at the end.
    property int cursor: 0
    property bool editing: false
    onTextChanged: if (!editing) cursor = text.length
    readonly property string displayText: text.slice(0, cursor) + "▏" + text.slice(cursor)
    function displayMasked() { return text.slice(0, cursor).replace(/./g, "•") + "▏" + text.slice(cursor).replace(/./g, "•") }

    function edit(newText, newCursor) {
        editing = true
        text = newText
        cursor = Math.max(0, Math.min(newText.length, newCursor))
        editing = false
    }
    function insert(str) { edit(text.slice(0, cursor) + str + text.slice(cursor), cursor + str.length) }
    function backspace() { if (cursor > 0) edit(text.slice(0, cursor - 1) + text.slice(cursor), cursor - 1) }
    function deleteForward() { if (cursor < text.length) edit(text.slice(0, cursor) + text.slice(cursor + 1), cursor) }
    function deleteWord() {
        var before = text.slice(0, cursor).replace(/\s*\S+\s*$/, "")
        edit(before + text.slice(cursor), before.length)
    }
    function moveCursor(d) { cursor = Math.max(0, Math.min(text.length, cursor + d)) }
    property string doneLabel: qsTr("Done")
    // ◀ on a row's first key goes to its last, and ▶ on its last goes to its first. A page that takes ◀ or ▶ off the edge itself (exitLeft, exitRight) turns that side off. Up and down never wrap: rows differ in length, and the pages use them to leave the keyboard.
    property bool wrapLeft: true
    property bool wrapRight: true
    signal done()
    signal exitUp()
    signal exitDown()
    signal exitLeft()
    signal exitRight()

    property int row: 1
    property int col: 0
    // Set while the user types on a physical keyboard; Enter then submits.
    property bool typing: false

    // Steam's keyboard, opened through a steam:// link. With the setting on it opens whenever this keyboard gets focus and closes when focus leaves.
    property bool steamOpen: false
    function openSteamKeyboard() {
        app.steamKeyboardShown(true)
        Qt.openUrlExternally("steam://open/keyboard")
        steamOpen = true
    }
    function closeSteamKeyboard() {
        if (!steamOpen) return
        Qt.openUrlExternally("steam://close/keyboard")
        steamOpen = false
        app.steamKeyboardShown(false)
    }
    onActiveFocusChanged: {
        if (activeFocus && settings.steamKeyboard && !steamOpen) openSteamKeyboard()
        else if (!activeFocus) closeSteamKeyboard()
    }
    Component.onDestruction: closeSteamKeyboard()

    readonly property var layout: [
        "1234567890".split(""),
        "qwertyuiop".split(""),
        "asdfghjkl'".split(""),
        "zxcvbnm,.-".split(""),
        ["⇧", "◀", "▶", "space", "⌫", "⌨", "paste", "clear", "done"],
    ]
    readonly property var specialWidths: ({ "⇧": 1, "◀": 0.8, "▶": 0.8, "space": 2, "⌫": 1, "⌨": 0.8, "paste": 1.2, "clear": 1, "done": 1.4 })
    readonly property real keySize: Theme.controlH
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
        sounds.play("type")
        if (k === "⇧") shift = !shift
        else if (k === "space") insert(" ")
        else if (k === "⌫") backspace()
        else if (k === "◀") moveCursor(-1)
        else if (k === "▶") moveCursor(1)
        else if (k === "clear") edit("", 0)
        else if (k === "paste") paste()
        else if (k === "⌨") steamOpen ? closeSteamKeyboard() : openSteamKeyboard()
        else if (k === "done") done()
        else { insert(shift ? k.toUpperCase() : k); shift = false }
    }
    // Clipboard text, read through a hidden text editor.
    function paste() {
        clip.text = ""
        clip.paste()
        var t = clip.text.replace(/[\r\n\t]+/g, " ").trim()
        if (t !== "") { insert(t); typing = true }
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
                        id: keyRect
                        readonly property bool cur: kb.activeFocus && kb.row === keyRow.r && kb.col === index
                        width: kb.keyWidth(modelData)
                        height: kb.keySize
                        radius: Theme.px(6)
                        color: cur ? Theme.text : (modelData === "done" ? Theme.accent : (modelData === "⇧" && kb.shift ? Theme.surfaceHi : Theme.fillSubtle))
                        // Dips under the finger, so a tap registers before the key types.
                        scale: keyMouse.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.move(100); easing.type: Easing.OutCubic } }
                        // Controller shortcut (X deletes, Y types a space, ☰ finishes), in the corner like Steam's keyboard. Loaded only on the keys that have one.
                        Loader {
                            id: keyGlyph
                            readonly property string shortcut: ({ "⌫": "X", "space": "Y", "done": "☰" })[modelData] || ""
                            active: shortcut !== ""
                            visible: active && app.hintsShown && !keyInjector.mouseActive
                            anchors { top: parent.top; right: parent.right; margins: Theme.pad(4) }
                            z: 1
                            sourceComponent: ButtonGlyph { btn: keyGlyph.shortcut; size: Theme.px(15) }
                        }
                        Loader {
                            active: modelData === "⌨"
                            anchors.centerIn: parent
                            sourceComponent: Icon {
                                name: "keyboard"
                                size: Theme.px(22)
                                color: keyRect.cur ? Theme.bg : Theme.text
                            }
                        }
                        Text {
                            visible: modelData !== "⌨"
                            anchors.centerIn: parent
                            // Leave room for the corner glyph on narrow keys.
                            anchors.horizontalCenterOffset: keyGlyph.visible ? -Theme.px(4) : 0
                            text: kb.label(modelData)
                            color: parent.cur ? Theme.bg : (modelData === "done" ? Theme.accentText : Theme.text)
                            font.family: Theme.font
                            font.pixelSize: modelData.length > 1 ? Theme.fontCaption : Theme.fontBody
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: keyMouse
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
        // While typing on a physical keyboard, arrows and Home/End move the caret.
        if (typing) {
            switch (e.key) {
            case Qt.Key_Left: moveCursor(-1); e.accepted = true; return
            case Qt.Key_Right: moveCursor(1); e.accepted = true; return
            case Qt.Key_Home: cursor = 0; e.accepted = true; return
            case Qt.Key_End: cursor = text.length; e.accepted = true; return
            case Qt.Key_Delete: deleteForward(); e.accepted = true; return
            }
        }
        if (e.key !== Qt.Key_Return && e.key !== Qt.Key_Enter && e.key !== Qt.Key_Backspace)
            typing = false
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter:
            if (e.isAutoRepeat) break   // a held A types the key once
            if (typing) done(); else press(layout[row][col])
            break
        case Qt.Key_Left: if (col > 0) col--; else if (wrapLeft) col = layout[row].length - 1; else exitLeft(); break
        case Qt.Key_Right: if (col < layout[row].length - 1) col++; else if (wrapRight) col = 0; else exitRight(); break
        case Qt.Key_Home: cursor = 0; break
        case Qt.Key_End: cursor = text.length; break
        case Qt.Key_Delete: deleteForward(); break
        case Qt.Key_Up:
            if (row === 0) exitUp()
            else { col = nearestCol(row, col, row - 1); row-- }
            break
        case Qt.Key_Down:
            if (row === layout.length - 1) exitDown()
            else { col = nearestCol(row, col, row + 1); row++ }
            break
        case Qt.Key_Backspace:
            if (e.modifiers & Qt.ControlModifier) deleteWord()
            else backspace()
            break
        case Qt.Key_F2: backspace(); break                                          // X deletes
        case Qt.Key_F1: insert(" "); break                                          // Y types space
        case Qt.Key_PageUp: deleteWord(); break                                     // LB deletes a word
        case Qt.Key_PageDown: break                                                 // RB: nothing, but kept from the page behind (Settings' next section)
        case Qt.Key_Menu: case Qt.Key_F10: done(); break
        default:
            if (e.text.length === 1 && e.text >= " " && e.modifiers !== Qt.ControlModifier) {
                insert(e.text)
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
