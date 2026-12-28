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
    readonly property Item plusItem: plus
    readonly property Flickable tabsView: tabs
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
            onHeld: catBar.page.openOptions("")
        }
        Keys.onReturnPressed: (e) => tabHold.pressed(e)
        Keys.onEnterPressed: (e) => tabHold.pressed(e)
        Keys.onReleased: (e) => tabHold.keyReleased(e)
        Keys.onLeftPressed: if (catBar.page.tabIndex > 0) catBar.page.stepTab(-1); else catBar.page.menuBtn.forceActiveFocus()
        Keys.onRightPressed: if (catBar.page.tabIndex < catBar.page.tabs.length - 1) catBar.page.stepTab(1); else plus.forceActiveFocus()
    }
    readonly property bool glyphsShown: page.browsing && app.hintsShown && Theme.modalsOpen === 0 && !keyInjector.mouseActive
    // The shoulder buttons keep their room, or the row would jump when their hints show.
    readonly property real leftEdge: page.menuBox.x + page.menuRoom + leftGlyph.width + 2 * Theme.pad(8)
    readonly property real rightEdge: width - Theme.gutter - rightGlyph.width - Theme.pad(8)
    // The tabs stay where they are when the plus shows its name.
    readonly property real plusRoom: Theme.pad(8) + plus.height
    readonly property real plusEdge: rightEdge - Theme.pad(8) - plus.openWidth
    // The row clips, and the ring of a hold is drawn outside the tab.
    readonly property int ringRoom: Theme.even(Theme.px(4))
    ButtonGlyph {
        id: leftGlyph
        opacity: catBar.glyphsShown ? 1 : 0
        btn: "LB"
        anchors { right: tabs.left; rightMargin: Theme.pad(8) - catBar.ringRoom; verticalCenter: barBody.verticalCenter }
    }
    ButtonGlyph {
        id: rightGlyph
        opacity: catBar.glyphsShown ? 1 : 0
        btn: "RB"
        anchors { left: plus.right; leftMargin: Theme.pad(8); verticalCenter: barBody.verticalCenter }
    }
    Flickable {
        id: tabs
        visible: catBar.featuredRow.count > 0
        opacity: catBar.page.rowIn
        transform: Translate { y: catBar.page.rowStep }
        // Even, so centred it stays on whole pixels.
        width: Math.min(Theme.even(contentWidth), 2 * Math.floor((catBar.plusEdge - catBar.leftEdge) / 2) + 2 * catBar.ringRoom)
        height: Theme.controlH + 2 * catBar.ringRoom
        x: Math.max(catBar.leftEdge - catBar.ringRoom, Math.min(Math.round((catBar.width - width - catBar.plusRoom) / 2), Math.floor(catBar.plusEdge + catBar.ringRoom - width)))
        anchors.verticalCenter: barBody.verticalCenter
        contentWidth: tabRow.width + 2 * catBar.ringRoom
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width
        clip: true
        layer.enabled: edges.active
        layer.effect: edges.effect
        function show(glide) {
            const it = pills.itemAt(catBar.page.tabIndex)
            if (!it) return
            const peek = Math.max(0, Math.min(edges.fade + Theme.px(16), (width - it.width) / 2))
            const left = tabRow.x + it.x
            const want = Math.max(left + it.width + peek - width, Math.min(contentX, left - peek))
            const to = Math.max(0, Math.min(contentWidth - width, want))
            travel.stop()
            if (!glide) { contentX = to; return }
            travel.to = to
            travel.start()
        }
        NumberAnimation { id: travel; target: tabs; property: "contentX"; duration: Theme.move(Theme.dur.travel); easing.type: Theme.enterEasing }
        onWidthChanged: Qt.callLater(show, false)
        onContentWidthChanged: Qt.callLater(show, false)
        Connections { target: catBar.page; function onTabIndexChanged() { tabs.show(true) } }

        Row {
            id: tabRow
            x: catBar.ringRoom
            y: catBar.ringRoom
            spacing: Theme.pad(10)
            Repeater {
                id: pills
                model: catBar.page.tabKeys
                TabPill {
                    id: tabPill
                    required property int index
                    readonly property var tab: catBar.page.tabs[index] || ({ id: "" })
                    label: Theme.tabName(tab)
                    maxLabelWidth: Theme.px(260)
                    count: catBar.page.counts[tab.id] !== undefined ? String(catBar.page.counts[tab.id]) : ""
                    sel: catBar.page.tab === tab.id
                    lit: sel && tabsFocus.activeFocus
                    selFill: catBar.page.browsing
                    pressedLook: tabMouse.pressedLook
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
                        holdText: !catBar.page.browsing ? "" : tabPill.tab.id === "all" ? qsTr("Sort") : qsTr("Edit collection")
                        function go() {
                            if (!catBar.page.browsing) catBar.page.enterBrowse(tabPill.tab.id)
                            else { catBar.page.setTab(tabPill.tab.id); tabsFocus.forceActiveFocus() }
                        }
                        onClicked: go()
                        onHeld: { go(); catBar.page.openOptions("") }
                    }
                }
            }
        }
    }
    EdgeMask { id: edges; view: tabs }
    Button {
        id: plus
        visible: tabs.visible
        opacity: tabs.opacity
        transform: Translate { y: catBar.page.rowStep }
        anchors { left: tabs.right; leftMargin: Theme.pad(8) - catBar.ringRoom; verticalCenter: barBody.verticalCenter }
        text: qsTr("New collection")
        icon.name: "libraryPlus"
        quiet: true
        revealLabel: true
        onActivated: catBar.page.openAddTab()
        Keys.onLeftPressed: if (catBar.page.browsing) tabsFocus.forceActiveFocus()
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
        if (catBar.page.browsing && e.key === Qt.Key_F2) { catBar.page.openOptions("show"); e.accepted = true }
    }
}
