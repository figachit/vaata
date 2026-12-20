import QtQuick
import QtQuick.Templates as T

// A short list of actions that pops out under the control that opened it (above, when there is no room): `items` are
// [{text, action, danger, checked}]. ▲ ▼ move, A or Enter pick, Space picks once on release, B or Escape close; a click
// picks. Picking says `picked(action)` and calls the action when it is a function. On close the focus goes back to
// what had it, so the controller carries on from the opener.
T.Popup {
    id: root
    property var items: []
    property alias currentIndex: list.currentIndex
    signal picked(var action)
    property Item returnTo: null
    property Item anchor: null
    function itemAt(i) { return list.itemAtIndex(i) }

    function open(anchorItem) {
        anchor = anchorItem
        returnTo = anchorItem ? anchorItem.Window.activeFocusItem : null
        visible = true
    }
    function pick(i) {
        const it = items[i]
        if (!it) return
        close()
        picked(it.action)
        if (typeof it.action === "function") it.action()
    }

    parent: T.Overlay.overlay
    modal: false
    focus: true
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside
    padding: Theme.pad(6)
    // As wide as the longest item (measured bold, as a checked one is drawn), at least the anchor, in whole even pixels.
    property Item measure: Item {
        visible: false
        Repeater { id: measured; model: root.items; Label { required property var modelData; text: String(modelData.text); font.weight: Font.DemiBold } }
    }
    readonly property real widest: {
        let w = 0
        for (let i = 0; i < measured.count; ++i) { const it = measured.itemAt(i); if (it) w = Math.max(w, it.implicitWidth) }
        return w
    }
    width: Theme.even(Math.max(anchor ? anchor.width : 0, widest + 2 * Theme.pad(14) + Theme.px(28) + 2 * padding))
    height: list.contentHeight + 2 * padding
    // Under the anchor, left edges level; above it when the list would pass the window's bottom edge.
    function place() {
        if (!anchor || !parent) return
        const a = anchor.mapToItem(parent, 0, 0)
        const below = a.y + anchor.height + Theme.pad(6)
        x = Math.max(0, Math.min(a.x, parent.width - width))
        y = below + height > parent.height ? a.y - height - Theme.pad(6) : below
    }
    onAboutToShow: { list.currentIndex = 0; place() }
    onHeightChanged: if (visible) place()
    onClosed: if (returnTo && returnTo.visible) returnTo.forceActiveFocus()

    background: Rectangle {
        radius: Theme.shape.lg
        color: Theme.surface
        border.width: 1
        border.color: Theme.hairline
    }
    contentItem: ListView {
        id: list
        focus: true
        Accessible.role: Accessible.PopupMenu
        interactive: false
        implicitHeight: contentHeight
        model: root.items
        spacing: Theme.pad(2)
        highlightMoveDuration: Theme.move(Theme.dur.cursor)
        property bool spaceDown: false
        delegate: T.ItemDelegate {
            id: row
            required property int index
            required property var modelData
            readonly property bool checkShown: !!modelData.checked
            readonly property color textColor: modelData.danger ? Theme.danger : Theme.text
            width: ListView.view.width
            height: Theme.controlH
            padding: 0
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            highlighted: ListView.isCurrentItem
            Accessible.role: Accessible.MenuItem
            Accessible.name: String(modelData.text)
            Accessible.checkable: modelData.checked !== undefined
            Accessible.checked: checkShown
            onHoveredChanged: if (hovered && app.hoverAt(row)) list.currentIndex = index
            onClicked: root.pick(index)
            background: Rectangle {
                radius: Theme.radius
                color: row.highlighted ? (keyInjector.mouseActive ? Theme.fillSelected : Theme.fillRow) : "transparent"
            }
            contentItem: Item {
                Label {
                    id: rowText
                    anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                    text: String(row.modelData.text)
                    color: row.textColor
                    font.weight: row.checkShown ? Font.DemiBold : Font.Normal
                }
                Icon {
                    visible: row.checkShown
                    anchors { right: parent.right; rightMargin: Theme.pad(10); verticalCenter: parent.verticalCenter }
                    name: "check"
                    size: Theme.px(18)
                    color: Theme.text
                }
            }
        }
        // The list takes every key while it is open: nothing leaks to the page under it.
        Keys.onPressed: (e) => {
            e.accepted = true
            switch (e.key) {
            case Qt.Key_Up: if (currentIndex > 0) currentIndex--; break
            case Qt.Key_Down: if (currentIndex < count - 1) currentIndex++; break
            case Qt.Key_Home: currentIndex = 0; break
            case Qt.Key_End: currentIndex = count - 1; break
            case Qt.Key_Return: case Qt.Key_Enter: if (!e.isAutoRepeat) root.pick(currentIndex); break
            case Qt.Key_Space: if (!e.isAutoRepeat) spaceDown = true; break
            case Qt.Key_Escape: case Qt.Key_Back: if (!e.isAutoRepeat) root.close(); break
            }
        }
        Keys.onReleased: (e) => {
            if (e.key !== Qt.Key_Space) return
            e.accepted = true
            if (!e.isAutoRepeat && spaceDown) { spaceDown = false; root.pick(currentIndex) }
        }
    }
}
