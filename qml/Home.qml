import QtQuick
import QtQuick.Controls as QQC

// Home, in the style of Steam's Big Picture:
//   • a full-screen backdrop of the focused title
//   • one row: in-progress / next-up titles first (the first tile wide),
//     then recently added, ending with a "Browse all" tile
//   • below it a centred category bar (All, Movies, Series, Other) and a
//     poster grid. Moving down slides the page up; the bar then sticks to
//     the top while the grid scrolls under it.
FocusScope {
    id: home
    readonly property int maxFeatured: 20
    readonly property var categories: Theme.allCategories
    property var featured: []          // cards plus a trailing {type: "more"}
    property var gridItems: []
    // The tab you were on, also after a restart.
    property string category: categories.some(function(c) { return c.k === settings.homeCategory }) ? settings.homeCategory : "all"
    onCategoryChanged: settings.homeCategory = category
    property bool browsing: false      // scrolled down to the grid
    property int slideDir: 1

    // The title text shown over the hero: follows the backdrop (handOff),
    // so picture and words change together.
    property var infoCard: null
    property var nextInfo: null
    property real infoIn: 1
    function handOff(c) {
        if (!c || c.type === "more" || !focusedCard) { infoCard = focusedCard; return }
        if (infoCard && Theme.cardKey(infoCard) === Theme.cardKey(c)) return
        nextInfo = c
        // A cut (see Hero.cutNext): the text changes with it, no animation.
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

    // The row's last tile, Browse all, isn't a title: the previous tile's
    // backdrop stays up (dimmed, as in the grid it opens) instead of
    // going black, and the text above the row says what the tile does.
    readonly property bool onBrowseAll: !browsing && row.currentIndex > 0 && !!featured[row.currentIndex]
                                        && featured[row.currentIndex].type === "more"
    readonly property var backdropCard: focusedCard || (onBrowseAll ? featured[row.currentIndex - 1] || null : null)
    readonly property var focusedCard: browsing
        ? (grid.currentIndex >= 0 ? gridItems[grid.currentIndex] || null : null)
        : (row.currentIndex >= 0 && featured[row.currentIndex] && featured[row.currentIndex].type !== "more"
           ? featured[row.currentIndex] : null)

    function categoryIndex(k) { for (var i = 0; i < categories.length; ++i) if (categories[i].k === k) return i; return 0 }

    // Unplugged drives that hold titles. Read in refresh(), which runs only
    // while Home is on top: the check stats each drive, and the library
    // changes every few seconds during playback.
    property var absentDrives: []
    function refresh() {
        stale = false
        // (Not during a scan: it changes the library every 400 ms, and the
        // pill is hidden then anyway, see `away`. The scan's last change
        // refreshes it.)
        if (!library.scanning) absentDrives = library.absentDrives()
        // The row is ordered by recency, so titles move: keep focus on the
        // same title, not the same place. Coming back from playback, focus
        // the title just played (it moved to the front).
        var keep = row.currentIndex >= 0 && featured[row.currentIndex] ? Theme.cardKey(featured[row.currentIndex]) : ""
        var f = library.featured(maxFeatured)
        if (f.length > 0) f.push({ type: "more", id: 0, title: qsTr("Browse all") })
        featured = f
        Theme.syncKeys(featuredKeys, f, Theme.cardKey)
        var at = -1
        var lp = app.lastPlayed
        for (var i = 0; lp && i < f.length; ++i)
            if ((lp.movie && f[i].type === "movie" && f[i].id === lp.movie)
                    || (lp.show && (f[i].showId === lp.show || (f[i].type === "show" && f[i].id === lp.show)))) { at = i; break }
        if (at >= 0) app.lastPlayed = null
        for (var j = 0; at < 0 && keep !== "" && j < f.length; ++j)
            if (Theme.cardKey(f[j]) === keep) at = j
        row.currentIndex = at >= 0 ? at : Math.min(row.currentIndex < 0 ? 0 : row.currentIndex, row.count - 1)
        // (positionViewAtIndex ignores the row's margins: the first tile
        // goes back to the gutter by hand.)
        if (at === 0) row.contentX = row.originX - row.leftMargin
        else if (at > 0) row.positionViewAtIndex(at, ListView.Contain)
        // The grid is below the fold until browsing starts: copying every
        // card into QML on each change (a scan makes one every 400 ms)
        // would stall the page for nothing. enterBrowse() catches up.
        if (browsing) loadGrid(); else gridStale = true
        refreshCounts()
        Qt.callLater(focusContent)
    }
    // Switching category only reloads that grid; the counts on the tabs
    // change with the library or the options, not with the tab.
    property var gridOptionsNow: ({})   // the shown category's sort & filter (for its empty state)
    property bool gridStale: true   // the library changed since gridItems was read
    function loadGrid() {
        gridStale = false
        gridOptionsNow = settings.gridOptions(category)
        gridItems = library.browseGrid(category, gridOptionsNow)
        Theme.syncView(grid, gridKeys, gridItems, Theme.cardKey)
    }
    property var counts: ({})
    function refreshCounts() {
        var opts = {}
        for (var i = 0; i < categories.length; ++i)
            opts[categories[i].k] = settings.gridOptions(categories[i].k)
        counts = library.gridCounts(opts)
    }
    // row 0: sort (Y), 2: Show filter (X)
    function openOptions(row) {
        var from = grid.activeFocus ? grid : tabsFocus
        gridOptions.show(category, categories[categoryIndex(category)].t, row, from)
    }
    // Library changes while another page is on top (the player saves its
    // progress every few seconds) are caught up on when this page is back.
    readonly property bool onTop: QQC.StackView.status === QQC.StackView.Active
    property bool stale: false
    onOnTopChanged: if (onTop && stale) refresh()
    Connections {
        target: library
        function onRevisionChanged() { if (home.onTop) home.refresh(); else home.stale = true }
    }
    Connections {
        target: settings
        // A held ◀ ▶ in Sort & filter changes the options many times a
        // second: reload once it rests.
        function onGridOptionsChanged() { optionsTimer.restart() }
    }
    Timer { id: optionsTimer; interval: 120; onTriggered: home.reloadNow() }
    // Reload the grid and the counts now, and not again when the timer fires.
    function reloadNow() {
        optionsTimer.stop()
        loadGrid()
        refreshCounts()
    }
    // A category change is sliding the grid out and in (switchAnim).
    readonly property bool switching: switchAnim.running
    // Each half of the page is drawn only while it is in the window, or
    // sliding through it: Qt Quick doesn't skip items outside the window,
    // and every frame would still process the covers of the other half.
    readonly property bool heroShown: !browsing || content.y > -heroSection.height
    readonly property bool gridShown: browsing || content.y < 0
    Component.onCompleted: refresh()

    // Something inside the page must always hold focus (rows arrive async).
    function focusContent() {
        if (!home.activeFocus || catBar.activeFocus || grid.activeFocus || gridEmpty.activeFocus || drivePill.activeFocus || settingsBtn.activeFocus || searchBtn.activeFocus) return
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
        // In the grid the backdrop follows the grid's title, under its dark
        // dim. Back on the row, the featured title takes over at once (no
        // fade, no settle, the text with it): the cut happens under the dim,
        // which then lifts onto the right picture, so no grid title flashes
        // through on the way.
        if (browsing) hero.cutNext()
        browsing = false
        // The text too, without waiting for the picture to load.
        infoSwap.stop()
        infoCard = focusedCard
        infoIn = 1
        if (row.count > 0) row.forceActiveFocus(); else emptyState.forceActiveFocus()
    }
    function switchCategory(delta) {
        var i = categoryIndex(category) + delta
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

    // Ids of the parts in their own files, for the code here.
    readonly property Item drivePill: notices.drive
    readonly property Item tabsFocus: catBar.tabsItem
    // Where the corner buttons sit, on the hero screen and in the category
    // bar alike: centred in the bar's height (the bar is fixed, so the hero
    // screen follows it), clear of the TV safe area.
    readonly property real cornerY: catBar.edgeRoom + (Theme.px(68) - Theme.px(44)) / 2
    readonly property Item settingsBtn: gear   // Settings, top right (see gearBox)
    readonly property Item searchBtn: search   // Search, top left
    readonly property CoverGrid grid: gridSection.gridView
    readonly property Item gridHolder: gridSection.holder
    readonly property EmptyState gridEmpty: gridSection.emptyNotice

    ListModel { id: featuredKeys }
    ListModel { id: gridKeys }

    Hero {
        id: hero
        anchors.fill: parent
        card: home.backdropCard
        // The title text changes with the picture (see infoCard).
        onArrived: (c) => home.handOff(c)
        dimmed: home.browsing || home.onBrowseAll
        // Browse all: a light dim, enough to say "not a title"; the grid's
        // is dark, for the covers on top of it.
        dimLevel: home.browsing ? 0.88 : 0.45
    }
    // An empty library still looks like Kinazala: the aurora that stands in
    // for missing artwork, in the accent's hue.
    Loader {
        anchors.fill: parent
        active: row.count === 0
        sourceComponent: Aurora { base: Theme.accent }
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
                welcomeTimer.restart()   // after the grid has picked up the new titles
            }
        }
        // A drive coming back also empties-then-fills Home; that's a return
        // (Main says so), not a new library.
        function onTitlesReturned() {
            home.firstScan = false
            welcomeTimer.stop()
        }
    }
    Timer {
        id: welcomeTimer
        interval: 600
        onTriggered: {
            var n = library.gridCounts({ movies: {}, shows: {}, other: {} })
            var movies = n.movies, shows = n.shows, other = n.other
            var parts = []
            if (movies > 0) parts.push(movies === 1 ? qsTr("1 movie") : qsTr("%1 movies").arg(movies))
            if (shows > 0) parts.push(shows === 1 ? qsTr("1 series") : qsTr("%1 series").arg(shows))
            if (other > 0) parts.push(other === 1 ? qsTr("1 other video") : qsTr("%1 other videos").arg(other))
            if (parts.length > 0) app.toast(qsTr("Your library is ready: %1").arg(parts.join(", ")))
        }
    }

    // Everything that scrolls: hero section, category bar, grid.
    Item {
        id: content
        width: parent.width
        height: heroSection.height + gridSection.height
        y: home.browsing ? -heroSection.height : 0
        Behavior on y { NumberAnimation { duration: Theme.move(380); easing.type: Easing.OutCubic } }

        // --- Hero section (one screen minus the peeking category bar) -------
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
            HomeNotices { id: notices; page: home; featuredRow: row }

            // The focused tile's title and facts (HeroInfo).
            HeroInfo {
                anchors { left: parent.left; leftMargin: Theme.gutter; bottom: row.top; bottomMargin: Theme.px(34) }
                width: parent.width * 0.5
                page: home
                featuredRow: row
                swapping: infoSwap.running
            }

            // --- Featured row ---------------------------------------------
            FeaturedRow { id: row; page: home; backdrop: hero; model: featuredKeys }

            // --- Empty library ----------------------------------------------
            // Or nothing to show because its drive is unplugged: say that,
            // not "empty" (the titles and their progress are kept).
            EmptyState {
                id: emptyState
                anchors.centerIn: parent
                visible: row.count === 0
                readonly property var away: visible && !library.scanning ? home.absentDrives : []
                art: away.length > 0 ? "drive" : "library"
                title: library.scanning ? qsTr("Scanning your library…")
                     : away.length > 0 ? qsTr("%1 isn't connected").arg(away.join(", "))
                     : qsTr("Your library is empty")
                message: library.scanning ? qsTr("Titles appear as they're found; a big drive takes a minute.")
                       : away.length > 0 ? qsTr("Plug it in and your titles come back, with your progress.")
                       : qsTr("Add a folder with movies or TV shows. Kinazala groups episodes by show and season automatically.")
                actionText: library.scanning ? "" : away.length > 0 ? "" : qsTr("Add folder")
                focus: true
                onAction: app.openFolderPicker()
                // Settings and Search are the corner buttons above.
                Keys.onUpPressed: searchBtn.forceActiveFocus()
            }
        }

        // --- Category bar (peeks below the row; sticks to the top) -----------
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

        // --- Grid ------------------------------------------------------------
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
            NumberAnimation { target: gridHolder; property: "x"; to: -home.slideDir * home.width * 0.12; duration: Theme.move(120); easing.type: Easing.InCubic }
            NumberAnimation { target: gridHolder; property: "opacity"; to: 0; duration: 120 }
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
            NumberAnimation { target: gridHolder; property: "x"; to: 0; duration: Theme.move(220); easing.type: Easing.OutCubic }
            NumberAnimation { target: gridHolder; property: "opacity"; to: 1; duration: 220 }
        }
    }

    GridOptions {
        id: gridOptions
        z: 50
    }

    // --- Corner buttons: Search top left, Settings top right -----------------
    // Quiet icons (the label slides out when focused), in the same corners on
    // the hero screen and while browsing, where they ride in the category bar
    // (◀ past the first category reaches Search, ▶ past the last Settings). On
    // the hero screen they have a translucent dark fill, so they read over any
    // art; in the bar they are flat and dim. Y and View stay their shortcuts.
    Item {
        id: searchBox
        z: 3
        x: Theme.gutter
        y: home.cornerY
        width: search.width
        height: search.height
        Button {
            id: search
            text: qsTr("Search")
            icon: "search"
            iconStroke: 2.4
            // Y opens Search on the hero screen; while browsing it sorts.
            hint: home.browsing ? "" : "Y"
            hintOnDemand: true
            flat: home.browsing
            restFill: Theme.panel(0.45)   // over the art: see through, but dark enough for a white backdrop
            dimResting: home.browsing     // full white over the art
            subtle: true
            onActivated: app.openSearch()
            Keys.onRightPressed: (home.browsing ? tabsFocus : settingsBtn).forceActiveFocus()
            Keys.onDownPressed: {
                if (home.browsing) tabsFocus.forceActiveFocus()
                else if (drivePill.visible) drivePill.forceActiveFocus()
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
            icon: "settings"
            hint: "VIEW"
            hintOnDemand: true
            flat: home.browsing
            restFill: Theme.panel(0.45)   // over the art: see through, but dark enough for a white backdrop
            dimResting: home.browsing     // full white over the art
            subtle: true
            onActivated: app.openSettings()
            Keys.onLeftPressed: (home.browsing ? tabsFocus : searchBtn).forceActiveFocus()
            Keys.onDownPressed: { if (home.browsing) tabsFocus.forceActiveFocus(); else if (row.count > 0) row.forceActiveFocus() }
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
    }

    // While browsing, the hints sit on a strip across the bottom that the
    // grid scrolls under (only while they show). Not on the hero screen,
    // where the category bar takes the bottom edge. Sort & filter is a hold
    // on a category tab, or Y / X. A plain tinted strip, not frosted glass:
    // behind a 60 px hint bar the blur barely showed, and it re-drew the
    // whole grid on every frame of scrolling.
    Rectangle {
        id: bottomBar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.px(60)
        color: Theme.panel(0.88)
        visible: opacity > 0
        opacity: home.browsing && hints.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
    }
    HintBar {
        id: hints
        // Browsing: at the left of the bottom strip. Hero screen: top
        // centre, between Search and Settings (which grow wide when their
        // key hints show; the category bar has the
        // bottom edge).
        x: home.browsing ? Theme.gutter : (parent.width - width) / 2   // between Search and Settings, which widen with their hints
        y: home.browsing ? bottomBar.y + (Theme.px(60) - height) / 2 : searchBox.y + (Theme.px(44) - height) / 2
        visible: home.browsing || row.activeFocus || drivePill.activeFocus
        // Search (Y), Sort (Y) and the category keys (L1/R1) are on the
        // buttons themselves.
        hints: drivePill.activeFocus
               ? [{ btn: "A", text: qsTr("Dismiss") }, { btn: "B", text: qsTr("Back") }]
               : row.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "☰", text: qsTr("Options") }]
               : tabsFocus.activeFocus
               ? [{ btn: "A", text: qsTr("Hold: Sort & filter"), key: Qt.Key_F1 }, { btn: "B", text: qsTr("Back") }]
               : catBar.activeFocus
               ? [{ btn: "X", text: qsTr("Filter") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Open") }, { btn: "☰", text: qsTr("Options") }, { btn: "X", text: qsTr("Filter") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_F1: case Qt.Key_Slash:
            app.openSearch(); e.accepted = true; break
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
            var t = e.text
            // Letters (any script) or digits start a search.
            if (t.length === 1 && (t.toLowerCase() !== t.toUpperCase() || (t >= "0" && t <= "9"))) {
                app.openSearch(t); e.accepted = true
            }
        }
    }
}
