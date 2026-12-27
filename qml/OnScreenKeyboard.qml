import QtQuick

FocusScope {
    id: kb
    property string text: ""
    property bool shift: false
    property int cursor: 0
    property bool editing: false
    property int selAnchor: -1
    readonly property bool hasSelection: selAnchor >= 0 && selAnchor !== cursor
    readonly property int selStart: hasSelection ? Math.min(selAnchor, cursor) : cursor
    readonly property int selEnd: hasSelection ? Math.max(selAnchor, cursor) : cursor
    readonly property string selectedText: text.slice(selStart, selEnd)
    onTextChanged: {
        if (!editing) { cursor = text.length; selAnchor = -1 }
    }

    function edit(newText, newCursor) {
        editing = true
        text = newText
        cursor = Math.max(0, Math.min(newText.length, newCursor))
        selAnchor = -1
        editing = false
    }
    function insert(str) { edit(text.slice(0, selStart) + str + text.slice(selEnd), selStart + str.length) }
    function backspace() {
        if (hasSelection) edit(text.slice(0, selStart) + text.slice(selEnd), selStart)
        else if (cursor > 0) edit(text.slice(0, cursor - 1) + text.slice(cursor), cursor - 1)
    }
    function deleteForward() {
        if (hasSelection) edit(text.slice(0, selStart) + text.slice(selEnd), selStart)
        else if (cursor < text.length) edit(text.slice(0, cursor) + text.slice(cursor + 1), cursor)
    }
    function deleteWord() {
        if (hasSelection) { backspace(); return }
        const before = text.slice(0, cursor).replace(/\s*\S+\s*$/, "")
        edit(before + text.slice(cursor), before.length)
    }
    function moveCursor(d) { selAnchor = -1; cursor = Math.max(0, Math.min(text.length, cursor + d)) }
    // Shift+arrow: the selection follows the caret.
    function extendSelection(d) {
        if (selAnchor < 0) selAnchor = cursor
        cursor = Math.max(0, Math.min(text.length, cursor + d))
    }
    function selectAll() { selAnchor = 0; cursor = text.length }
    function selectWordAt(i) {
        const p = Math.max(0, Math.min(text.length, i))
        if (text.length === 0) return
        const isSpace = function(c) { return /\s/.test(c) }
        const at = Math.min(p, text.length - 1)
        const blank = isSpace(text[at])
        let a = at, b = at + 1
        while (a > 0 && isSpace(text[a - 1]) === blank) --a
        while (b < text.length && isSpace(text[b]) === blank) ++b
        selAnchor = a
        cursor = b
    }
    function copySelection() {
        if (!hasSelection) return
        clip.text = selectedText
        clip.selectAll()
        clip.copy()
    }
    function cutSelection() { copySelection(); backspace() }
    // Up and down never wrap: pages use them to leave the keyboard.
    property bool wrapLeft: true
    property bool wrapRight: true
    signal done()
    signal exitUp()
    signal exitDown()
    signal exitLeft()
    signal exitRight()

    property int row: 1
    property int col: 0
    property bool typing: false

    // Hidden, it still takes the focus, so a real or Steam keyboard types into it.
    property bool shown: app.builtinKeyboard

    // Outside Steam there is no keyboard to open.
    property bool steamOpen: false
    function openSteamKeyboard() {
        if (!launchedFromSteam || steamOpen) return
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
    onActiveFocusChanged: if (!activeFocus) closeSteamKeyboard()
    Component.onDestruction: closeSteamKeyboard()

    // A to Z: about 18% fewer D-pad moves than QWERTY on English text.
    readonly property var actionKeys: canPaste ? ["⇧", "◀", "▶", ",", "space", ".", "paste", "⌫"] : ["⇧", "◀", "▶", ",", "space", ".", "⌫"]
    // Apart from the action row: a clipboard change rebuilds only that one.
    readonly property var charRows: [
        "1234567890".split(""),
        "abcdefg".split(""),
        "hijklmn".split(""),
        "opqrstu".split(""),
        "vwxyz'-".split(""),
    ]
    readonly property var layout: charRows.concat([actionKeys])
    readonly property var specialWeights: ({ "⇧": 1.2, "space": 3, "paste": 2, "⌫": 1.3 })
    readonly property real keySize: Theme.controlH
    readonly property real gap: Theme.px(6)

    implicitWidth: 10 * keySize + 9 * gap
    implicitHeight: shown ? layout.length * keySize + (layout.length - 1) * gap : 0

    function label(k) {
        if (k === "space") return qsTr("Space")
        if (k === "paste") return qsTr("Paste")
        return shift && k.length === 1 ? k.toUpperCase() : k
    }
    function iconOf(k) {
        return k === "⇧" ? (shift ? "shiftOn" : "shift") : k === "◀" ? "arrowLeft" : k === "▶" ? "arrowRight"
             : k === "⌫" ? "backspace" : k === "space" ? "space" : k === "paste" ? "paste" : ""
    }
    function press(k) {
        sounds.play("type")
        if (k === "⇧") shift = !shift
        else if (k === "space") insert(" ")
        else if (k === "⌫") backspace()
        else if (k === "◀") moveCursor(-1)
        else if (k === "▶") moveCursor(1)
        else if (k === "paste") paste()
        else { insert(shift ? k.toUpperCase() : k); shift = false }
    }
    // QML can read the clipboard only through a text editor.
    function paste() {
        clip.text = ""
        clip.paste()
        const t = clip.text.replace(/[\r\n\t]+/g, " ").trim()
        if (t !== "") { insert(t); typing = true }
    }
    readonly property bool canPaste: clip.canPaste
    TextEdit { id: clip; visible: false }

    function nearestCol(fromRow, fromCol, toRow) {
        let x = keyCenter(fromRow, fromCol)
        let best = 0, bestD = 1e9
        for (let c = 0; c < layout[toRow].length; ++c) {
            const d = Math.abs(keyCenter(toRow, c) - x)
            if (d < bestD) { bestD = d; best = c }
        }
        return best
    }
    function weight(k) { return specialWeights[k] || 1 }
    function keyWidth(r, k) {
        let keys = layout[r], total = 0
        for (let i = 0; i < keys.length; ++i) total += weight(keys[i])
        return (implicitWidth - (keys.length - 1) * gap) * weight(k) / total
    }
    function keyCenter(r, c) {
        let x = 0
        for (let i = 0; i < c; ++i) x += keyWidth(r, layout[r][i]) + gap
        return x + keyWidth(r, layout[r][c]) / 2
    }
    // On Space if its own key went.
    property string heldKey: ""
    onRowChanged: heldKey = layout[row] ? layout[row][col] || "" : ""
    onColChanged: heldKey = layout[row] ? layout[row][col] || "" : ""
    onLayoutChanged: {
        if (row !== layout.length - 1) return
        let i = layout[row].indexOf(heldKey)
        col = i >= 0 ? i : layout[row].indexOf("space")
    }

    Column {
        visible: kb.shown
        spacing: kb.gap
        Repeater {
            model: kb.charRows.length + 1
            Row {
                id: keyRow
                property int r: index
                spacing: kb.gap
                Repeater {
                    model: keyRow.r < kb.charRows.length ? kb.charRows[keyRow.r] : kb.actionKeys
                    KeyCap {
                        id: keyRect
                        width: kb.keyWidth(keyRow.r, modelData)
                        height: kb.keySize
                        cur: kb.shown && kb.activeFocus && kb.row === keyRow.r && kb.col === index
                        on: modelData === "⇧" && kb.shift
                        label: kb.label(modelData)
                        iconName: kb.iconOf(modelData)
                        showLabel: iconName === "" || modelData === "paste"
                        labelRole: modelData === "paste" ? "caption" : "body"
                        shortcut: ({ "⌫": "X", "space": "Y" })[modelData] || ""
                        onClicked: { kb.typing = false; kb.row = keyRow.r; kb.col = index; kb.forceActiveFocus(); kb.press(modelData) }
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
        // Shift alone is not typing, and must not end it.
        if (e.key === Qt.Key_Shift || e.key === Qt.Key_Control || e.key === Qt.Key_Alt || e.key === Qt.Key_Meta || e.key === Qt.Key_AltGr) {
            e.accepted = false
            return
        }
        if (e.key === Qt.Key_A && (e.modifiers & Qt.ControlModifier)) { selectAll(); typing = true; e.accepted = true; return }
        if ((e.key === Qt.Key_C || e.key === Qt.Key_X) && (e.modifiers & Qt.ControlModifier) && hasSelection) {
            if (e.key === Qt.Key_C) copySelection(); else cutSelection()
            e.accepted = true
            return
        }
        if (typing) {
            const extend = (e.modifiers & Qt.ShiftModifier) !== 0
            switch (e.key) {
            // So no one walks through the text to get there.
            case Qt.Key_Left:
                if (extend) extendSelection(-1)
                else if (!shown && cursor === 0) exitLeft()
                else moveCursor(-1)
                e.accepted = true; return
            case Qt.Key_Right:
                if (extend) extendSelection(1)
                else if (!shown && cursor === text.length) exitRight()
                else moveCursor(1)
                e.accepted = true; return
            case Qt.Key_Home:
                if (extend) { if (selAnchor < 0) selAnchor = cursor } else selAnchor = -1
                cursor = 0; e.accepted = true; return
            case Qt.Key_End:
                if (extend) { if (selAnchor < 0) selAnchor = cursor } else selAnchor = -1
                cursor = text.length; e.accepted = true; return
            case Qt.Key_Delete: deleteForward(); e.accepted = true; return
            }
        }
        if (e.key !== Qt.Key_Return && e.key !== Qt.Key_Enter && e.key !== Qt.Key_Backspace)
            typing = false
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter:
            if (e.isAutoRepeat) break   // a held A types the key once
            if (typing) done()
            else if (shown) press(layout[row][col])
            else openSteamKeyboard()
            break
        case Qt.Key_Left: if (!shown) exitLeft(); else if (col > 0) col--; else if (wrapLeft) col = layout[row].length - 1; else exitLeft(); break
        case Qt.Key_Right: if (!shown) exitRight(); else if (col < layout[row].length - 1) col++; else if (wrapRight) col = 0; else exitRight(); break
        case Qt.Key_Home: selAnchor = -1; cursor = 0; break
        case Qt.Key_End: selAnchor = -1; cursor = text.length; break
        case Qt.Key_Delete: deleteForward(); break
        case Qt.Key_Up:
            if (row === 0 || !shown) exitUp()
            else { col = nearestCol(row, col, row - 1); row-- }
            break
        case Qt.Key_Down:
            if (row === layout.length - 1 || !shown) exitDown()
            else { col = nearestCol(row, col, row + 1); row++ }
            break
        case Qt.Key_Backspace:
            if (e.modifiers & Qt.ControlModifier) deleteWord()
            else backspace()
            break
        case Qt.Key_F2: backspace(); break
        case Qt.Key_F1: insert(" "); break
        case Qt.Key_PageUp: deleteWord(); break
        case Qt.Key_PageDown: break                                                 // kept from the page behind (Settings' next section)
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
