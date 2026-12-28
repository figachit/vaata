import QtQuick

Modal {
    id: dialog
    property string title
    property var callback: null
    property Item returnFocus: null
    property alias typed: board.text
    accessibleName: title
    cardWidth: col.width + Theme.px(64)
    cardHeight: col.height + Theme.px(56)

    function ask(t, value, cb, from) {
        title = t
        callback = cb
        returnFocus = from
        board.text = value
        shown = true
        board.row = 1; board.col = 0
        board.forceActiveFocus()
    }
    function finish(save) {
        if (!shown) return
        shown = false
        if (save) callback(board.text.trim())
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
            width: board.width
            board: board
            accessibleName: dialog.title
            onButtonDown: if (board.shown) board.forceActiveFocus(); else save.forceActiveFocus()
        }
        OnScreenKeyboard {
            id: board
            onDone: dialog.finish(true)
            onExitDown: save.forceActiveFocus()
            onExitUp: if (shown) field.button.forceActiveFocus()
        }
        Row {
            spacing: Theme.pad(10)
            Button {
                id: cancel
                width: (board.width - Theme.pad(10)) / 2
                text: qsTr("Cancel")
                onActivated: dialog.finish(false)
                KeyNavigation.right: save
                Keys.onUpPressed: board.forceActiveFocus()
            }
            Button {
                id: save
                width: cancel.width
                text: qsTr("Save")
                tone: activeFocus ? "accent" : "neutral"
                onActivated: dialog.finish(true)
                KeyNavigation.left: cancel
                Keys.onUpPressed: board.forceActiveFocus()
            }
        }
    }
    onKeyPressed: (e) => {
        if (e.key !== Qt.Key_Escape) return
        e.accepted = true
        if (!e.isAutoRepeat) finish(false)
    }
}
