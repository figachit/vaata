import QtQuick

// Home's poster grid for the chosen category, under the category bar, or
// what to do when it has nothing to show (empty, or filtered to nothing).
// A category change slides the grid out and the new one in (Home's
// switchAnim moves the holder).
Item {
    id: gridSection
    property var page             // Home
    property ListView featuredRow
    property Item bar             // the category bar, which the grid scrolls under
    property Item bottomStrip     // the hints strip, which the last row clears
    property ListModel keys       // the grid's keys (see Theme.syncKeys)
    readonly property CoverGrid gridView: grid
    readonly property Item holder: gridHolder
    readonly property EmptyState emptyNotice: gridEmpty
    // From the category bar's top to the bottom of the screen: the
    // grid scrolls under the bar (and under the hint bar), its
    // margins keep the first and last rows clear of them.
    y: gridSection.bar.y
    width: parent.width
    height: gridSection.page.height
    clip: true
    visible: gridSection.featuredRow.count > 0 && gridSection.page.gridShown

    // Away from the grid the bar is clear over the backdrop, and a
    // grid left scrolled would show its rows through it: the grid
    // is cut off below the bar then, and runs under it (for the
    // frosted copy) only while browsing.
    Item {
        id: gridClip
        y: gridSection.page.browsing ? 0 : gridSection.bar.height
        Behavior on y { NumberAnimation { duration: Theme.move(300); easing.type: Easing.OutCubic } }
        width: parent.width
        height: parent.height - y
        clip: true

        Item {
            id: gridHolder
            y: -gridClip.y
            width: parent.width
            height: gridSection.height

            CoverGrid {
                id: grid
                span: gridHolder.width - Theme.gutter * 2
                anchors { top: parent.top; bottom: parent.bottom }
                topMargin: gridSection.bar.height + Theme.px(12) - layout.cardY + Theme.px(10)
                // A Flickable keeps its position when the margin grows (the TV
                // safe area turning on): on the first row, keep it in view.
                onTopMarginChanged: if (currentIndex < columns) contentY = originY - topMargin
                bottomMargin: gridSection.bottomStrip.height + Theme.px(8)   // the last row clears the bottom strip
                preferredHighlightBegin: topMargin + Theme.px(10)
                preferredHighlightEnd: height - Theme.px(80)
                model: gridSection.keys
                items: gridSection.page.gridItems
                showNew: true
                shineActive: gridSection.page.browsing
                onOpened: (card) => app.openCard(card)
                onUpFromTop: gridSection.page.tabsFocus.forceActiveFocus()
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_F2) { gridSection.page.openOptions(2); e.accepted = true }        // X: filter (as in Steam)
                    else if (e.key === Qt.Key_F1) { gridSection.page.openOptions(0); e.accepted = true }   // Y: sort
                }
            }
            // Wheel up at the top of the grid goes back to the gridSection.featuredRow.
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

    // Nothing in this category: because of its filters (say which,
    // offer to clear them), or truly empty.
    EmptyState {
        id: gridEmpty
        anchors.centerIn: parent
        anchors.verticalCenterOffset: gridSection.bar.height / 2
        visible: grid.count === 0 && !gridSection.page.switching
        readonly property var opts: gridSection.page.gridOptionsNow
        readonly property string show: opts.show || (opts.hideWatched ? "unwatched" : "")
        readonly property bool filtered: show !== "" || !!opts.genre || !!opts.decade
        readonly property string name: gridSection.page.categories[gridSection.page.categoryIndex(gridSection.page.category)].t
        art: show === "favorites" ? "heart" : filtered ? "search" : "folder"
        title: show === "favorites" ? qsTr("No favorites in %1").arg(name)
             : show === "unwatched" && !opts.genre && !opts.decade ? qsTr("All caught up in %1").arg(name)
             : filtered ? qsTr("Nothing matches these filters")
             : qsTr("Nothing here yet")
        message: show === "favorites" ? qsTr("Hold A on a title and choose Add to favorites, or use ♥ on its page.")
               : show === "unwatched" && !opts.genre && !opts.decade ? qsTr("You've watched everything here.")
               : filtered ? ""
               : gridSection.page.category === "other"
                 ? qsTr("Hold A on a title and choose Move to category, or set a library folder's type to Other in Settings.")
                 : ""
        actionText: filtered ? qsTr("Clear filters") : ""
        Keys.onUpPressed: gridSection.page.tabsFocus.forceActiveFocus()
        Keys.onEscapePressed: gridSection.page.tabsFocus.forceActiveFocus()
        onAction: {
            // Keep the order; drop what narrows the list.
            var o = { sort: opts.sort, reverse: opts.reverse }
            if (!o.sort) delete o.sort
            if (!o.reverse) delete o.reverse
            settings.setGridOptions(gridSection.page.category, o)
            // Reload now (one press, nothing to wait for), not again
            // when the options' timer fires.
            gridSection.page.reloadNow()
            gridSection.page.tabsFocus.forceActiveFocus()
        }
    }
}
