import QtQuick
import QtQuick.Controls as QQC

// Titles hidden with the title menu. A (or a click) opens the menu, where
// Unhide brings a title back.
FocusScope {
    id: page
    // Opaque, so Home doesn't show through while this page fades in over it
    // (and then vanish at once when the fade ends).
    Rectangle { anchors.fill: parent; color: Theme.bg }
    property var items: []

    function refresh() {
        stale = false
        items = library.hiddenTitles()
        Theme.syncKeys(keys, items, Theme.cardKey)
        if (grid.currentIndex >= grid.count) grid.currentIndex = Math.max(0, grid.count - 1)
    }
    Component.onCompleted: { refresh(); grid.forceActiveFocus() }
    // Library changes while another page is on top (the player saves its
    // progress every few seconds) are caught up on when this page is back.
    readonly property bool onTop: QQC.StackView.status === QQC.StackView.Active
    property bool stale: false
    onOnTopChanged: if (onTop && stale) refresh()
    Connections { target: library; function onRevisionChanged() { if (page.onTop) page.refresh(); else page.stale = true } }
    ListModel { id: keys }

    Text {
        id: heading
        x: Theme.gutter
        y: Theme.px(32)
        text: qsTr("Hidden titles")
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontPage
        font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
        font.weight: Font.Bold
    }
    Text {
        id: sub
        anchors { left: heading.left; top: heading.bottom; topMargin: Theme.px(6) }
        text: qsTr("Hidden titles don't appear on the home screen, in categories or in search.")
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }

    GridView {
        id: grid
        // Fills the width between the gutters (see CoverGridLayout).
        readonly property CoverGridLayout layout: CoverGridLayout { span: page.width - Theme.gutter * 2 }
        readonly property int columns: layout.columns
        anchors { top: sub.bottom; topMargin: Theme.px(20) - layout.cardY + Theme.px(10); bottom: hints.top; bottomMargin: Theme.px(8) }
        x: layout.x
        width: layout.width
        clip: true
        focus: true
        cellWidth: layout.cellWidth
        cellHeight: layout.cellHeight
        model: keys
        keyNavigationEnabled: true
        // Down into a shorter last row lands on its last item instead of doing nothing.
        Keys.onDownPressed: {
            var cols = columns
            if (currentIndex + cols < count) moveCurrentIndexDown()
            else if (Math.floor(currentIndex / cols) < Math.floor((count - 1) / cols)) currentIndex = count - 1
        }
        flickableDirection: Flickable.VerticalFlick
        highlightRangeMode: GridView.ApplyRange
        preferredHighlightBegin: Theme.px(10)
        preferredHighlightEnd: height - Theme.px(10)
        delegate: Item {
            id: cell
            required property int index
            readonly property bool isCurrent: GridView.isCurrentItem
            width: grid.cellWidth
            height: grid.cellHeight
            PosterCard {
                anchors.horizontalCenter: parent.horizontalCenter
                y: grid.layout.cardY
                artWidth: grid.layout.coverWidth
                artHeight: grid.layout.coverHeight
                showLabel: grid.layout.labels
                card: page.items[cell.index] || ({})
                focused: cell.isCurrent && grid.activeFocus
                hovered: cellMouse.containsMouse
                opacity: 0.85
            }
            MouseArea {
                id: cellMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { grid.currentIndex = cell.index; grid.forceActiveFocus(); app.titleMenu(page.items[cell.index]) }
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat && currentIndex >= 0) app.titleMenu(page.items[currentIndex]) }
        Keys.onEnterPressed: if (currentIndex >= 0) app.titleMenu(page.items[currentIndex])
        Keys.onMenuPressed: if (currentIndex >= 0) app.titleMenu(page.items[currentIndex])
    }

    Text {
        anchors.centerIn: grid
        visible: grid.count === 0
        text: qsTr("No hidden titles")
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontTitle
        font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: [{ btn: "A", text: qsTr("Options") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: app.back()
    Keys.onBackPressed: app.back()
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { app.back(); e.accepted = true } }
}
