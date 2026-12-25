import QtQuick
import QtQuick.Controls as QQC

// Home, in the style of Steam's Big Picture: the focused title's backdrop, one row (in progress and next-up first, then recently added, ending in Browse all), then a category bar and a poster grid.
FocusScope {
    id: home
    readonly property int maxFeatured: 20
    // The Favorites tab (an experiment) is there only while it is switched on and a title is a favorite (updateTabs).
    property bool hasFavorites: false
    readonly property var categories: Theme.homeCategories(hasFavorites)
    property var featured: []          // cards plus a trailing {type: "more"}
    property var gridItems: null   // the shown titles, kept in C++ (library.gridList)
    // The tab you were on, also after a restart (set once the page is made, see below: a binding would read the setting
    // that onCategoryChanged writes).
    property string category: ""
    onCategoryChanged: settings.homeCategory = category
    property bool browsing: false      // scrolled down to the grid
    property int slideDir: 1

    // The title text over the hero follows the backdrop (handOff), so picture and words change together.
    property var infoCard: null
    property var nextInfo: null
    property real infoIn: 1
    function handOff(c) {
        if (!c || c.type === "more" || !focusedCard) { infoCard = focusedCard; return }
        if (infoCard && Theme.cardKey(infoCard) === Theme.cardKey(c)) return
        nextInfo = c
        // A cut (see ImmersiveBackdrop.cutNext): the text changes with it, no animation.
        if (infoCard === null || !hero.animated) { infoSwap.stop(); infoCard = c; infoIn = 1; return }
        infoSwap.restart()
    }
    // On the backdrop's timeline (Theme.beat*): the old words go as the new
    // picture starts to fade in, the new ones arrive with it.
    SequentialAnimation {
        id: infoSwap
        NumberAnimation { target: home; property: "infoIn"; to: 0; duration: Theme.beatOut; easing.type: Easing.InSine }
        ScriptAction { script: home.infoCard = home.nextInfo }
        NumberAnimation { target: home; property: "infoIn"; to: 1; duration: Theme.beatIn; easing.type: Theme.enterEasing }
    }
    // Which way focus moved along the row, for the backdrop's direction.
    property int lastRowIndex: 0

        // Browse all is not a title: the previous backdrop stays, dimmed as in the grid it opens, and the text above the row says what the tile does.
    readonly property bool onBrowseAll: !browsing && row.currentIndex > 0 && !!featured[row.currentIndex]
                                        && featured[row.currentIndex].type === "more"
    readonly property var backdropCard: focusedCard || (onBrowseAll ? featured[row.currentIndex - 1] || null : null)
    readonly property var focusedCard: browsing
        ? (grid.cardAt(grid.currentIndex) || null)
        : (row.currentIndex >= 0 && featured[row.currentIndex] && featured[row.currentIndex].type !== "more"
           ? featured[row.currentIndex] : null)

    // A title focus rests on (a moment, as the backdrop waits): its page's pictures are fetched now, ahead of the rest, so
    // opening it doesn't wait for them. Passing over covers fetches nothing.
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
    function categoryIndex(k) { for (let i = 0; i < categories.length; ++i) if (categories[i].k === k) return i; return 0 }

    // Unplugged drives that hold titles. Read here, not on every library change: the check stats each drive.
    property list<string> absentDrives: []
    function refresh() {
        stale = false
        updateTabs()
        // Not during a scan: it changes the library every 400 ms, and the pill is hidden then. The scan's last change refreshes it.
        if (!library.scanning) absentDrives = library.absentDrives()
        // Titles move as the row is re-ordered, so keep focus on the same title. Back from playback, focus the title just played.
        const keep = row.currentIndex >= 0 && featured[row.currentIndex] ? Theme.cardKey(featured[row.currentIndex]) : ""
        const was = row.currentIndex
        const f = library.featured(maxFeatured)
        if (f.length > 0) f.push({ type: "more", id: 0, title: qsTr("Browse all titles") })
        featured = f
        Theme.syncKeys(featuredKeys, f, Theme.cardKey)
        // The featured row is the main view: all its pictures are fetched now, not when each tile is reached.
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
        // The focused title left the row (removed, watched through): the next one takes its place, or the last title when
        // it was the last (not Browse all).
        if (at < 0 && keep !== "") at = Math.max(0, Math.min(was, f.length - 2))
        row.currentIndex = at >= 0 ? at : Math.min(row.currentIndex < 0 ? 0 : row.currentIndex, row.count - 1)
        // positionViewAtIndex ignores the row's margins, so the first tile goes back to the gutter by hand.
        if (at === 0) row.contentX = row.originX - row.leftMargin
        else if (at > 0) row.positionViewAtIndex(at, ListView.Contain)
        // The grid is below the fold until browsing starts. Filling it on each change (a scan makes one every 400 ms) would stall the page: enterBrowse() loads it.
        if (browsing) loadGrid(); else gridStale = true
        refreshCounts()
        Qt.callLater(focusContent)
    }
    // Switching category only reloads the grid. The tab counts follow the library and the options, not the tab.
    // Sort and filter of the shown category (for its empty state).
    property var gridOptionsNow: ({})
    property bool gridStale: true   // the library changed since gridItems was read
    property string gridCategory: ""   // the tab gridItems was read for (category moves first, while the old covers slide out)
    // `fromTop`: the options changed, so the grid starts again from its first title (a library change keeps its place).
    function loadGrid(fromTop) {
        gridStale = false
        const otherTab = gridCategory !== category
        gridCategory = category
        gridOptionsNow = settings.gridOptions(category)
        gridItems = library.gridList(category, gridOptionsNow)
        if (!otherTab) Theme.syncViewKeys(grid, gridKeys, gridItems.keys)
        // An empty tab keeps the last one's covers, hidden (CoverGrid): the next tab uses them again.
        else if (gridItems.count > 0) {
            Theme.replaceKeyList(gridKeys, gridItems.keys)
            grid.currentIndex = 0
        }
        if (fromTop === true) Theme.toStart(grid)
    }
    // A new title looked at in the featured row (focused or hovered) counts as discovered, as in the grid: its outline and shine go. The grid reads the library again when it is entered, so its covers lose them too.
    property var discovered: ({})
    function discover(card) {
        const key = Theme.cardKey(card)
        if (discovered[key]) return
        discovered[key] = true
        library.markSeen(card.type === "show" ? "show" : "movie", card.id)
        gridStale = true
    }
    // Per tab: titles shown with its filters, all titles, and whether a filter (Show, Genre, Decade; sort is not one) is on. A filtered tab's chip reads "shown/total".
    property var counts: ({})
    property var totals: ({})
    property var filtered: ({})
    function refreshCounts() {
        let opts = {}, none = {}, on = {}
        for (let i = 0; i < categories.length; ++i) {
            let k = categories[i].k, o = settings.gridOptions(k)
            opts[k] = o
            none[k] = {}
            on[k] = !!(o.show || o.hideWatched || (o.genres && o.genres.length) || (o.decades && o.decades.length))
        }
        counts = library.gridCounts(opts)
        totals = library.gridCounts(none)
        filtered = on
    }
    // row 0: sort (Y), 2: Show filter (X)
    function openOptions(row) {
        const from = grid.activeFocus ? grid : tabsFocus
        gridOptions.show(category, categories[categoryIndex(category)].t, row, from)
    }
    // Library changes while another page is on top are caught up when this page is back.
    readonly property bool onTop: QQC.StackView.status === QQC.StackView.Active
    property bool stale: false
    onOnTopChanged: if (onTop && stale) refresh()
    Connections {
        target: library
        function onRevisionChanged() { if (home.onTop) home.refresh(); else home.stale = true }
    }
    // The tabs follow the library (the first or last favorite). Home starts on All, and goes
    // there when its tab is gone: never to Favorites, which is only where you put it.
    function hasTab(k) { return categories.some(function(c) { return c.k === k }) }
    function updateTabs() {
        hasFavorites = library.gridCounts({ "favorites": {} }).favorites > 0
        if (category !== "" && !hasTab(category)) {
            category = "all"
            grid.currentIndex = 0
        }
    }
    Connections {
        target: settings
        // A held ◀ ▶ in Sort & filter changes options many times a second: reload once it rests.
        function onGridOptionsChanged() { optionsTimer.restart() }
    }
    Timer { id: optionsTimer; interval: 120; onTriggered: home.reloadNow() }
    // Reloads now, cancelling the pending timer.
    function reloadNow() {
        optionsTimer.stop()
        loadGrid(true)
        refreshCounts()
    }
    // The grid slides out and in on a category change (switchAnim).
    readonly property bool switching: switchAnim.running
    // Each half of the page is drawn only while in the window or sliding through it. Qt Quick would still process the other half's covers every frame.
    readonly property bool heroShown: !browsing || content.y > -heroSection.height
    readonly property bool gridShown: browsing || content.y < 0
    Component.onCompleted: {
        updateTabs()   // first: the remembered tab may be Favorites
        category = hasTab(settings.homeCategory) ? settings.homeCategory : "all"
        refresh()
    }

    // Something inside the page must always hold focus (rows arrive async).
    function focusContent() {
        if (!home.activeFocus || catBar.activeFocus || grid.activeFocus || gridEmpty.activeFocus || (drivePill.activeFocus && drivePill.visible) || (keyPill.activeFocus && keyPill.visible) || settingsBtn.activeFocus || searchBtn.activeFocus) return
        if (row.count > 0) { if (!row.activeFocus) row.forceActiveFocus() }
        else if (!emptyState.activeFocus) emptyState.forceActiveFocus()
    }
    onActiveFocusChanged: if (activeFocus) Qt.callLater(focusContent)

    function enterBrowse(cat) {
        if (cat !== undefined && cat !== category) { category = cat; loadGrid(); grid.currentIndex = 0 }
        browsing = true
        if (gridStale) loadGrid()
        tabsFocus.forceActiveFocus()
    }
    function leaveBrowse() {
        // In the grid the backdrop follows the grid's title under the dim. Back on the row, the cut happens under the dim, so no grid title flashes through.
        if (browsing) hero.cutNext()
        browsing = false
        // The text too, without waiting for the picture to load.
        infoSwap.stop()
        infoCard = focusedCard
        infoIn = 1
        if (row.count > 0) row.forceActiveFocus(); else emptyState.forceActiveFocus()
    }
    function switchCategory(delta) {
        let i = categoryIndex(category) + delta
        if (i < 0 || i >= categories.length) return
        setCategory(categories[i].k)
    }
    function setCategory(k) {
        if (k === category && !switchAnim.running) return
        slideDir = categoryIndex(k) > categoryIndex(category) ? 1 : -1
        category = k           // the bar indicator moves at once
        switchAnim.restart()
    }
    function openFeatured(card) {
        if (card.type === "more") enterBrowse("all")
        else app.openCard(card)
    }

    readonly property Item drivePill: notices.drive
    readonly property Item keyPill: notices.keyNotice
    // The notice ▲ from the row reaches: the nearest, the key's (below the drive's), else the drive's.
    readonly property Item noticeFocus: keyPill.visible ? keyPill : drivePill.visible ? drivePill : null
    // ▼ from Search reaches the top one first (the drive's, above the key's).
    readonly property Item topNotice: drivePill.visible ? drivePill : keyPill.visible ? keyPill : null
    readonly property Item tabsFocus: catBar.tabsItem
    // Corner buttons sit at the same height on the hero and in the category bar. The bar is fixed, so cornerY is the one source.
    readonly property real cornerY: catBar.edgeRoom + (Theme.px(68) - Theme.controlH) / 2
    readonly property Item settingsBtn: gear   // Settings, top right (see gearBox)
    readonly property Item searchBtn: search   // Search, top left
    // Nothing to search in an empty library (or with every drive unplugged): the button and its keys go.
    readonly property bool searchable: row.count > 0
    readonly property CoverGrid grid: gridSection.gridView
    readonly property Item gridHolder: gridSection.holder
    readonly property EmptyState gridEmpty: gridSection.emptyNotice

    ListModel { id: featuredKeys }
    ListModel { id: gridKeys }

    ImmersiveBackdrop {
        id: hero
        anchors.fill: parent
        card: home.backdropCard
        // The title text changes with the picture (see infoCard).
        onArrived: (c) => home.handOff(c)
        dimmed: home.browsing || home.onBrowseAll
        // Browse all: a light dim, enough to say "not a title"; the grid's
        // is dark, for the covers on top of it.
        dimLevel: home.browsing ? 0.88 : 0.45
        // The featured row's neighbours, two each side (not while browsing the grid: its backdrops wait for focus).
        ahead: home.browsing ? [] : home.neighbourBackdrops(row.currentIndex)
    }
    // An empty library still looks like the app: the dot screen.
    Loader {
        anchors.fill: parent
        active: row.count === 0
        sourceComponent: DotScreen { style: settings.emptyStyle }
    }

    // The first scan of an empty library: once it is done, say what it found
    // (unfiltered counts, not the tabs', which follow each category's filters).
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
        // A drive coming back also empties then fills Home: that is a return (Main says so), not a new library.
        function onTitlesReturned() {
            home.firstScan = false
            welcomeTimer.stop()
        }
    }
    Timer {
        id: welcomeTimer
        interval: 600
        onTriggered: {
            const n = library.gridCounts({ movies: {}, shows: {}, other: {} })
            let movies = n.movies, shows = n.shows, other = n.other
            const parts = []
            if (movies > 0) parts.push(movies === 1 ? qsTr("1 movie") : qsTr("%1 movies").arg(movies))
            if (shows > 0) parts.push(shows === 1 ? qsTr("1 series") : qsTr("%1 series").arg(shows))
            if (other > 0) parts.push(other === 1 ? qsTr("1 other video") : qsTr("%1 other videos").arg(other))
            if (parts.length > 0) app.toast(qsTr("Added %1 to your library").arg(parts.join(", ")))
        }
    }

    // Everything that scrolls: hero section, category bar, grid.
    Item {
        id: content
        width: parent.width
        height: heroSection.height + gridSection.height
        y: home.browsing ? -heroSection.height : 0
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.travelSlow); easing.type: Easing.OutCubic } }

            // Immersive list: the backdrop, its info and the row
        Item {
            id: heroSection
            visible: home.heroShown
            width: parent.width
            height: home.height - catBar.height

            // Mouse wheel down here scrolls to the grid.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (w) => { if (w.angleDelta.y < 0 && row.count > 0) home.enterBrowse() }
            }

            // Scanning, offline, a drive away: top left (HomeNotices).
            HomeNotices {
                id: notices
                page: home
                featuredRow: row
                // Open with the hints showing: the hints come first, the notices under them.
                rowsAbove: !home.browsing && hints.visible && hints.shown && open ? 1 : 0
                // The hints take the notices' place at the top centre while they show (not over a notice that has the focus).
                opacity: !home.browsing && hints.visible && hints.opacity > 0 && !drivePill.activeFocus && !keyPill.activeFocus ? 0 : 1
                Fade on opacity { duration: Theme.dur.change }
            }

            ImmersiveInfo {
                anchors { left: parent.left; leftMargin: Theme.gutter; bottom: row.top; bottomMargin: Theme.space(34) }
                width: Math.round(parent.width * 0.5)
                page: home
                featuredRow: row
                swapping: infoSwap.running
            }

            // Featured row
            ImmersiveRow { id: row; page: home; backdrop: hero; model: featuredKeys }

            // Empty library, or nothing to show because its drive is unplugged. Say which: the titles and their progress are kept.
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
                Keys.onUpPressed: (home.searchable ? searchBtn : settingsBtn).forceActiveFocus()   // Search is hidden in an empty library
            }
        }

        // Category bar: peeks below the row and sticks to the top.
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

        // Grid
        LibraryGrid {
            id: gridSection
            page: home
            featuredRow: row
            bar: catBar
            bottomStrip: bottomBar
            keys: gridKeys
        }
    }

    // Category change: slide the grid out, swap, slide the new one in.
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
                grid.contentY = grid.originY - grid.topMargin   // top, with its margin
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
    }

    // A soft shade behind the corner button when keys focus it or the pointer is on it, so it reads over a pale picture.
    CornerShade { z: 2; x: 0; y: 0; on: (search.look === "focus" || search.look === "hover") && !home.browsing }
    CornerShade { z: 2; x: home.width - width; y: 0; atRight: true; on: (gear.look === "focus" || gear.look === "hover") && !home.browsing }
    // Corner buttons: Search top left, Settings top right. The same corners on the hero and while browsing, where they ride in the category bar (◀ past the first category reaches Search, ▶ past the last Settings). On the hero they have a dark fill so they read over any art; in the bar they are flat. Y and View stay their shortcuts.
    Item {
        id: searchBox
        z: 3
        visible: home.searchable
        x: Theme.gutter
        y: home.cornerY
        width: search.width
        height: search.height
        Button {
            id: search
            text: qsTr("Search")
            icon.name: "search"
            iconStroke: 2.4
            // Y opens Search on the hero screen; while browsing it sorts.
            hint: home.browsing ? "" : "Y"
            hintOnDemand: true
            quiet: home.browsing
            restFill: Theme.panel(0.45)
            dimResting: home.browsing     // full white over the art
            revealLabel: true
            onActivated: app.openSearch()
            Keys.onRightPressed: (home.browsing ? tabsFocus : settingsBtn).forceActiveFocus()
            Keys.onDownPressed: {
                if (home.browsing) tabsFocus.forceActiveFocus()
                else if (home.topNotice) home.topNotice.forceActiveFocus()
                else if (row.count > 0) row.forceActiveFocus()
                else emptyState.forceActiveFocus()
            }
        }
    }
    Item {
        id: gearBox
        z: 3
        x: home.width - Theme.gutter - width   // the button grows to the left when focused
        y: searchBox.y
        width: gear.width
        height: gear.height
        Button {
            id: gear
            text: qsTr("Settings")
            icon.name: "settings"
            hint: "VIEW"
            hintOnDemand: true
            quiet: home.browsing
            restFill: Theme.panel(0.45)
            dimResting: home.browsing     // full white over the art
            revealLabel: true
            onActivated: app.openSettings()
            Keys.onLeftPressed: { if (home.browsing) tabsFocus.forceActiveFocus(); else if (home.searchable) searchBtn.forceActiveFocus() }
            Keys.onDownPressed: {
                if (home.browsing) tabsFocus.forceActiveFocus()
                else if (home.topNotice) home.topNotice.forceActiveFocus()
                else if (row.count > 0) row.forceActiveFocus()
                else emptyState.forceActiveFocus()
            }
        }
    }

    // While browsing, the hints sit on a frosted strip across the bottom, the grid blurred behind it like the category bar. Browsing, the grid fills the page, so the strip's area in it is the page's bottom 60 px.
    GlassPanel {
        id: bottomBar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.px(60)
        sourceItem: gridSection
        sourceRect: Qt.rect(0, gridSection.height - height, width, height)
        opacity: home.browsing && hints.shown ? 1 : 0
        Fade on opacity { duration: Theme.dur.fade }
    }
    // Immersive list: the hints sit on a pill, the notices' own look, so they read over any backdrop.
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
        // Browsing: left of the bottom strip. Immersive list: top centre, between Search and Settings (both widen when their key hints show);
        // first even while the notices are open, which then move down a row.
        x: home.browsing ? Theme.gutter : Math.round((parent.width - width) / 2)   // between Search and Settings, which widen with their hints
        y: home.browsing ? bottomBar.y + Math.round((Theme.px(60) - height) / 2)
           : searchBox.y + Math.round((Theme.controlH - height) / 2)
        visible: home.browsing || row.activeFocus || (keyInjector.mouseActive && (app.mouseHints.length > 0 || hints.opacity > 0)) ||   // stays while it fades: between two tiles the pointer is over nothing for a moment
                (drivePill.activeFocus && drivePill.visible) || (keyPill.activeFocus && keyPill.visible)
        // Search, Sort and the category keys show their own button hints.
        hints: drivePill.activeFocus && drivePill.visible
               ? [{ btn: "A", text: qsTr("Dismiss") }, { btn: "B", text: qsTr("Back") }]
               : keyPill.activeFocus && keyPill.visible
               ? [{ btn: "A", text: qsTr("Open Settings") }, { btn: "B", text: qsTr("Back") }]
               : row.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "A", text: qsTr("More options"), hold: true }, { btn: "☰", text: qsTr("More options") }]
               : tabsFocus.activeFocus
               ? [{ btn: "A", text: qsTr("Show") }, { btn: "A", text: qsTr("Sort and filter"), hold: true }, { btn: "B", text: qsTr("Back") }]
               : catBar.activeFocus
               ? [{ btn: "X", text: qsTr("Filter") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Open") }, { btn: "A", text: qsTr("More options"), hold: true }, { btn: "☰", text: qsTr("More options") }, { btn: "X", text: qsTr("Filter") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_F1: case Qt.Key_Slash:
            if (searchable) app.openSearch()
            e.accepted = true; break
        case Qt.Key_F3:   // View button (remote: yellow)
            app.openSettings(); e.accepted = true; break
        case Qt.Key_Menu: case Qt.Key_F10:
            app.openSettings(); e.accepted = true; break
        case Qt.Key_PageUp: case Qt.Key_PageDown:
            if (browsing) home.switchCategory(e.key === Qt.Key_PageUp ? -1 : 1)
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
