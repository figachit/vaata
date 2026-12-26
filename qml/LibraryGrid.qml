import QtQuick

Item {
    id: gridSection
    property var page
    property ListView featuredRow
    property Item bar
    property Item bottomStrip
    property ListModel keys
    readonly property CoverGrid gridView: grid
    readonly property Item holder: gridHolder
    readonly property EmptyState emptyNotice: gridEmpty
    y: gridSection.bar.y
    width: parent.width
    height: gridSection.page.height
    clip: true
    visible: gridSection.featuredRow.count > 0 && gridSection.page.gridShown

    // A scrolled grid would show through the clear bar.
    Item {
        id: gridClip
        y: gridSection.page.browsing ? 0 : gridSection.bar.height
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.travelSlow); easing.type: Easing.OutCubic } }
        width: parent.width
        height: parent.height - y
        clip: true

        Item {
            id: gridHolder
            y: -gridClip.y
            width: parent.width
            height: gridSection.height
            // Faded as one picture: part by part, a watched cover looks no darker than the others.
            layer.enabled: gridSection.page.switching

            CoverGrid {
                id: grid
                span: gridHolder.width - Theme.gutter * 2
                anchors { top: parent.top; bottom: parent.bottom }
                topMargin: gridSection.bar.height + Theme.pad(12) - layout.cardY + Theme.pad(10)
                // A Flickable keeps its position when the margin grows.
                onTopMarginChanged: if (currentIndex < columns) contentY = originY - topMargin
                bottomMargin: gridSection.bottomStrip.height + Theme.pad(8)
                preferredHighlightBegin: topMargin + Theme.px(10)
                preferredHighlightEnd: height - Theme.px(80)
                model: gridSection.keys
                items: gridSection.page.gridItems
                showNew: true
                showFavorite: gridSection.page.gridCategory !== "favorites"
                shineActive: gridSection.page.browsing
                onOpened: (card) => app.openCard(card)
                onUpFromTop: gridSection.page.tabsFocus.forceActiveFocus()
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_F2) { gridSection.page.openOptions(2); e.accepted = true }
                    else if (e.key === Qt.Key_F1) { gridSection.page.openOptions(0); e.accepted = true }
                }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (w) => {
                    if (w.angleDelta.y > 0 && grid.atYBeginning) gridSection.page.leaveBrowse()
                    else w.accepted = false
                }
            }
        }
    }

    EmptyState {
        id: gridEmpty
        anchors.centerIn: parent
        anchors.verticalCenterOffset: gridSection.bar.height / 2
        visible: grid.titles === 0 && !gridSection.page.switching
        readonly property var opts: gridSection.page.gridOptionsNow
        readonly property string show: opts.show || (opts.hideWatched ? "unwatched" : "")
        readonly property bool narrowed: !!(opts.genres && opts.genres.length) || !!(opts.decades && opts.decades.length)
        readonly property bool filtered: show !== "" || narrowed
        readonly property string name: gridSection.page.categories[gridSection.page.categoryIndex(gridSection.page.category)].t
        art: show === "favorites" ? "heart" : filtered ? "search" : "folder"
        title: show === "favorites" ? qsTr("No favorites in %1").arg(name)
             : show === "unwatched" && !narrowed ? qsTr("All caught up in %1").arg(name)
             : filtered ? qsTr("Nothing matches these filters")
             : gridSection.page.category === "movies" ? qsTr("No movies yet")
             : gridSection.page.category === "shows" ? qsTr("No series yet")
             : qsTr("Nothing in Other yet")
        message: show === "favorites" ? qsTr("Hold A on a title, then choose Add to favorites.")
               : show === "unwatched" && !narrowed ? qsTr("You've watched everything here.")
               : filtered ? ""
               : gridSection.page.category === "other"
                 ? qsTr("Hold A on a title, then choose Move to category.\nOr set a folder to Other in Settings.")
                 : qsTr("Add a folder with videos in Settings.")
        actionText: filtered ? qsTr("Clear filters") : ""
        Keys.onUpPressed: gridSection.page.tabsFocus.forceActiveFocus()
        Keys.onEscapePressed: gridSection.page.tabsFocus.forceActiveFocus()
        onAction: {
            const o = { sort: opts.sort, reverse: opts.reverse }
            if (!o.sort) delete o.sort
            if (!o.reverse) delete o.reverse
            settings.setGridOptions(gridSection.page.category, o)
                // Now, not when the options' timer fires.
            gridSection.page.reloadNow()
            gridSection.page.tabsFocus.forceActiveFocus()
        }
    }
}
