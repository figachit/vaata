import QtQuick

// The text an OnScreenKeyboard holds. Left to right: the keyboard button (turns the built-in keyboard on or off), the text and Clear (once there is text). Focus stops in that order: `button` (the keyboard), the field (`board` itself: A opens Steam's keyboard, outside Steam nothing), Clear. While the keys show, the focused key is the cue, so the field is no stop and ▶ from the keyboard button goes straight to Clear. Pages route the ends: buttonLeft, buttonRight, buttonUp and buttonDown.
Item {
    id: field
    required property OnScreenKeyboard board
    property string placeholder
    property bool secret: false
    property color fill: Theme.fillSubtle
    readonly property alias button: kbBtn
    // Any of the buttons holds the focus (not the field).
    readonly property bool controlFocused: kbBtn.activeFocus || clearBtn.activeFocus
    // What a screen reader hears: an editable text, named by its placeholder, with its text (not a secret one).
    Accessible.role: Accessible.EditableText
    Accessible.name: placeholder
    Accessible.description: secret ? "" : board.text
    signal buttonLeft()
    signal buttonRight()
    signal buttonUp()
    signal buttonDown()

    height: Theme.controlH + Theme.pad(8)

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
        color: field.fill

        // The field has the focus while the keys are hidden: it lifts a notch. With the keys on, the focused key is the cue.
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.fillControl
            opacity: field.board.activeFocus && !field.board.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.move(Theme.anim) } }
        }

        FieldAction {
            id: kbBtn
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
            Text {
                id: shownText
                x: textArea.scrollX + textArea.inset
                anchors.verticalCenter: parent.verticalCenter
                text: field.secret ? field.board.text.replace(/./g, "•") : field.board.text
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                font.weight: Font.DemiBold
                onTextChanged: textArea.fit()
            }
            Text {
                anchors { left: parent.left; leftMargin: textArea.inset; right: parent.right; verticalCenter: parent.verticalCenter }
                visible: field.board.text === "" && !field.board.activeFocus
                text: field.placeholder
                color: Theme.textFaint
                font: shownText.font
                elide: Text.ElideRight
            }
            CaretBlink { id: blink; active: field.board.activeFocus }
            Connections {
                target: field.board
                function onTextChanged() { blink.wake() }
                function onCursorChanged() { blink.wake() }
            }
            Rectangle {
                visible: field.board.activeFocus && blink.lit
                x: textArea.scrollX + textArea.caretX - textArea.caretW / 2
                width: textArea.caretW
                height: Theme.even(shownText.font.pixelSize * 1.1)
                y: Math.round((parent.height - height) / 2)
                color: Theme.accent
            }
        }
        // A touch or click on the field is the same as A.
        MouseArea {
            anchors { left: kbBtn.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            onClicked: { field.board.typing = false; field.board.forceActiveFocus(); field.board.openSteamKeyboard() }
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
