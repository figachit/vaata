import QtQuick

// One horizontal row of cards on the home screen.
FocusScope {
    id: root
    property string title
    property var items: []
    property bool landscape: false
    readonly property var currentCard: list.currentIndex >= 0 ? items[list.currentIndex] : null
    signal activated(var card)
    signal secondary(var card)

    height: header.height + Theme.px(10) + list.height

    onItemsChanged: {
        var uid = currentCard ? Theme.cardKey(currentCard) : ""
        if (Theme.syncKeys(keys, items, Theme.cardKey)) {
            // Keep the same card selected after a reorder.
            var idx = 0
            for (var i = 0; i < items.length; ++i)
                if (Theme.cardKey(items[i]) === uid) { idx = i; break }
            list.currentIndex = Math.min(idx, items.length - 1)
            list.positionViewAtIndex(list.currentIndex, ListView.Contain)
        }
    }
    Component.onCompleted: itemsChanged()

    ListModel { id: keys }

    Text {
        id: header
        x: Theme.gutter
        text: root.title
        color: root.activeFocus ? Theme.text : Theme.textDim
        font.family: Theme.font
        font.pixelSize: Theme.px(18)
        font.weight: Font.DemiBold
    }

    ListView {
        id: list
        anchors { top: header.bottom; topMargin: Theme.px(10); left: parent.left; right: parent.right }
        height: (root.landscape ? Theme.px(135) : Theme.px(225)) + Theme.px(52)
        orientation: ListView.Horizontal
        spacing: Theme.px(16)
        focus: true
        model: keys
        clip: false
        cacheBuffer: Theme.px(800)
        leftMargin: Theme.gutter
        rightMargin: Theme.gutter
        preferredHighlightBegin: Theme.gutter
        preferredHighlightEnd: width - Theme.gutter - Theme.px(240)
        highlightRangeMode: ListView.ApplyRange
        highlightMoveDuration: 220
        boundsBehavior: Flickable.StopAtBounds

        delegate: PosterCard {
            required property int index
            card: root.items[index] || ({})
            landscape: root.landscape
            focused: ListView.isCurrentItem && root.activeFocus
            hovered: cardMouse.containsMouse
            MouseArea {
                id: cardMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    list.currentIndex = index
                    root.forceActiveFocus()
                    root.activated(root.items[index])
                }
            }
        }

        Keys.onReturnPressed: if (root.currentCard) root.activated(root.currentCard)
        Keys.onEnterPressed: if (root.currentCard) root.activated(root.currentCard)
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_F2 && root.currentCard) { root.secondary(root.currentCard); e.accepted = true }
            else if (e.key === Qt.Key_PageDown) { list.currentIndex = Math.min(list.count - 1, list.currentIndex + 6); e.accepted = true }
            else if (e.key === Qt.Key_PageUp) { list.currentIndex = Math.max(0, list.currentIndex - 6); e.accepted = true }
        }
    }
}
