import QtQuick

Modal {
    id: dialog
    property string title
    property var callback: null
    property Item returnFocus: null
    property bool secret: false
    // Off while the content below shows something else in its place.
    property bool typing: true
    property bool backCloses: true
    signal backPressed()
    // The nearest stops over and under the buttons and the keyboard.
    property Item above: board
    property Item below: save
    readonly property var typingHints: [{ btn: "A", text: qsTr("Type") }, { btn: "LB", text: qsTr("Delete word") }, { btn: "B", text: qsTr("Cancel") }]
        .filter(function(h) { return h.btn !== "A" || (!board.shown && launchedFromSteam) })
    property var hints: typingHints
    property bool buttonsShown: true
    readonly property alias board: board
    readonly property alias cancelButton: cancel
    readonly property alias saveButton: save
    default property alias extra: middle.data
    accessibleName: title
    cardWidth: col.width + Theme.px(64)
    cardHeight: col.height + Theme.px(56)

    function ask(t, value, cb, from) {
        title = t
        callback = cb
        returnFocus = from
        board.text = value
        shown = true
        startTyping()
    }
    function startTyping() {
        board.row = 1; board.col = 0
        board.forceActiveFocus()
    }
    function finish(save) {
        if (!shown) return
        shown = false
        if (save && typing) callback(board.text)
        if (returnFocus) returnFocus.forceActiveFocus()
    }
    onDismissed: finish(false)

    Column {
        id: col
        anchors.centerIn: parent
        spacing: Theme.gap(18)
        Label { role: "title"; width: board.width; horizontalAlignment: Text.AlignHCenter; text: dialog.title }
        EntryField {
            id: field
            visible: dialog.typing
            width: board.width
            board: board
            secret: dialog.secret
            accessibleName: dialog.title
            onButtonDown: if (board.shown) board.forceActiveFocus(); else dialog.below.forceActiveFocus()
        }
        OnScreenKeyboard {
            id: board
            visible: dialog.typing
            onDone: dialog.finish(true)
            onExitDown: dialog.below.forceActiveFocus()
            onExitUp: if (shown) field.button.forceActiveFocus()
        }
        Column { id: middle; spacing: col.spacing }
        Row {
            visible: dialog.buttonsShown
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.pad(10)
            Button {
                id: cancel
                width: (board.width - Theme.pad(10)) / 2
                text: qsTr("Cancel")
                onActivated: dialog.finish(false)
                KeyNavigation.right: save
                Keys.onUpPressed: dialog.above.forceActiveFocus()
            }
            Button {
                id: save
                visible: dialog.typing
                width: cancel.width
                text: qsTr("Save")
                tone: activeFocus ? "accent" : "neutral"
                onActivated: dialog.finish(true)
                KeyNavigation.left: cancel
                Keys.onUpPressed: dialog.above.forceActiveFocus()
            }
        }
        HintBar { inDialog: true; hints: dialog.hints }
    }
    onKeyPressed: (e) => {
        if (e.key !== Qt.Key_Escape) return
        e.accepted = true
        if (e.isAutoRepeat) return
        if (backCloses) finish(false); else backPressed()
    }
}
