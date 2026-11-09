pragma ComponentBehavior: Bound
import QtQuick

// Home's category bar: Search, the category tabs (with L1 / R1 at their
// ends), Settings. It peeks below the featured row and sticks to the top
// while browsing. Hold A on a tab (or a long press) opens Sort & filter.
FocusScope {
    id: catBar
    property var page                  // Home
    property ListView featuredRow
    property GridView gridView
    property Item emptyNotice          // the empty library notice
    property Item blurSource           // what the frosted bar blurs: the grid
    property EmptyState gridEmptyNotice   // an empty category
    readonly property Item tabsItem: tabsFocus
    readonly property Item searchItem: searchBtn
    z: 2                       // over the grid, which scrolls under it
    width: parent.width
    // TV safe area: room on the side of the screen edge, below the
    // bar on the hero screen, above it while browsing (barBody moves).
    readonly property real edgeRoom: Math.max(0, Theme.safeY - Theme.px(12))
    height: Theme.px(68) + edgeRoom
    Item {
        id: barBody
        width: parent.width
        height: Theme.px(68)
        y: catBar.page.browsing ? catBar.edgeRoom : 0
        Behavior on y { NumberAnimation { duration: Theme.move(380); easing.type: Easing.OutCubic } }
    }

    // Frosted while browsing: the grid shows through, blurred. The
    // grid section starts at the bar's top, so the bar's area in it
    // is simply its own size.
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
    // Focus target for the tabs (◀▶ switch category; past the first
    // goes to Search, past the last to Settings).
    Item {
        id: tabsFocus
        focus: true
        // A goes down to the grid; held, it opens Sort & filter for
        // this category (hold = more options, as on a cover).
        HoldAction {
            id: tabHold
            scope: tabsFocus
            onTap: if (catBar.gridView.count > 0) catBar.gridView.forceActiveFocus()
            onHeld: catBar.page.openOptions(0)
        }
        Keys.onReturnPressed: (e) => tabHold.pressed(e)
        Keys.onEnterPressed: (e) => tabHold.pressed(e)
        Keys.onReleased: (e) => tabHold.keyReleased(e)
        Keys.onLeftPressed: {
            if (catBar.page.categoryIndex(catBar.page.category) > 0) catBar.page.switchCategory(-1)
            else searchBtn.forceActiveFocus()
        }
        Keys.onRightPressed: {
            if (catBar.page.categoryIndex(catBar.page.category) < catBar.page.categories.length - 1) catBar.page.switchCategory(1)
            else settingsBtn.forceActiveFocus()
        }
    }
    // Search at the left end of the bar, Settings at the right: always
    // there, on the hero screen and while browsing.
    Button {
        id: searchBtn
        x: Theme.gutter
        anchors.verticalCenter: barBody.verticalCenter
        text: qsTr("Search")
        icon: "search"
        // Y is Search on the hero screen; while browsing it sorts.
        hint: catBar.page.browsing ? "" : "Y"
        hintOnDemand: true
        flat: true
        subtle: true   // least important in the bar: the categories lead
        onActivated: app.openSearch()
        Keys.onRightPressed: { if (tabs.visible) tabsFocus.forceActiveFocus(); else settingsBtn.forceActiveFocus() }
    }
    Button {
        id: settingsBtn
        anchors { right: parent.right; rightMargin: Theme.gutter; verticalCenter: barBody.verticalCenter }
        text: qsTr("Settings")
        icon: "settings"
        hint: "VIEW"
        hintOnDemand: true
        flat: true
        subtle: true
        onActivated: app.openSettings()
        Keys.onLeftPressed: { if (tabs.visible) tabsFocus.forceActiveFocus(); else searchBtn.forceActiveFocus() }
        // Without a working TMDB key there are no posters, backdrops or
        // descriptions: a red dot on the gear says Settings needs a look.
        // Not while checking or offline (the key may be fine).
        Rectangle {
            id: keyBadge
            readonly property bool shown: library.tmdbKeyStatus === "none" || library.tmdbKeyStatus === "invalid"
            // On the gear's top-right corner (inside the button, which clips).
            x: Theme.px(28)
            y: Theme.px(8)
            width: Theme.px(10)
            height: width
            radius: width / 2
            color: Theme.danger
            border.width: Theme.px(2)
            border.color: Theme.bg   // keeps it apart from the gear and the art behind
            visible: opacity > 0
            opacity: shown ? 1 : 0
            scale: shown || Theme.reduceMotion ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: keyBadge.shown ? 150 : 100 } }
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
    }
    // L1 / R1 at the ends of the tabs, as in Steam.
    ButtonGlyph {
        visible: catBar.page.browsing && app.hintsShown && !keyInjector.mouseActive
        btn: "LB"
        anchors { right: tabs.left; rightMargin: Theme.px(16); verticalCenter: barBody.verticalCenter }
    }
    ButtonGlyph {
        visible: catBar.page.browsing && app.hintsShown && !keyInjector.mouseActive
        btn: "RB"
        anchors { left: tabs.right; leftMargin: Theme.px(16); verticalCenter: barBody.verticalCenter }
    }
    Row {
        id: tabs
        visible: catBar.featuredRow.count > 0
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: barBody.verticalCenter }
        spacing: Theme.px(10)
        Repeater {
            model: catBar.page.categories
            TabPill {
                id: tabPill
                required property var modelData
                label: modelData.t
                // Empty categories show no number.
                count: catBar.page.counts[modelData.k] > 0 ? catBar.page.counts[modelData.k] : ""
                sel: catBar.page.category === modelData.k
                lit: sel && tabsFocus.activeFocus
                selFill: catBar.page.browsing
                hovered: tabMouse.containsMouse && app.hoverAt(tabMouse)
                pressedLook: tabMouse.pressedLook
                caps: true
                fontSize: Theme.px(17)
                height: Theme.px(44)
                padding: Theme.px(44)
                // Hold A on the lit tab, or press and hold it: the accent
                // draws round the pill and Sort & filter opens.
                HoldRing {
                    radius: tabPill.radius
                    active: (tabPill.lit && tabHold.down) || (tabMouse.pressedLook)
                }
                HoldMouseArea {
                    id: tabMouse
                    anchors.fill: parent
                    onClicked: {
                        if (!catBar.page.browsing) catBar.page.enterBrowse(modelData.k)
                        else { catBar.page.setCategory(modelData.k); tabsFocus.forceActiveFocus() }
                    }
                    onHeld: {
                        if (!catBar.page.browsing) catBar.page.enterBrowse(modelData.k)
                        else { catBar.page.setCategory(modelData.k); tabsFocus.forceActiveFocus() }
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
    Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; if (catBar.page.browsing && catBar.gridView.count > 0) catBar.gridView.forceActiveFocus() }
    Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; if (catBar.page.browsing && catBar.gridView.count > 0) catBar.gridView.forceActiveFocus() }
    Keys.onPressed: (e) => {
        // On the hero screen Y is Search (Home's own handler), not Sort.
        if (!catBar.page.browsing) return
        if (e.key === Qt.Key_F2) { catBar.page.openOptions(2); e.accepted = true }        // X: filter
        else if (e.key === Qt.Key_F1) { catBar.page.openOptions(0); e.accepted = true }   // Y: sort
    }
}
