import QtQuick

// The one layout of a dialog, on Modal. From the top: art (optional), title, supporting text, a note set apart (a path, in faint small text),
// the content (the default children, in a box that fills what is left), then the actions (DialogActions). The header
// centers its art, title and text. Three widths:
// small (420: a question), medium (560: a form or a list), large (720: facts). B, Escape, Back and a click outside
// cancel; the dialog says what that does in `onCancelled`. The content gives its height in `bodyHeight`; a card taller
// than the screen is cut and the content shrinks (so give it something that scrolls).
Modal {
    id: root
    property string title
    property string message
    property string detail
    property bool detailFirst: false   // the path between the title and the message, for a message that is about it
    property string art: ""
    property bool error: false
    property string size: "small"
    property var actions: []
    property bool plain: false
    property real bodyHeight: 0
    property bool cancelKeys: true
    readonly property alias actionList: actionsBox
    default property alias main: bodyBox.data
    // Paths and the like, apart from the sentence: smaller and fainter, on lines of their own (no tile).
    component PathText: Label {
        role: "caption"
        width: parent.width
        // Closer to the text above than the blocks are to each other; closest under a file name, which it belongs to.
        topPadding: -Theme.pad(root.detailFirst ? 8 : 14)
        text: root.detail
        color: Theme.textFaint
        horizontalAlignment: Text.AlignHCenter
        lineHeight: 1.25
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: 12
        elide: Text.ElideRight
    }
    signal picked(var action)
    signal cancelled()

    accessibleName: title
    readonly property real innerWidth: cardWidth - 2 * inset
    cardWidth: Math.min(root.width - Theme.gutter * 2, Theme.even(Theme.px({ small: 420, medium: 560, large: 720 }[size])))
    cardHeight: Math.min(root.height - Theme.px(48), inset + head.height
                         + (bodyHeight > 0 ? section + bodyHeight : 0)
                         + (actions.length > 0 ? section + actionsBox.height : 0) + inset)
    onDismissed: cancelled()

    Column {
        id: head
        x: root.inset
        y: root.inset
        width: root.innerWidth
        spacing: root.section
        Illustration {
            visible: root.art !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            name: root.art
            tone: root.error ? Theme.danger : Theme.accent
            size: Theme.px(88)
        }
        Label {
            role: "title"
            width: parent.width
            visible: text !== ""
            text: root.title
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        PathText { visible: root.detailFirst && text !== "" }
        Label {
            role: "body"
            width: parent.width
            visible: text !== ""
            text: root.message
            color: Theme.textDim
            horizontalAlignment: Text.AlignHCenter
            lineHeight: 1.2
            // Long paths have no spaces to break at.
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 12
            elide: Text.ElideRight
        }
        PathText { visible: !root.detailFirst && text !== "" }
    }
    // What the dialog is about, between the text and the actions.
    Item {
        id: bodyBox
        visible: root.bodyHeight > 0
        anchors { left: head.left; right: head.right; top: head.bottom; topMargin: root.section
                  bottom: root.actions.length > 0 ? actionsBox.top : parent.bottom; bottomMargin: root.actions.length > 0 ? root.section : root.inset }
    }
    DialogActions {
        id: actionsBox
        visible: root.actions.length > 0
        x: root.inset
        width: root.innerWidth
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.inset
        // What the text leaves of the screen, but never less than a few rows.
        maxHeight: Math.max(Theme.controlH * 3, root.height - Theme.px(48) - 2 * root.inset - head.height - root.section
                                                - (root.bodyHeight > 0 ? root.section + Theme.controlH * 2 : 0))
        actions: root.actions
        plain: root.plain
        onPicked: (a) => root.picked(a)
    }

    // B, as on every panel: Escape (the gamepad), Back and Backspace.
    onKeyPressed: (e) => {
        if (!cancelKeys || (e.key !== Qt.Key_Escape && e.key !== Qt.Key_Back && e.key !== Qt.Key_Backspace)) return
        e.accepted = true
        if (!e.isAutoRepeat) cancelled()
    }
}
