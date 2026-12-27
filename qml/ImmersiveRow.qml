pragma ComponentBehavior: Bound
import QtQuick

FocusList {
    id: row
    property var page
    property var backdrop
    onCurrentIndexChanged: {
        row.backdrop.direction = currentIndex >= row.page.lastRowIndex ? 1 : -1
        row.page.lastRowIndex = currentIndex
    }
    readonly property real tileH: Theme.px(225)
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: Theme.pad(8) }
    height: tileH + Theme.px(28)
    orientation: ListView.Horizontal
    spacing: Theme.gap(18)
    focus: true
    clip: false
    visible: count > 0
    leftMargin: Theme.gutter
    // The gutter settles a moment after start; without this the first tile stayed at the old one.
    onLeftMarginChanged: if (currentIndex <= 0 && !moving) Qt.callLater(function() { row.contentX = row.originX - row.leftMargin })
    rightMargin: Theme.gutter
    cacheBuffer: Theme.px(1200)
    preferredHighlightBegin: Theme.gutter
    preferredHighlightEnd: width - Theme.gutter - Theme.px(200)
    travel: Theme.dur.cursorWide
                    onCountChanged: Qt.callLater(row.page.focusContent)

    delegate: Item {
        id: tile
        required property int index
        readonly property var card: row.page.featured[index] || ({})
        readonly property bool wide: index === 0 && card.type !== "more"
        readonly property bool isFocused: ListView.isCurrentItem && row.activeFocus
        readonly property bool looked: isFocused || (tileMouse.hovering)
        onLookedChanged: if (looked && card.isNew === true) row.page.discover(card)
        width: wide ? row.tileH * 16 / 9 : row.tileH * 2 / 3
        height: row.height

        PosterCard {
            visible: tile.card.type !== "more"
            card: tile.card
            landscape: tile.wide
            artWidth: tile.width
            artHeight: row.tileH
            showLabel: false
            showFavorite: false
            focused: tile.isFocused
            holding: tile.isFocused && rowHold.down
            pressed: tileMouse.pressedLook
            hovered: tileMouse.containsMouse
        }
        Rectangle {
            id: moreTile
            visible: tile.card.type === "more"
            width: tile.width
            height: row.tileH
            radius: Theme.coverRadius
            color: tile.isFocused ? Theme.fillStrong : (tileMouse.hovering) ? Theme.fillSelected : Theme.fillSubtle
            border.width: tile.isFocused ? Theme.px(3) : 0
            border.color: Theme.text
            transform: PixelScale { item: moreTile; lift: tileMouse.pressed ? -Theme.px(2) : tile.isFocused ? Theme.px(5) : 0 }
            Column {
                anchors.centerIn: parent
                spacing: Theme.pad(12)
                Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "grid"; size: Theme.px(40) }
                Label {
                    role: "body"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Browse all titles")
                    font.weight: Font.DemiBold
                }
            }
        }
        HoldMouseArea {
            id: tileMouse
            width: tile.width
            height: row.tileH
            clickText: qsTr("Open")
            holdText: tile.card.type === "more" ? "" : qsTr("More options")
            onClicked: { row.currentIndex = tile.index; row.forceActiveFocus(); row.page.openFeatured(tile.card) }
            onHeld: { row.currentIndex = tile.index; row.forceActiveFocus(); app.titleMenu(tile.card, false, true) }
        }
    }

    HoldAction {
        id: rowHold
        scope: row
        onTap: if (row.currentIndex >= 0) row.page.openFeatured(row.page.featured[row.currentIndex])
        // Browse all has no menu: holding it opens it.
        onHeld: {
            let c = row.page.featured[row.currentIndex]
            if (c && c.type === "more") row.page.openFeatured(c)
            else app.titleMenu(c, false, true)
        }
    }
    Keys.onReturnPressed: (e) => rowHold.pressed(e)
    Keys.onEnterPressed: (e) => rowHold.pressed(e)
    Keys.onReleased: (e) => rowHold.keyReleased(e)
    Keys.onDownPressed: row.page.enterBrowse()
    Keys.onUpPressed: (row.page.noticeFocus || row.page.searchBtn).forceActiveFocus()
    Keys.onPressed: (e) => {
        let c = row.page.featured[currentIndex]
        // Taken here, or it falls through to Settings.
        if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && c) {
            if (c.type !== "more") app.titleMenu(c, false, true)
            e.accepted = true
        }
    }
}
