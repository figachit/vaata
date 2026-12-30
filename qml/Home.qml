import QtQuick
import QtQuick.Controls as QQC

FocusScope {
    id: home
    readonly property int maxFeatured: 20
    property string section: ""
    property var sections: []   // [{ k, t, n }], only those with titles
    readonly property string sectionName: nameOf(section)
    readonly property int sectionTotal: { const s = sections.find(function(x) { return x.k === section }); return s ? s.n : 0 }
    function hasSection(k) { return sections.some(function(s) { return s.k === k }) }
    function nameOf(k) { const s = sections.find(function(x) { return x.k === k }); return s ? s.t : "" }
    property var tabs: []
    property string tab: "all"
    readonly property int tabIndex: Math.max(0, tabs.findIndex(function(t) { return t.id === tab }))
    property var featured: []
    property var gridItems: null
    property bool browsing: false
    property int slideDir: 1

    property var infoCard: null
    property var nextInfo: null
    property real infoIn: 1
    function handOff(c) {
        if (!c || c.type === "more" || !focusedCard) { infoCard = focusedCard; return }
        if (infoCard && Theme.cardKey(infoCard) === Theme.cardKey(c)) return
        nextInfo = c
        if (infoCard === null || !hero.animated) { infoSwap.stop(); infoCard = c; infoIn = 1; return }
        infoSwap.restart()
    }
    SequentialAnimation {
        id: infoSwap
        NumberAnimation { target: home; property: "infoIn"; to: 0; duration: Theme.beatOut; easing.type: Easing.InSine }
        ScriptAction { script: home.infoCard = home.nextInfo }
        NumberAnimation { target: home; property: "infoIn"; to: 1; duration: Theme.beatIn; easing.type: Theme.enterEasing }
    }
    property int lastRowIndex: 0

    readonly property bool onBrowseAll: !browsing && !!featured[row.currentIndex]
                                        && featured[row.currentIndex].type === "more"
    readonly property var backdropCard: focusedCard || (onBrowseAll ? featured[row.currentIndex - 1] || null : null)
    readonly property var focusedCard: browsing
        ? (grid.cardAt(grid.currentIndex) || null)
        : (row.currentIndex >= 0 && featured[row.currentIndex] && featured[row.currentIndex].type !== "more"
           ? featured[row.currentIndex] : null)

    // Fetched after a rest, so passing over covers fetches nothing.
    onFocusedCardChanged: pagePrefetch.restart()
    Timer {
        id: pagePrefetch
        interval: 180
        onTriggered: {
            const c = home.focusedCard
            if (c) library.prefetchArt([c.fanart || "", c.logo || "", c.poster || ""], true)
            ArtKeeper.keepPageCover(c)
        }
    }
    function backdropOf(c) { return c && c.type !== "more" ? (c.fanart || c.still || "") : "" }
    function neighbourBackdrops(at) {
        let out = []
        for (let i = at - 2; i <= at + 2; ++i)
            if (i !== at && i >= 0 && i < featured.length && backdropOf(featured[i]) !== "") out.push(backdropOf(featured[i]))
        return out
    }
    // Not on every library change: the check stats each drive.
    property list<string> absentDrives: []
    function readSections() {
        const n = library.gridCounts({ movies: {}, shows: {}, other: {} })
        sections = Theme.categories.filter(function(c) { return n[c.k] > 0 }).map(function(c) { return { k: c.k, t: c.t, n: n[c.k] } })
    }
    // While a new library fills, its first section can still change.
    function sectionToShow() {
        const chosen = hasSection(settings.homeSection)
        if (hasSection(section) && (chosen || !firstScan)) return section
        return chosen ? settings.homeSection : sections.length > 0 ? sections[0].k : ""
    }
    function enterSection(k) {
        section = k
        tab = settings.homeTabs[k] || "all"
        featured = []
        row.currentIndex = -1
        infoSwap.stop()
        infoCard = null
        gridStale = true
    }
    function refresh() {
        readSections()
        const to = sectionToShow()
        // A panel is about this section, and leaving would take its focus.
        stale = to !== section && section !== "" && Theme.modalsOpen > 0
        if (stale) return
        // A scan changes the library every 400 ms.
        if (!library.scanning) absentDrives = library.absentDrives()
        if (to !== section && !sectionAnim.running) {
            if (browsing) leaveBrowse()
            enterSection(to)
        }
        loadRow()
        refreshTabs()
        // Filling the hidden grid on each change of a scan would stall the page: enterBrowse() loads it.
        if (browsing) loadGrid(); else gridStale = true
        Qt.callLater(focusContent)
    }
    function loadRow() {
        const keep = row.currentIndex >= 0 && featured[row.currentIndex] ? Theme.cardKey(featured[row.currentIndex]) : ""
        const was = row.currentIndex
        const f = library.featured(maxFeatured, section)
        if (hasSection(section)) f.push({ type: "more", id: 0, title: qsTr("Browse all titles") })
        featured = f
        Theme.syncKeys(featuredKeys, f, Theme.cardKey)
        let art = []
        for (let k = 0; k < f.length; ++k) art.push(f[k].fanart || "", f[k].still || "", f[k].logo || "", f[k].poster || "")
        library.prefetchArt(art)
        let at = -1
        const lp = app.lastPlayed
        for (let i = 0; lp && i < f.length; ++i)
            if ((lp.movie && f[i].type === "movie" && f[i].id === lp.movie)
                    || (lp.show && (f[i].showId === lp.show || (f[i].type === "show" && f[i].id === lp.show)))) { at = i; break }
        if (at >= 0) app.lastPlayed = null
        for (let j = 0; at < 0 && keep !== "" && j < f.length; ++j)
            if (Theme.cardKey(f[j]) === keep) at = j
        if (at < 0 && keep !== "") at = Math.max(0, Math.min(was, f.length - 2))
        row.currentIndex = at >= 0 ? at : Math.min(row.currentIndex < 0 ? 0 : row.currentIndex, row.count - 1)
        // positionViewAtIndex ignores the row's margins.
        if (at <= 0) row.contentX = row.originX - row.leftMargin
        else row.positionViewAtIndex(at, ListView.Contain)
    }
    property var gridOptionsNow: ({})
    property bool gridStale: true
    property string gridTab: ""   // tab moves first, while the old covers slide out
    function loadGrid(fromTop) {
        gridStale = false
        const now = section + "/" + tab
        const otherTab = gridTab !== now
        gridTab = now
        gridOptionsNow = tabs.length > 0 ? tabs[tabIndex].opts || {} : {}
        const filling = gridItems !== null && gridKeys.count < gridItems.count
        gridItems = library.gridList(section, gridOptionsNow)
        // Still filling: addGridRow brings the new list in.
        if (!otherTab && filling && gridKeys.count < gridItems.count) return
        if (!otherTab) Theme.syncViewKeys(grid, gridKeys, gridItems.keys)
        // An empty tab keeps the last covers, hidden: the next tab uses them again.
        else if (gridItems.count > 0) {
            if (gridKeys.count === 0) grid.artTo = 0
            if (gridKeys.count > 0 || Theme.reduceMotion) Theme.replaceKeyList(gridKeys, gridItems.keys)
            grid.currentIndex = 0
        }
        if (fromTop === true) Theme.toStart(grid)
    }
    // All the first covers at once would hold up the slide, so a row a frame.
    function addGridRow() {
        const rows = Math.floor(gridKeys.count / grid.columns) + 1
        const filled = rows * grid.cellHeight > grid.height + grid.cacheBuffer
        Theme.replaceKeyList(gridKeys, filled ? gridItems.keys : gridItems.keys.slice(0, rows * grid.columns))
    }
    FrameAnimation { running: home.gridItems !== null && gridKeys.count < home.gridItems.count; onTriggered: home.addGridRow() }
    property var discovered: ({})
    function discover(card) {
        const key = Theme.cardKey(card)
        if (discovered[key]) return
        discovered[key] = true
        library.markSeen(card.type === "show" ? "show" : "movie", card.id)
        gridStale = true
    }
    property var counts: ({})
    property bool anyFavorites: false
    // A new tab without a filter goes away again when its panel closes.
    property string newTab: ""
    function refreshTabs() {
        const c = library.tabCounts(section, settings.tabs(section).concat([{ id: "?favorites", opts: { show: "favorites" } }]))
        anyFavorites = c["?favorites"] > 0
        counts = c
        readTabs()
    }
    function readTabs() {
        const list = settings.tabs(section).filter(function(t) {
            return anyFavorites || !t.opts || t.opts.show !== "favorites" || (gridOptions.shown && t.id === tab)
        })
        tabs = list
        Theme.syncKeys(tabKeys, list, function(t) { return t.id })
        if (list.some(function(t) { return t.id === tab })) return
        tab = "all"
        gridStale = true
    }
    function openOptions(row) {
        if (tabs.length > 0) gridOptions.show(section, tab, row, grid.activeFocus ? grid : tabsFocus)
    }
    function openAddTab() { arriveNow(); addTabPanel.open(section, home.Window.activeFocusItem) }
    function addTab(opts) {
        const list = settings.tabs(section)
        let n = 1
        while (list.some(function(t) { return t.id === "t" + n })) ++n
        settings.setTabs(section, list.concat([{ id: "t" + n, opts: opts }]))
        refreshTabs()
        if (browsing) setTab("t" + n); else enterBrowse("t" + n)
        tabsFocus.forceActiveFocus()
        if (Object.keys(opts).length > 0) return
        newTab = tab
        openOptions("show")
    }
    function removeTab(id) {
        // First, or the tab would be gone before the slide to the next one.
        if (tab === id) setTab((tabs[tabIndex + 1] || tabs[tabIndex - 1]).id)
        settings.setTabs(section, settings.tabs(section).filter(function(t) { return t.id !== id }))
        tabsFocus.forceActiveFocus()
    }
    function optionsClosed() {
        const made = tabs[tabIndex]
        if (newTab !== "" && newTab === tab && Object.keys(made.opts || {}).every(function(k) { return k === "sort" || k === "reverse" }))
            removeTab(newTab)
        newTab = ""
        refreshTabs()
        if (browsing && gridStale) loadGrid(true)
    }
    function openMenu() { sideMenu.open(home.Window.activeFocusItem) }
    function goSection(k) {
        settings.homeSection = k
        if (browsing) leaveBrowse()
        if (k === (goingTo || section)) return
        goingTo = k
        const at = function(key) { return sections.findIndex(function(s) { return s.k === key }) }
        stepDir = at(k) > at(section) ? 1 : -1
        readyWait.stop()
        rowBack.stop()
        sectionAnim.restart()
    }
    function arrive() {
        enterSection(hasSection(goingTo) ? goingTo : sectionToShow())
        goingTo = ""
        loadRow()
        infoCard = focusedCard
        rowStep = Theme.reduceMotion ? 0 : stepDir * Theme.px(64)
        refreshTabs()
        hero.swap()
        readyWait.ticks = 0
        readyWait.start()
    }
    // What is pressed on the way to a section is meant for that one.
    function arriveNow() {
        if (goingTo === "") return false
        sectionAnim.stop()
        arrive()
        return true
    }
    property string goingTo: ""
    property real rowIn: 1
    // Down in the menu moves the page up, as if the sections lay below each other.
    property int stepDir: 1
    property real rowStep: 0
    SequentialAnimation {
        id: sectionAnim
        ParallelAnimation {
            NumberAnimation { target: home; property: "rowIn"; to: 0; duration: Theme.dur.exit }
            NumberAnimation { target: home; property: "rowStep"; to: Theme.reduceMotion ? 0 : -home.stepDir * Theme.px(32); duration: Theme.dur.exit; easing.type: Easing.InQuad }
        }
        ScriptAction { script: home.arrive() }
    }
    // The covers show together: nothing loading for two ticks, or 300 ms.
    Timer {
        id: readyWait
        property int ticks: 0
        property int quiet: 0
        interval: 30; repeat: true
        onRunningChanged: quiet = 0
        onTriggered: {
            quiet = ArtKeeper.pending === 0 ? quiet + 1 : 0
            if (quiet < 2 && ++ticks < 10) return
            stop()
            rowBack.start()
        }
    }
    ParallelAnimation {
        id: rowBack
        NumberAnimation { target: home; property: "rowIn"; to: 1; duration: Theme.dur.slide; easing.type: Theme.enterEasing }
        NumberAnimation { target: home; property: "rowStep"; to: 0; duration: Theme.dur.slide; easing.type: Theme.enterEasing }
    }
    readonly property bool onTop: QQC.StackView.status === QQC.StackView.Active
    property bool stale: false
    function catchUp() { if (onTop && stale && goingTo === "") refresh() }
    onOnTopChanged: catchUp()
    Connections {
        target: Theme
        function onModalsOpenChanged() { if (Theme.modalsOpen === 0) Qt.callLater(home.catchUp) }
    }
    Connections {
        target: library
        function onRevisionChanged() { if (home.onTop) home.refresh(); else home.stale = true }
    }
    Connections {
        target: settings
        // A held Left/Right changes options many times a second.
        function onTabsChanged() { home.readTabs(); optionsTimer.restart() }
    }
    Timer { id: optionsTimer; interval: 120; onTriggered: home.reloadNow() }
    function reloadNow() {
        optionsTimer.stop()
        const now = tabs[tabIndex].opts || {}
        const sliding = switchAnim.running && gridTab !== section + "/" + tab   // it loads the grid itself
        if (!sliding && JSON.stringify(now) !== JSON.stringify(gridOptionsNow)) loadGrid(true)
        refreshTabs()
    }
    readonly property string editText: tab === "all" ? qsTr("Sort") : qsTr("Edit collection")
    readonly property bool switching: switchAnim.running
    // Out of the window, Qt Quick would still process the covers every frame.
    readonly property bool heroShown: !browsing || content.y > -heroSection.height
    readonly property bool gridShown: browsing || content.y < 0
    Component.onCompleted: refresh()

    // Rows arrive async, but something must always hold focus.
    function focusContent() {
        if (!home.activeFocus || catBar.activeFocus || grid.activeFocus || gridEmpty.activeFocus || (drivePill.activeFocus && drivePill.visible) || (keyPill.activeFocus && keyPill.visible) || (updatePill.activeFocus && updatePill.visible) || menuBtn.activeFocus || newBtn.activeFocus) return
        if (row.count > 0) { if (!row.activeFocus) row.forceActiveFocus() }
        else if (!emptyState.activeFocus) emptyState.forceActiveFocus()
    }
    onActiveFocusChanged: if (activeFocus) Qt.callLater(focusContent)

    function enterBrowse(id) {
        if (!arriveNow() && id !== undefined && id !== tab) { keepTab(id); loadGrid(); grid.currentIndex = 0 }
        browsing = true
        if (gridStale) loadGrid()
        tabsFocus.forceActiveFocus()
    }
    function leaveBrowse() {
        // Cut under the dim, so no grid title flashes through.
        if (browsing) hero.cutNext()
        browsing = false
        infoSwap.stop()
        infoCard = focusedCard
        infoIn = 1
        if (row.count > 0) row.forceActiveFocus(); else emptyState.forceActiveFocus()
    }
    function stepTab(delta) { const t = tabs[tabIndex + delta]; if (t) setTab(t.id) }
    function keepTab(id) {
        tab = id
        settings.homeTabs = Object.assign({}, settings.homeTabs, { [section]: id })
    }
    function setTab(id) {
        if (id === tab && !switchAnim.running) return
        slideDir = tabs.findIndex(function(t) { return t.id === id }) > tabIndex ? 1 : -1
        keepTab(id)
        switchAnim.restart()
    }
    function openFeatured(card) {
        if (card.type === "more") enterBrowse("all")
        else app.openCard(card)
    }

    readonly property Item drivePill: notices.drive
    readonly property Item keyPill: notices.keyNotice
    readonly property Item updatePill: notices.updateNotice
    readonly property Item noticeFocus: notices.stops[notices.stops.length - 1] || null
    readonly property Item topNotice: notices.stops[0] || null
    readonly property Item tabsFocus: catBar.tabsItem
    readonly property real cornerY: catBar.edgeRoom + (Theme.px(68) - Theme.controlH) / 2
    readonly property Item menuBtn: menuButton
    readonly property Item menuBox: menuHolder
    // With its text, so the tabs don't move when it opens.
    readonly property real menuRoom: menuButton.openWidth
    readonly property Item newBtn: newButton
    readonly property real newRoom: newButton.openWidth
    readonly property bool searchable: sections.length > 0
    readonly property CoverGrid grid: gridSection.gridView
    readonly property Item gridHolder: gridSection.holder
    readonly property EmptyState gridEmpty: gridSection.emptyNotice

    ListModel { id: featuredKeys }
    ListModel { id: gridKeys }
    ListModel { id: keysOfTabs }
    readonly property ListModel tabKeys: keysOfTabs

    ImmersiveBackdrop {
        id: hero
        anchors.fill: parent
        card: home.backdropCard
        onArrived: (c) => home.handOff(c)
        dimmed: home.browsing || home.onBrowseAll
        dimLevel: home.browsing ? 0.88 : 0.45
        ahead: home.browsing ? [] : home.neighbourBackdrops(row.currentIndex)
    }
    Loader {
        anchors.fill: parent
        active: row.count === 0
        sourceComponent: DotScreen { style: settings.emptyStyle }
    }

    property bool firstScan: false
    Connections {
        target: library
        function onScanningChanged() {
            if (library.scanning) {
                if (row.count === 0) home.firstScan = true
            } else if (home.firstScan) {
                home.firstScan = false
                welcomeTimer.restart()
            }
        }
        // A drive coming back also empties then fills Home: not a new library.
        function onTitlesReturned() {
            home.firstScan = false
            welcomeTimer.stop()
        }
    }
    Timer {
        id: welcomeTimer
        interval: 600
        onTriggered: {
            const parts = home.sections.map(function(s) { return Theme.countText(s.k, s.n) })
            if (parts.length > 0) app.toast(qsTr("Added %1 to your library").arg(parts.join(", ")))
        }
    }

    Item {
        id: content
        width: parent.width
        height: heroSection.height + gridSection.height
        y: home.browsing ? -heroSection.height : 0
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.travelSlow); easing.type: Easing.OutCubic } }

        Item {
            id: heroSection
            visible: home.heroShown
            width: parent.width
            height: home.height - catBar.height

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (w) => { if (w.angleDelta.y < 0 && row.count > 0) home.enterBrowse() }
            }

            HomeNotices {
                id: notices
                page: home
                featuredRow: row
                rowsAbove: !home.browsing && hints.visible && hints.shown && open ? 1 : 0
                opacity: !home.browsing && hints.visible && hints.opacity > 0 && !notices.open ? 0 : 1
                Fade on opacity { duration: Theme.dur.change }
            }

            ImmersiveInfo {
                anchors { left: parent.left; leftMargin: Theme.gutter; bottom: row.top; bottomMargin: Theme.space(34) }
                width: Math.round(parent.width * 0.5)
                page: home
                featuredRow: row
                swapping: infoSwap.running
                opacity: home.rowIn
                transform: Translate { y: home.rowStep }
            }

            ImmersiveRow { id: row; page: home; backdrop: hero; model: featuredKeys; opacity: home.rowIn; transform: Translate { y: home.rowStep } }

            EmptyState {
                id: emptyState
                anchors.centerIn: parent
                visible: row.count === 0
                readonly property list<string> away: visible && !library.scanning ? home.absentDrives : []
                art: away.length > 0 ? "drive" : "library"
                title: library.scanning ? qsTr("Finding your titles…")
                     : away.length > 0 ? qsTr("%1 isn't plugged in").arg(away.join(", "))
                     : qsTr("Your library is empty")
                message: library.scanning ? qsTr("Titles appear as they're found; a big drive takes a minute.")
                       : away.length > 0 ? qsTr("Plug the drive back in to get your titles and watch progress.")
                       : qsTr("Add a folder with your movies or TV shows.\n%1 sorts the episodes for you.").arg(appName)
                actionText: library.scanning ? "" : away.length > 0 ? "" : qsTr("Add folder")
                focus: true
                onAction: app.openFolderPicker()
                Keys.onUpPressed: menuBtn.forceActiveFocus()
            }
        }

        CategoryBar {
            id: catBar
            y: heroSection.height
            page: home
            blurSource: gridSection
            featuredRow: row
            gridView: grid
            emptyNotice: emptyState
            gridEmptyNotice: gridEmpty
        }

        LibraryGrid {
            id: gridSection
            page: home
            featuredRow: row
            bar: catBar
            bottomStrip: bottomBar
            keys: gridKeys
        }
    }

    SequentialAnimation {
        id: switchAnim
        ParallelAnimation {
            NumberAnimation { target: gridHolder; property: "x"; to: -home.slideDir * home.width * 0.12; duration: Theme.move(Theme.dur.exit); easing.type: Easing.InCubic }
            NumberAnimation { target: gridHolder; property: "opacity"; to: 0; duration: Theme.dur.exit }
        }
        ScriptAction {
            script: {
                home.loadGrid()
                grid.currentIndex = 0
                grid.contentY = grid.originY - grid.topMargin
                gridHolder.x = Theme.reduceMotion ? 0 : home.slideDir * home.width * 0.12
            }
        }
        ParallelAnimation {
            NumberAnimation { target: gridHolder; property: "x"; to: 0; duration: Theme.move(Theme.dur.slide); easing.type: Easing.OutCubic }
            NumberAnimation { target: gridHolder; property: "opacity"; to: 1; duration: Theme.dur.slide }
        }
    }

    GridOptions {
        id: gridOptions
        z: 50
        order: home.tabs.map(function(t) { return t.id }).slice(1)
        onRenameWanted: nameDialog.ask(qsTr("Name of the collection"), Theme.tabName(gridOptions.tab), function(name) { gridOptions.rename(name.trim()) }, gridOptions.rowList)
        onRemoveWanted: {
            if (home.tab !== gridOptions.tab.id) return
            home.removeTab(gridOptions.tab.id)
            app.toast(qsTr("Removed %1").arg(Theme.tabName(gridOptions.tab)))
        }
        onAddWanted: home.openAddTab()
        onFinished: home.optionsClosed()
    }
    TextDialog { id: nameDialog; z: 60 }
    AddTab { id: addTabPanel; z: 50; onPicked: (opts) => home.addTab(opts) }
    SideMenu {
        id: sideMenu
        z: 50
        sections: home.sections
        current: home.goingTo || home.section
        onChosen: (key) => {
            if (key === "search") app.openSearch()
            else if (key === "settings") app.openSettings()
            else home.goSection(key)
        }
    }

    CornerShade { z: 2; x: 0; y: 0; on: (menuButton.look === "focus" || menuButton.look === "hover") && !home.browsing }
    Item {
        id: menuHolder
        z: 3
        x: Theme.gutter
        y: home.cornerY
        width: menuButton.width
        height: menuButton.height
        Button {
            id: menuButton
            text: home.goingTo !== "" ? home.nameOf(home.goingTo) : home.sectionName
            Accessible.name: text !== "" ? qsTr("Menu") + ", " + text : qsTr("Menu")
            icon.name: "menu"
            iconStroke: 2.4
            hint: home.browsing || Theme.modalsOpen > 0 ? "" : "VIEW"
            hintOnDemand: true
            quiet: home.browsing
            restFill: Theme.panel(0.45)
            dimResting: home.browsing
            revealLabel: true
            onActivated: home.openMenu()
            Keys.onLeftPressed: (e) => { if (!e.isAutoRepeat) home.openMenu() }
            Keys.onRightPressed: if (home.browsing) tabsFocus.forceActiveFocus(); else if (home.topNotice) home.topNotice.forceActiveFocus()
            Keys.onDownPressed: {
                if (home.browsing) tabsFocus.forceActiveFocus()
                else if (home.topNotice) home.topNotice.forceActiveFocus()
                else if (row.count > 0) row.forceActiveFocus()
                else emptyState.forceActiveFocus()
            }
        }
    }

    Item {
        z: 3
        visible: opacity > 0
        enabled: home.browsing
        opacity: home.browsing ? 1 : 0
        Fade on opacity { duration: Theme.dur.fade }
        x: home.width - Theme.gutter - width
        y: home.cornerY
        width: newButton.width
        height: newButton.height
        Button {
            id: newButton
            text: qsTr("New collection")
            icon.name: "libraryPlus"
            quiet: true
            revealLabel: true
            onActivated: home.openAddTab()
            Keys.onUpPressed: home.leaveBrowse()
            Keys.onLeftPressed: tabsFocus.forceActiveFocus()
            Keys.onDownPressed: tabsFocus.forceActiveFocus()
        }
    }

    GlassPanel {
        id: bottomBar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.hintStrip
        sourceItem: gridSection
        sourceRect: Qt.rect(0, gridSection.height - height, width, height)
        opacity: home.browsing && hints.shown ? 1 : 0
        Fade on opacity { duration: Theme.dur.fade }
    }
    Rectangle {
        visible: !home.browsing && hints.visible
        opacity: hints.opacity
        x: hints.x - Theme.pad(16)
        y: hints.y + Math.round((hints.height - height) / 2)
        width: hints.width + 2 * Theme.pad(16)
        height: Theme.pillH
        radius: height / 2
        color: Theme.glass
    }
    HintBar {
        id: hints
        x: home.browsing ? Theme.gutter : Math.round((parent.width - width) / 2)
        y: home.browsing ? bottomBar.y + Math.round((Theme.hintStrip - height) / 2)
           : menuHolder.y + Math.round((Theme.controlH - height) / 2)
        visible: home.browsing || row.activeFocus || (keyInjector.mouseActive && (app.mouseHints.length > 0 || hints.opacity > 0)) ||   // stays while it fades: between two tiles the pointer is over nothing
                (drivePill.activeFocus && drivePill.visible) || (keyPill.activeFocus && keyPill.visible) || (updatePill.activeFocus && updatePill.visible)
        hints: drivePill.activeFocus && drivePill.visible
               ? [{ btn: "A", text: qsTr("Dismiss") }, { btn: "B", text: qsTr("Back") }]
               : keyPill.activeFocus && keyPill.visible
               ? [{ btn: "A", text: qsTr("Open Settings") }, { btn: "B", text: qsTr("Back") }]
               : updatePill.activeFocus && updatePill.visible
               ? [{ btn: "A", text: notices.hidingUpdate ? qsTr("Hide") : qsTr("Open Settings") }, { btn: "B", text: qsTr("Back") }]
               : row.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "A", text: qsTr("More options"), hold: true }, { btn: "☰", text: qsTr("More options") }]
               : tabsFocus.activeFocus
               ? [{ btn: "A", text: qsTr("Show") }, { btn: "A", text: home.editText, hold: true }, { btn: "B", text: qsTr("Back") }]
               : newButton.activeFocus
               ? [{ btn: "A", text: qsTr("New collection") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Open") }, { btn: "A", text: qsTr("More options"), hold: true }, { btn: "☰", text: qsTr("More options") }, { btn: "X", text: home.editText }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_F1: case Qt.Key_Slash:
            if (searchable) app.openSearch()
            e.accepted = true; break
        case Qt.Key_F3: case Qt.Key_Menu: case Qt.Key_F10:
            if (!e.isAutoRepeat) openMenu()
            e.accepted = true; break
        case Qt.Key_Left:
            // Only a new press: a held Left stops at the first title.
            if (!row.activeFocus || e.isAutoRepeat) break
            openMenu(); e.accepted = true; break
        case Qt.Key_PageUp: case Qt.Key_PageDown:
            if (browsing) home.stepTab(e.key === Qt.Key_PageUp ? -1 : 1)
            else if (row.count > 0) home.enterBrowse()
            e.accepted = true; break
        case Qt.Key_Backspace:
        case Qt.Key_Escape: case Qt.Key_Back:
            // Holding B must not step back through everything, up to Quit.
            if (e.isAutoRepeat) { e.accepted = true; break }
            if (browsing) home.leaveBrowse()
            else if (!row.activeFocus && row.count > 0) row.forceActiveFocus()
            else app.confirmQuit()
            e.accepted = true; break
        default:
            const t = e.text
            if (searchable && Theme.startsSearch(t)) {
                app.openSearch(t); e.accepted = true
            }
        }
    }
}
