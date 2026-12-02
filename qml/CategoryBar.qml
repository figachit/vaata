pragma ComponentBehavior: Bound
import QtQuick

// Home's category bar: the category tabs, centred (L1 / R1 at their ends). It peeks below the featured row and sticks to the top while browsing. Hold A on a category, or a long press, opens Sort & filter. Search and Settings are Home's corners; ◀ past the first category and ▶ past the last reach them.
FocusScope {
    id: catBar
    property var page                  // Home
    property ListView featuredRow
    property GridView gridView
    property Item emptyNotice          // the empty library notice
    property Item blurSource           // what the frosted bar blurs: the grid
    property EmptyState gridEmptyNotice   // an empty category
    readonly property Item tabsItem: tabsFocus
    z: 2                       // over the grid, which scrolls under it
    width: parent.width
    // TV safe area: room from the screen edge. Below the bar on the hero screen, above it while browsing (barBody moves).
    readonly property real edgeRoom: Math.max(0, Theme.safeY - Theme.px(12))
    height: Theme.px(68) + edgeRoom
    Item {
        id: barBody
        width: parent.width
        height: Theme.px(68)
        y: catBar.page.browsing ? catBar.edgeRoom : 0
        Behavior on y { NumberAnimation { duration: Theme.move(380); easing.type: Easing.OutCubic } }
    }

    // Frosted while browsing: the grid shows through, blurred. The grid starts at the bar's top, so the bar's area in it is its own size.
    GlassPanel {
        anchors.fill: parent
        sourceItem: catBar.blurSource
        sourceRect: Qt.rect(0, 0, catBar.width, catBar.height)
        opacity: catBar.page.browsing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: (w) => {
            if (w.angleDelta.y > 0 && catBar.page.browsing) catBar.page.leaveBrowse()
            else if (w.angleDelta.y < 0 && !catBar.page.browsing) catBar.page.enterBrowse()
        }
    }
    // Focus target for the tabs: ◀▶ switch category; past the first goes to Search, past the last to Settings.
    Item {
        id: tabsFocus
        focus: true
        // A goes down to the grid; held, it opens Sort & filter for this category.
        HoldAction {
            id: tabHold
            scope: tabsFocus
            onTap: {
                if (catBar.gridView.count > 0) catBar.gridView.forceActiveFocus()
                else if (catBar.page.browsing && catBar.gridEmptyNotice.actionText !== "") catBar.gridEmptyNotice.forceActiveFocus()   // as ▼
            }
            onHeld: catBar.page.openOptions(0)
        }
        Keys.onReturnPressed: (e) => tabHold.pressed(e)
        Keys.onEnterPressed: (e) => tabHold.pressed(e)
        Keys.onReleased: (e) => tabHold.keyReleased(e)
        Keys.onLeftPressed: {
            if (catBar.page.categoryIndex(catBar.page.category) > 0) catBar.page.switchCategory(-1)
            else if (catBar.page.searchable) catBar.page.searchBtn.forceActiveFocus()
        }
        Keys.onRightPressed: {
            if (catBar.page.categoryIndex(catBar.page.category) < catBar.page.categories.length - 1) catBar.page.switchCategory(1)
            else catBar.page.settingsBtn.forceActiveFocus()
        }
    }
    // L1 / R1 at the ends of the tabs, as in Steam.
    ButtonGlyph {
        visible: catBar.page.browsing && app.hintsShown && !keyInjector.mouseActive
        btn: "LB"
        anchors { right: tabs.left; rightMargin: Theme.gap(16); verticalCenter: barBody.verticalCenter }
    }
    ButtonGlyph {
        visible: catBar.page.browsing && app.hintsShown && !keyInjector.mouseActive
        btn: "RB"
        anchors { left: tabs.right; leftMargin: Theme.gap(16); verticalCenter: barBody.verticalCenter }
    }
    Row {
        id: tabs
        visible: catBar.featuredRow.count > 0
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: barBody.verticalCenter }
        spacing: Theme.pad(10)
        Repeater {
            model: catBar.page.categories
            TabPill {
                id: tabPill
                required property var modelData
                label: modelData.t
                // Empty categories show no number.
                count: catBar.page.totals[modelData.k] > 0
                       ? (catBar.page.filtered[modelData.k] ? catBar.page.counts[modelData.k] + "/" + catBar.page.totals[modelData.k] : String(catBar.page.counts[modelData.k]))
                       : ""
                sel: catBar.page.category === modelData.k
                lit: sel && tabsFocus.activeFocus
                selFill: catBar.page.browsing
                hovered: tabMouse.containsMouse && app.hoverAt(tabMouse)
                pressedLook: tabMouse.pressedLook
                caps: true
                chip: true   // the number in its own solid chip, as on season tabs: readable over any backdrop
                fontSize: Theme.fontBody
                height: Theme.controlH
                padding: Theme.space(44)
                // Hold A on the lit tab, or press and hold it: the accent
                // draws round the pill and Sort & filter opens.
                HoldRing {
                    radius: tabPill.radius
                    active: (tabPill.lit && tabHold.down) || (tabMouse.pressedLook)
                    delay: tabPill.lit && tabHold.down ? Theme.ringDelay : Theme.mouseRingDelay
                }
                HoldMouseArea {
                    id: tabMouse
                    anchors.fill: parent
                    clickText: qsTr("Show")
                    holdText: catBar.page.browsing ? qsTr("Sort and filter") : ""
                    onClicked: {
                        if (!catBar.page.browsing) catBar.page.enterBrowse(tabPill.modelData.k)
                        else { catBar.page.setCategory(tabPill.modelData.k); tabsFocus.forceActiveFocus() }
                    }
                    onHeld: {
                        if (!catBar.page.browsing) catBar.page.enterBrowse(tabPill.modelData.k)
                        else { catBar.page.setCategory(tabPill.modelData.k); tabsFocus.forceActiveFocus() }
                        catBar.page.openOptions(0)
                    }
                }
            }
        }
    }
    Keys.onUpPressed: {
        if (catBar.page.browsing) catBar.page.leaveBrowse()
        else if (catBar.featuredRow.count > 0) catBar.featuredRow.forceActiveFocus()
        else catBar.emptyNotice.forceActiveFocus()
    }
    Keys.onDownPressed: {
        if (catBar.page.browsing && catBar.gridView.count > 0) catBar.gridView.forceActiveFocus()
        else if (catBar.page.browsing && catBar.gridEmptyNotice.actionText !== "") catBar.gridEmptyNotice.forceActiveFocus()
    }
    Keys.onPressed: (e) => {
        // On the hero screen Y is Search (Home's own handler), not Sort.
        if (!catBar.page.browsing) return
        if (e.key === Qt.Key_F2) { catBar.page.openOptions(2); e.accepted = true }
        else if (e.key === Qt.Key_F1) { catBar.page.openOptions(0); e.accepted = true }
    }
}
