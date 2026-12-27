import QtQuick

Item {
    id: field
    required property OnScreenKeyboard board
    property string placeholder
    property bool secret: false
    property bool invalid: false
    property string accessibleName
    readonly property alias button: kbBtn

    property string previewState: ""
    readonly property bool hoverLook: hoverHandler.hovered && app.hoverAt(field)
    readonly property string look: previewState !== "" ? previewState : !enabled ? "disabled"
                                 : board.activeFocus && !board.shown ? "focus" : hoverLook ? "hover" : "rest"
    readonly property real lift: look === "focus" ? 1 : look === "hover" ? 0.5 : 0
    readonly property real dim: look === "disabled" ? 0.38 : 1
    readonly property color base: invalid ? Qt.tint(Theme.surfaceHi, Theme.checkedFill("rest", "danger")) : Theme.surfaceHi
    readonly property bool caretOn: enabled && (previewState !== "" ? (previewState === "focus" || previewState === "typing") : board.activeFocus)
    readonly property bool controlFocused: kbBtn.activeFocus || clearBtn.activeFocus
    Accessible.role: Accessible.EditableText
    Accessible.name: placeholder || accessibleName
    Accessible.description: secret ? "" : board.text
    signal buttonLeft()
    signal buttonRight()
    signal buttonUp()
    signal buttonDown()

    height: Theme.controlH + Theme.pad(8)
    HoverHandler { id: hoverHandler }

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

    function focusActions() {
        if (clearBtn.wanted) clearBtn.forceActiveFocus()
        else buttonRight()
    }
    // While the keys show, the focused key is the cue, so the field is no stop.
    function focusBeforeActions() { (board.shown ? kbBtn : board).forceActiveFocus() }
    function toggleKeyboard() {
        sounds.play("select")
        app.builtinKeyboard = !app.builtinKeyboard
        if (app.builtinKeyboard) { board.row = 1; board.col = 0 }
        board.forceActiveFocus()
    }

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

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.fillControl
            opacity: field.lift
            Fade on opacity { duration: Theme.anim }
        }

        FieldAction {
            id: kbBtn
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
        // A caret character would add its width to the text.
        Item {
            id: textArea
            anchors { left: kbBtn.right; leftMargin: Theme.pad(8); right: clearBtn.left; rightMargin: Theme.pad(10); top: parent.top; bottom: parent.bottom }
            clip: true
            property real scrollX: 0
            readonly property real caretW: Theme.even(Theme.px(2))
            readonly property real caretX: inset + beforeCaret.advanceWidth
            readonly property real inset: caretW
            TextMetrics { id: beforeCaret; font: shownText.font; text: shownText.text.slice(0, field.board.cursor) }
            onCaretXChanged: fit()
            onWidthChanged: fit()
            function fit() {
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
