pragma ComponentBehavior: Bound
import QtQuick

FocusScope {
    id: catBar
    property var page
    property ListView featuredRow
    property CoverGrid gridView
    property Item emptyNotice
    property Item blurSource
    property EmptyState gridEmptyNotice
    readonly property Item tabsItem: tabsFocus
    z: 2
    width: parent.width
    readonly property real edgeRoom: Math.max(0, Theme.safeY - Theme.px(12))
    height: Theme.px(68) + edgeRoom
    Item {
        id: barBody
        width: parent.width
        height: Theme.px(68)
        y: catBar.page.browsing ? catBar.edgeRoom : 0
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.travelSlow); easing.type: Easing.OutCubic } }
    }

    GlassPanel {
        anchors.fill: parent
        sourceItem: catBar.blurSource
        sourceRect: Qt.rect(0, 0, catBar.width, catBar.height)
        opacity: catBar.page.browsing ? 1 : 0
        Fade on opacity { duration: Theme.dur.fadeSlow }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: (w) => {
            if (w.angleDelta.y > 0 && catBar.page.browsing) catBar.page.leaveBrowse()
            else if (w.angleDelta.y < 0 && !catBar.page.browsing) catBar.page.enterBrowse()
        }
    }
    Item {
        id: tabsFocus
        focus: true
        HoldAction {
            id: tabHold
            scope: tabsFocus
            onTap: {
                if (catBar.gridView.titles > 0) catBar.gridView.forceActiveFocus()
                else if (catBar.page.browsing && catBar.gridEmptyNotice.actionText !== "") catBar.gridEmptyNotice.forceActiveFocus()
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
                count: catBar.page.totals[modelData.k] > 0
                       ? (catBar.page.filtered[modelData.k] ? catBar.page.counts[modelData.k] + "/" + catBar.page.totals[modelData.k] : String(catBar.page.counts[modelData.k]))
                       : ""
                sel: catBar.page.category === modelData.k
                lit: sel && tabsFocus.activeFocus
                selFill: catBar.page.browsing
                pressedLook: tabMouse.pressedLook
                caps: true
                implicitHeight: Theme.controlH
                sidePadding: Theme.space(22)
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
        if (catBar.page.browsing && catBar.gridView.titles > 0) catBar.gridView.forceActiveFocus()
        else if (catBar.page.browsing && catBar.gridEmptyNotice.actionText !== "") catBar.gridEmptyNotice.forceActiveFocus()
    }
    Keys.onPressed: (e) => {
        if (!catBar.page.browsing) return
        if (e.key === Qt.Key_F2) { catBar.page.openOptions(2); e.accepted = true }
        else if (e.key === Qt.Key_F1) { catBar.page.openOptions(0); e.accepted = true }
    }
}
