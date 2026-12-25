pragma ComponentBehavior: Bound
import QtQuick

// A grid of covers between the gutters, as Home, Search and Hidden titles show them. A or a click opens a title (opened(card)); holding it, ☰ or a long press shows its menu. With menuOnTap (Hidden titles) A shows the menu too. ▲ on the first row: upFromTop().
GridView {
    id: grid
    property var items: []          // the cards, an array or a CardList; the model only keys them (Theme.syncKeys)
    property real span: 0           // the width between the gutters
    property bool menuOnTap: false
    property real cardOpacity: 1
    property bool showNew: false
    property bool showFavorite: true   // the heart (off where everything is a favorite)
    property bool shineActive: false
    readonly property CoverGridLayout layout: CoverGridLayout { span: grid.span }
    readonly property int columns: layout.columns
    // How many titles there are. The model can hold more: Home leaves the covers of the last tab in place while an empty
    // one shows, out of sight and reach.
    readonly property int titles: !items ? 0 : items.count !== undefined ? items.count : items.length
    contentItem.visible: titles > 0
    interactive: titles > 0
    signal opened(var card)
    signal upFromTop()

    // Placed with x and an exact width: margins kept a stale offset after a resize.
    x: layout.x
    width: layout.width
    cellWidth: layout.cellWidth
    cellHeight: layout.cellHeight
    keyNavigationEnabled: titles > 0
    // Only ever scroll vertically; a trackpad swipe could otherwise shift the
    // columns sideways.
    flickableDirection: Flickable.VerticalFlick
    // Delegates are made only for the rows in view (plus this buffer), so a
    // large library loads bit by bit.
    cacheBuffer: Theme.px(600)
    highlightFollowsCurrentItem: true
    highlightRangeMode: GridView.ApplyRange
    preferredHighlightBegin: Theme.px(10)
    preferredHighlightEnd: height - Theme.px(10)

    // The card at i: an array holds them, a CardList makes one when asked.
    // A CardList has a count; an array (or a C++ list, which isn't a JS Array) is indexed.
    function cardAt(i) { return i < 0 || i >= titles ? undefined : items.count !== undefined ? items.at(i) : items[i] }
    function activate(i) {
        let c = cardAt(i)
        if (!c) return
        if (menuOnTap) app.titleMenu(c)
        else opened(c)
    }

    // Down into a shorter last row lands on its last item instead of doing nothing.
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
            shineActive: grid.shineActive
            shineDelay: Math.min(cell.index, 12) * 50   // a light stagger, capped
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
