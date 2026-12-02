import QtQuick

// D-pad keyboard. Physical and Steam keyboards type directly too. Ctrl+V inserts the clipboard (Paste and Clear are buttons in EntryField). Editing happens at `cursor` (moved by ◀ ▶); EntryField draws the caret there. Moving off an edge emits exitUp, exitDown, exitLeft or exitRight so the parent can move focus.
FocusScope {
    id: kb
    property string text: ""
    property bool shift: false
    // Caret position. Text set from outside puts it at the end.
    property int cursor: 0
    property bool editing: false
    // A selection runs from selAnchor to the caret (-1: none). The mouse, Ctrl+A and Shift+arrows make one; typing,
    // Backspace, Delete and pasting act on it; moving the caret or setting the text from outside drops it.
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
    // Shift+arrow: the caret moves and the selection follows it.
    function extendSelection(d) {
        if (selAnchor < 0) selAnchor = cursor
        cursor = Math.max(0, Math.min(text.length, cursor + d))
    }
    function selectAll() { selAnchor = 0; cursor = text.length }
    // The word around position i (or the blanks, when it is on those).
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
    // Copy and cut go through the same hidden editor as paste.
    function copySelection() {
        if (!hasSelection) return
        clip.text = selectedText
        clip.selectAll()
        clip.copy()
    }
    function cutSelection() { copySelection(); backspace() }
    // ◀ on a row's first key goes to its last, and ▶ on its last goes to its first. A page that takes ◀ or ▶ off the edge itself (exitLeft, exitRight) turns that side off. Up and down never wrap: rows differ in length, and the pages use them to leave the keyboard.
    property bool wrapLeft: true
    property bool wrapRight: true
    // ☰ (or Enter after typing on a physical keyboard) is the page's main action: the pages decide what it does. There is no key for it.
    signal done()
    signal exitUp()
    signal exitDown()
    signal exitLeft()
    signal exitRight()

    property int row: 1
    property int col: 0
    // Set while the user types on a physical keyboard; Enter then submits.
    property bool typing: false

    // The keys show only when the built-in keyboard is on (a button in the text field turns it on). Hidden, this item still takes the focus as the field, so a real or Steam keyboard types into it.
    property bool shown: app.builtinKeyboard

    // Steam's keyboard, opened through a steam:// link when A is pressed on the field. It closes when focus leaves. Outside Steam there is no keyboard to open, so A does nothing.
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

    // A to Z in order, seven to a row. With a D-pad that is fewer moves per letter than QWERTY (about 18% fewer on English text) and no hunting for a key. Digits on top as a row of ten; comma and period either side of Space, as on a phone. Paste is a key only while the clipboard has text.
    readonly property var actionKeys: canPaste ? ["⇧", "◀", "▶", ",", "space", ".", "paste", "⌫"] : ["⇧", "◀", "▶", ",", "space", ".", "⌫"]
    // The character rows never change; kept apart from the action row, so a clipboard change (Paste comes and goes) rebuilds that row's keys only.
    readonly property var charRows: [
        "1234567890".split(""),
        "abcdefg".split(""),
        "hijklmn".split(""),
        "opqrstu".split(""),
        "vwxyz'-".split(""),
    ]
    readonly property var layout: charRows.concat([actionKeys])
    // Share of a row's width: equal, except in the typing row.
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
    // The icon on a key; letters, digits, comma and period are text.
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
    // Clipboard text, read through a hidden text editor.
    function paste() {
        clip.text = ""
        clip.paste()
        const t = clip.text.replace(/[\r\n\t]+/g, " ").trim()
        if (t !== "") { insert(t); typing = true }
    }
    // Whether the clipboard holds text to paste (Qt follows clipboard changes).
    readonly property bool canPaste: clip.canPaste
    TextEdit { id: clip; visible: false }

    // Column in the target row closest to the current key's centre.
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
    // Width of the key in the row, so every row fills the keyboard's width.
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
    // When Paste comes or goes in the typing row, the focus stays on the same key (on Space if its own key went).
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
                    Rectangle {
                        id: keyRect
                        readonly property bool cur: kb.shown && kb.activeFocus && kb.row === keyRow.r && kb.col === index
                        width: kb.keyWidth(keyRow.r, modelData)
                        height: kb.keySize
                        radius: Theme.px(6)
                        color: cur ? Theme.text : (modelData === "⇧" && kb.shift ? Theme.surfaceHi : Theme.fillSubtle)
                        // Dips under the finger, so a tap registers before the key types.
                        scale: keyMouse.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.move(100); easing.type: Easing.OutCubic } }
                        // Controller shortcut (X deletes, Y types a space), in the corner like Steam's keyboard. Loaded only on the keys that have one.
                        Loader {
                            id: keyGlyph
                            readonly property string shortcut: ({ "⌫": "X", "space": "Y" })[modelData] || ""
                            active: shortcut !== ""
                            visible: active && app.hintsShown && !keyInjector.mouseActive
                            anchors { top: parent.top; right: parent.right; margins: Theme.pad(4) }
                            z: 1
                            sourceComponent: ButtonGlyph { btn: keyGlyph.shortcut; size: Theme.px(15) }
                        }
                        Row {
                            // Leave room for the corner glyph on narrow keys.
                            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: keyGlyph.visible ? -Theme.px(4) : 0; verticalCenter: parent.verticalCenter }
                            spacing: Theme.pad(6)
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: kb.iconOf(modelData) !== ""
                                name: kb.iconOf(modelData)
                                size: Theme.px(22)
                                color: keyRect.cur ? Theme.bg : Theme.text
                            }
                            // Text keys; the Paste key has its name beside its icon.
                            CapText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: kb.iconOf(modelData) === "" || modelData === "paste"
                                text: kb.label(modelData)
                                color: keyRect.cur ? Theme.bg : Theme.text
                                font.family: Theme.font
                                font.pixelSize: modelData === "paste" ? Theme.fontCaption : Theme.fontBody
                                font.weight: Font.DemiBold
                            }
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
        // A modifier on its own is not typing (and must not end it: Shift comes before the arrow it extends the selection with).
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
            // Without the keys on screen, the caret at either end lets ◀ ▶ leave (to the keyboard button), so no one walks through the text to get there.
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
