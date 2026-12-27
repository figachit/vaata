import QtQuick

Modal {
    id: root
    property string title
    property string message
    property string detail
    property bool detailFirst: false
    property string art: ""
    property bool error: false
    property string size: "small"
    property var actions: []
    property bool plain: false
    property real bodyHeight: 0
    property bool cancelKeys: true
    readonly property alias actionList: actionsBox
    default property alias main: bodyBox.data
    component PathText: Label {
        role: "caption"
        width: parent.width
        // Closest under a file name, which it belongs to.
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
        maxHeight: Math.max(Theme.controlH * 3, root.height - Theme.px(48) - 2 * root.inset - head.height - root.section
                                                - (root.bodyHeight > 0 ? root.section + Theme.controlH * 2 : 0))
        actions: root.actions
        plain: root.plain
        onPicked: (a) => root.picked(a)
    }

    onKeyPressed: (e) => {
        if (!cancelKeys || (e.key !== Qt.Key_Escape && e.key !== Qt.Key_Back && e.key !== Qt.Key_Backspace)) return
        e.accepted = true
        if (!e.isAutoRepeat) cancelled()
    }
}
