import QtQuick
import QtQuick.Templates as T

// A choice among named options (`model`, a list of labels), for a Settings row: a pill with the value and a chevron, and a list that pops out under
// it (above, when there is no room). It is Qt Quick Controls' combo box, so a screen reader hears one. The row keeps the
// focus while the list is closed (as for the other row controls) and calls openList(); while it is open the list has the
// keys: ▲ ▼ move, A, Enter or Space pick, B or Escape close. It never changes the setting itself: it says `chosen(index)`.
T.ComboBox {
    id: root
    property string accessibleName
    property var colors: []              // a dot before each option (accent colours); empty for none
    signal chosen(int index)
    readonly property bool listOpen: popup.visible
    // At most this many rows, then the list scrolls. One row more is shown rather than scrolled: a single hidden row
    // gets no edge fade (too small to hint), so nothing would say it is there.
    readonly property int maxRows: 6
    readonly property int visibleRows: count === maxRows + 1 ? count : maxRows
    readonly property int rowH: Theme.controlH
    function openList() { popup.open() }
    function closeList() { popup.close() }

    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    padding: 0
    // Whole even pixels: a pill on a fraction blurs its round edge, and the Remove button beside it with it.
    implicitWidth: Theme.even(Math.ceil(Math.max(Theme.px(120), label.implicitWidth + chevron.width + 3 * Theme.pad(14))))
    implicitHeight: Theme.controlH - Theme.pad(10)
    Accessible.role: Accessible.ComboBox
    Accessible.name: accessibleName
    Accessible.description: displayText
    readonly property bool hoverLook: hovered && app.hoverAt(root)

    background: Rectangle {
        radius: height / 2
        color: root.listOpen ? Theme.fillStrong : root.hoverLook ? Theme.fillSelected : Theme.fillControl
        Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    }
    contentItem: Item {
        Label {
            id: label
            role: "body"
            anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
            text: root.displayText
            font.weight: Font.DemiBold
        }
    }
    indicator: Icon {
        id: chevron
        x: root.width - width - Theme.pad(10)
        y: Math.round((root.height - height) / 2)
        name: "chevronDown"
        size: Theme.px(18)
        color: Theme.textDim
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    TextMetrics { id: metrics; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
    // The list's width, worked out each time it opens (measuring changes the metrics' text, so not in a binding).
    property real listWidth: width
    function measureList() {
        let w = 0
        for (let i = 0; i < root.count; ++i) {
            metrics.text = root.textAt(i)
            w = Math.max(w, metrics.width)
        }
        listWidth = Math.max(root.width, w + 2 * Theme.pad(14) + (root.colors.length > 0 ? Theme.px(26) : 0) + Theme.px(28) + 2 * Theme.pad(6))
    }

    delegate: T.ItemDelegate {
        id: item
        required property int index
        required property var modelData
        readonly property alias dot: dotRect
        width: ListView.view.width
        height: root.rowH
        padding: 0
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        highlighted: ListView.isCurrentItem
        Accessible.role: Accessible.ListItem
        Accessible.name: String(modelData)
        Accessible.selected: index === root.currentIndex
        onHoveredChanged: if (hovered && app.hoverAt(item)) list.currentIndex = index
        onClicked: { list.currentIndex = index; list.pick() }
        background: Rectangle {
            radius: Theme.radius
            color: item.highlighted ? (keyInjector.mouseActive ? Theme.fillSelected : Theme.fillRow) : "transparent"
        }
        contentItem: Item {
            Rectangle {
                id: dotRect
                visible: root.colors.length > item.index
                anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                width: Theme.px(14)
                height: width
                radius: width / 2
                color: root.colors.length > item.index ? root.colors[item.index] : "transparent"
            }
            Label {
                role: "body"
                anchors { left: parent.left; leftMargin: Theme.pad(14) + (dotRect.visible ? Theme.px(26) : 0); verticalCenter: parent.verticalCenter }
                text: String(item.modelData)
                font.weight: item.index === root.currentIndex ? Font.DemiBold : Font.Normal
            }
            Icon {
                visible: item.index === root.currentIndex
                anchors { right: parent.right; rightMargin: Theme.pad(10); verticalCenter: parent.verticalCenter }
                name: "check"
                size: Theme.px(18)
                color: Theme.text
            }
        }
    }

    popup: T.Popup {
        id: pop
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent   // the pill's own click toggles it
        modal: false
        focus: true
        padding: Theme.pad(6)
        width: root.listWidth
        height: Math.min(list.contentHeight, root.visibleRows * root.rowH + (root.visibleRows - 1) * list.spacing) + 2 * padding
        // Placed when it opens, in the pill's coordinates: under it, right edges level; above it when the list would pass
        // the window's bottom edge.
        function place() {
            x = root.width - width
            const below = root.height + Theme.pad(6)
            const room = T.Overlay.overlay.height - root.mapToItem(T.Overlay.overlay, 0, 0).y - below
            y = height > room ? -height - Theme.pad(6) : below
        }
        onHeightChanged: if (visible) place()
        onAboutToShow: {
            root.measureList()
            place()
            list.currentIndex = Math.max(0, root.currentIndex)
            list.positionViewAtIndex(list.currentIndex, ListView.Contain)
        }
        background: Rectangle {
            radius: Theme.shape.lg
            color: Theme.surface
            border.width: 1
            border.color: Theme.hairline
        }
        contentItem: ListView {
            id: list
            focus: true
            clip: true
            model: root.model
            delegate: root.delegate
            spacing: Theme.pad(2)
            currentIndex: -1
            highlightMoveDuration: 0
            property bool spaceDown: false
            function pick() { if (currentIndex >= 0) { pop.close(); root.chosen(currentIndex) } }
            // The list takes every key while it is open: nothing leaks to the page under it.
            Keys.onPressed: (e) => {
                e.accepted = true
                switch (e.key) {
                case Qt.Key_Up: if (currentIndex > 0) currentIndex--; break
                case Qt.Key_Down: if (currentIndex < count - 1) currentIndex++; break
                case Qt.Key_Home: currentIndex = 0; break
                case Qt.Key_End: currentIndex = count - 1; break
                case Qt.Key_Return: case Qt.Key_Enter: if (!e.isAutoRepeat) pick(); break
                case Qt.Key_Space: if (!e.isAutoRepeat) spaceDown = true; break
                case Qt.Key_Escape: case Qt.Key_Back: if (!e.isAutoRepeat) pop.close(); break
                }
            }
            Keys.onReleased: (e) => {
                if (e.key !== Qt.Key_Space) return
                e.accepted = true
                if (!e.isAutoRepeat && spaceDown) { spaceDown = false; pick() }
            }
        }
    }
}
