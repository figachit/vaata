pragma ComponentBehavior: Bound
import QtQuick

GridView {
    id: grid
    property var items: []
    property real span: 0
    property bool menuOnTap: false
    property real cardOpacity: 1
    property bool showNew: false
    property bool showFavorite: true
    property bool shineActive: false
    // Covers from here on wait with their picture, -1 for none.
    property int artTo: -1
    // Qt loads the newest request first, so the next row asks when the last one is there, or when nothing comes.
    FrameAnimation {
        property int waited: 0
        property int pending: 0
        running: grid.artTo >= 0
        onTriggered: {
            grid.forceLayout()   // makes the whole row, or its first cover alone counts
            waited = ArtKeeper.pending === pending ? waited + 1 : 0
            pending = ArtKeeper.pending
            if (pending > 0 && waited < 12) return
            waited = 0
            const filled = grid.artTo / grid.columns * grid.cellHeight > grid.height + grid.cacheBuffer
            grid.artTo = filled ? -1 : grid.artTo + grid.columns
        }
    }
    readonly property CoverGridLayout layout: CoverGridLayout { span: grid.span }
    readonly property int columns: layout.columns
    // The model may hold more: Home keeps the last tab's covers behind an empty one.
    readonly property int titles: !items ? 0 : items.count !== undefined ? items.count : items.length
    contentItem.visible: titles > 0
    interactive: titles > 0
    signal opened(var card)
    signal upFromTop()

    // Not margins: they kept a stale offset after a resize.
    x: layout.x
    width: layout.width
    cellWidth: layout.cellWidth
    cellHeight: layout.cellHeight
    keyNavigationEnabled: titles > 0
    // A trackpad swipe could shift the columns sideways.
    flickableDirection: Flickable.VerticalFlick
    cacheBuffer: Theme.px(600)
    highlightFollowsCurrentItem: true
    highlightRangeMode: GridView.ApplyRange
    preferredHighlightBegin: Theme.px(10)
    preferredHighlightEnd: height - Theme.px(10)

    // A C++ list isn't a JS Array, but is indexed like one.
    function cardAt(i) { return i < 0 || i >= titles ? undefined : items.count !== undefined ? items.at(i) : items[i] }
    function activate(i) {
        let c = cardAt(i)
        if (!c) return
        if (menuOnTap) app.titleMenu(c)
        else opened(c)
    }

    // A shorter last row: land on its last item.
    Keys.onDownPressed: {
        if (currentIndex + columns < titles) moveCurrentIndexDown()
        else if (Math.floor(currentIndex / columns) < Math.floor((titles - 1) / columns)) currentIndex = titles - 1
    }
    Keys.onUpPressed: {
        if (currentIndex < columns) upFromTop()
        else moveCurrentIndexUp()
    }
    HoldAction {
        id: hold
        scope: grid
        onTap: grid.activate(grid.currentIndex)
        onHeld: { const c = grid.cardAt(grid.currentIndex); if (c) app.titleMenu(c) }
    }
    Keys.onReturnPressed: (e) => hold.pressed(e)
    Keys.onEnterPressed: (e) => hold.pressed(e)
    Keys.onReleased: (e) => hold.keyReleased(e)
    Keys.onPressed: (e) => {
        let c = grid.cardAt(grid.currentIndex)
        if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && c) { app.titleMenu(c); e.accepted = true }
    }

    delegate: Item {
        id: cell
        required property int index
        // Attached properties only exist on the delegate root.
        readonly property bool isCurrent: GridView.isCurrentItem
        width: grid.cellWidth
        height: grid.cellHeight
        PosterCard {
            anchors.horizontalCenter: parent.horizontalCenter
            y: grid.layout.cardY
            artWidth: grid.layout.coverWidth
            artHeight: grid.layout.coverHeight
            showLabel: grid.layout.labels
            card: grid.cardAt(cell.index) || ({})
            showNew: grid.showNew
            showFavorite: grid.showFavorite
            newWord: false
            artHeld: grid.artTo >= 0 && cell.index >= grid.artTo
            shineActive: grid.shineActive
            shineDelay: Math.min(cell.index, 12) * 50
            opacity: grid.cardOpacity
            focused: cell.isCurrent && grid.activeFocus
            holding: focused && hold.down
            pressed: cellMouse.pressedLook
            hovered: cellMouse.containsMouse
        }
        HoldMouseArea {
            id: cellMouse
            anchors.fill: parent
            clickText: qsTr("Open")
            holdText: qsTr("More options")
            onClicked: { grid.currentIndex = cell.index; grid.forceActiveFocus(); grid.activate(cell.index) }
            onHeld: { grid.currentIndex = cell.index; grid.forceActiveFocus(); app.titleMenu(grid.cardAt(cell.index)) }
        }
    }
}
