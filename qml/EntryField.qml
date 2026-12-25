import QtQuick

// The text an OnScreenKeyboard holds. Left to right: the keyboard button (turns the built-in keyboard on or off), the text and Clear (once there is text). Focus stops in that order: `button` (the keyboard), the field (`board` itself: A opens Steam's keyboard, outside Steam nothing), Clear. While the keys show, the focused key is the cue, so the field is no stop and ▶ from the keyboard button goes straight to Clear. Pages route the ends: buttonLeft, buttonRight, buttonUp and buttonDown.
Item {
    id: field
    required property OnScreenKeyboard board
    property string placeholder
    property bool secret: false
    // The key was rejected: a red wash over the fill, on top of whatever state the field is in. The page clears it as soon
    // as the text changes (the rejection was about the old text).
    property bool invalid: false
    // What a screen reader calls the field when there is no placeholder to name it.
    property string accessibleName
    readonly property alias button: kbBtn

    // The state drawn, as Button's and Switch's: the gallery pins one with previewState ("rest", "hover", "focus",
    // "typing", "disabled"). "focus" is the field itself holding the focus (the keys hidden): it lifts a notch. "typing"
    // is the keys shown: the focused key is the cue, so the field stays at rest and only its caret blinks.
    property string previewState: ""
    readonly property bool hoverLook: hoverHandler.hovered && app.hoverAt(field)
    readonly property string look: previewState !== "" ? previewState : !enabled ? "disabled"
                                 : board.activeFocus && !board.shown ? "focus" : hoverLook ? "hover" : "rest"
    // The lift over the fill: half a notch under the pointer, a whole one when focused.
    readonly property real lift: look === "focus" ? 1 : look === "hover" ? 0.5 : 0
    readonly property real dim: look === "disabled" ? 0.38 : 1
    // One fill for every field, on any backdrop (an opaque colour, not a translucent wash that follows what is behind).
    readonly property color base: invalid ? Qt.tint(Theme.surfaceHi, Theme.checkedFill("rest", "danger")) : Theme.surfaceHi
    readonly property bool caretOn: enabled && (previewState !== "" ? (previewState === "focus" || previewState === "typing") : board.activeFocus)
    // Any of the buttons holds the focus (not the field).
    readonly property bool controlFocused: kbBtn.activeFocus || clearBtn.activeFocus
    // What a screen reader hears: an editable text, named by its placeholder, with its text (not a secret one).
    Accessible.role: Accessible.EditableText
    Accessible.name: placeholder || accessibleName
    Accessible.description: secret ? "" : board.text
    signal buttonLeft()
    signal buttonRight()
    signal buttonUp()
    signal buttonDown()

    height: Theme.controlH + Theme.pad(8)
    HoverHandler { id: hoverHandler }

    // The boundary before character `i` of the shown text, as an x in the field; and the one nearest an x in the text.
    TextMetrics { id: probe; font: shownText.font }
    function pointOfIndex(i) {
        probe.text = shownText.text.slice(0, i)
        return textArea.mapToItem(field, textArea.scrollX + textArea.inset + probe.advanceWidth, 0).x
    }
    function indexAtX(px) {
        const t = shownText.text
        let prev = 0
        for (let i = 1; i <= t.length; ++i) {
            probe.text = t.slice(0, i)
            const w = probe.advanceWidth
            if (px < (prev + w) / 2) return i - 1
            prev = w
        }
        return t.length
    }

    // First stop right of the field: Clear, else off the end.
    function focusActions() {
        if (clearBtn.wanted) clearBtn.forceActiveFocus()
        else buttonRight()
    }
    // The stop left of Clear: the field, or the keyboard button while the keys show.
    function focusBeforeActions() { (board.shown ? kbBtn : board).forceActiveFocus() }
    function toggleKeyboard() {
        sounds.play("select")
        app.builtinKeyboard = !app.builtinKeyboard
        if (app.builtinKeyboard) { board.row = 1; board.col = 0 }
        board.forceActiveFocus()
    }

    // Hidden keys: ◀ and ▶ leave the field for its neighbours.
    Connections {
        target: field.board
        function onExitLeft() { if (!field.board.shown) kbBtn.forceActiveFocus() }
        function onExitRight() { if (!field.board.shown) field.focusActions() }
    }

    Rectangle {
        id: box
        anchors.fill: parent
        radius: Theme.radius
        color: field.base
        opacity: field.dim
        Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

        // Hover lifts the field half a notch, the focus a whole one (the keys hidden: with them on, the focused key is the cue).
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.fillControl
            opacity: field.lift
            Fade on opacity { duration: Theme.anim }
        }

        FieldAction {
            id: kbBtn
            // The field's way in for a FocusGroup (a FieldAction takes no focus by itself; Clear stays off the path).
            activeFocusOnTab: true
            anchors { left: parent.left; leftMargin: Theme.pad(8); verticalCenter: parent.verticalCenter }
            size: Theme.even(box.height - Theme.pad(16))
            icon.name: "keyboard"
            label: qsTr("Keyboard")
            active: app.builtinKeyboard
            onActivated: field.toggleKeyboard()
            onMoveLeft: field.buttonLeft()
            onMoveRight: if (field.board.shown) field.focusActions(); else field.board.forceActiveFocus()
            onMoveUp: field.buttonUp()
            onMoveDown: field.buttonDown()
        }
        // The text, and its caret drawn as a bar at the cursor's own position (a caret character would add its width to the text). Longer than the field: it scrolls to keep the caret in view.
        Item {
            id: textArea
            anchors { left: kbBtn.right; leftMargin: Theme.pad(8); right: clearBtn.left; rightMargin: Theme.pad(10); top: parent.top; bottom: parent.bottom }
            clip: true
            property real scrollX: 0
            readonly property real caretW: Theme.even(Theme.px(2))
            // Where the caret stands: the width of the text before the cursor.
            readonly property real caretX: inset + beforeCaret.advanceWidth
            // Room before the text, so a caret at the start does not sit on the first letter.
            readonly property real inset: caretW
            TextMetrics { id: beforeCaret; font: shownText.font; text: shownText.text.slice(0, field.board.cursor) }
            onCaretXChanged: fit()
            onWidthChanged: fit()
            function fit() {
                // No more blank space after the text than the caret needs, then the caret inside the field.
                scrollX = Math.max(scrollX, Math.min(0, width - inset - shownText.implicitWidth - caretW))
                if (caretX + caretW + scrollX > width) scrollX = width - caretX - caretW
                else if (caretX + scrollX < 0) scrollX = -caretX
            }
            Label {
                id: shownText
                role: "title"
                x: textArea.scrollX + textArea.inset
                anchors.verticalCenter: parent.verticalCenter
                text: field.secret ? field.board.text.replace(/./g, "•") : field.board.text
                onTextChanged: textArea.fit()
            }
            Text {   // own font: the field's own, so the hint sits where typing will
                anchors { left: parent.left; leftMargin: textArea.inset; right: parent.right; verticalCenter: parent.verticalCenter }
                visible: field.board.text === "" && !field.caretOn
                text: field.placeholder
                color: Theme.textFaint
                font: shownText.font
                elide: Text.ElideRight
            }
            // The selection: behind the text, from its first boundary to its last.
            TextMetrics { id: selFrom; font: shownText.font; text: shownText.text.slice(0, field.board.selStart) }
            TextMetrics { id: selTo; font: shownText.font; text: shownText.text.slice(0, field.board.selEnd) }
            Rectangle {
                visible: field.board.hasSelection
                x: textArea.scrollX + textArea.inset + selFrom.advanceWidth
                width: selTo.advanceWidth - selFrom.advanceWidth
                height: Theme.even(shownText.font.pixelSize * 1.2)
                y: Math.round((parent.height - height) / 2)
                radius: Theme.shape.xs
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.4)
                z: -1
            }
            CaretBlink { id: blink; active: field.caretOn }
            Connections {
                target: field.board
                function onTextChanged() { blink.wake() }
                function onCursorChanged() { blink.wake() }
            }
            Rectangle {
                visible: field.caretOn && blink.lit
                x: textArea.scrollX + textArea.caretX - textArea.caretW / 2
                width: textArea.caretW
                height: Theme.even(shownText.font.pixelSize * 1.1)
                y: Math.round((parent.height - height) / 2)
                color: Theme.accent
            }
        }
        // A click puts the caret there, a drag selects, a double click selects a word. (On the Deck a tap also opens Steam's
        // keyboard.)
        MouseArea {
            id: textMouse
            anchors { left: kbBtn.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            cursorShape: Qt.IBeamCursor
            property bool dragged: false
            function indexAt(m) { return field.indexAtX(textMouse.mapToItem(shownText, m.x, 0).x) }
            onPressed: (m) => {
                dragged = false
                field.board.forceActiveFocus()
                field.board.typing = true
                const i = indexAt(m)
                // Shift+click extends the selection from where the caret was.
                if ((m.modifiers & Qt.ShiftModifier) && field.board.selAnchor < 0) field.board.selAnchor = field.board.cursor
                else if (!(m.modifiers & Qt.ShiftModifier)) field.board.selAnchor = i
                field.board.cursor = i
            }
            onPositionChanged: (m) => {
                if (!pressed) return
                dragged = true
                field.board.cursor = indexAt(m)
            }
            onDoubleClicked: (m) => { if (!field.secret) field.board.selectWordAt(indexAt(m)); else field.board.selectAll() }
            onClicked: if (!dragged && !field.board.hasSelection) field.board.openSteamKeyboard()
        }

        FieldAction {
            id: clearBtn
            anchors { right: parent.right; rightMargin: Theme.pad(8); verticalCenter: parent.verticalCenter }
            size: kbBtn.size
            icon.name: "close"
            label: qsTr("Clear")
            wanted: field.board.text !== ""
            onActivated: { sounds.play("select"); field.board.forceActiveFocus(); field.board.edit("", 0) }
            onMoveLeft: field.focusBeforeActions()
            onMoveRight: field.buttonRight()
            onMoveUp: field.buttonUp()
            onMoveDown: field.buttonDown()
        }
    }
}
