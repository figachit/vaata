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
    readonly property var categories: [
        { k: "all", t: qsTr("All") }, { k: "movies", t: qsTr("Movies") },
        { k: "shows", t: qsTr("Series") }, { k: "other", t: qsTr("Other") },
    ]
    property var featured: []          // cards plus a trailing {type: "more"}
    property var gridItems: []
    // The tab you were on, also after a restart.
    property string category: ["all", "movies", "shows", "other"].indexOf(settings.homeCategory) >= 0 ? settings.homeCategory : "all"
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
        absentDrives = library.absentDrives()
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
        loadGrid()
        refreshCounts()
        Qt.callLater(focusContent)
    }
    // Switching category only reloads that grid; the counts on the tabs
    // change with the library or the options, not with the tab.
    property var gridOptionsNow: ({})   // the shown category's sort & filter (for its empty state)
    function loadGrid() {
        gridOptionsNow = settings.gridOptions(category)
        gridItems = library.browseGrid(category, gridOptionsNow)
        Theme.syncKeys(gridKeys, gridItems, Theme.cardKey)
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
    Timer { id: optionsTimer; interval: 120; onTriggered: { home.loadGrid(); home.refreshCounts() } }
    Component.onCompleted: refresh()

    // Something inside the page must always hold focus (rows arrive async).
    function focusContent() {
        if (!home.activeFocus || catBar.activeFocus || grid.activeFocus || gridEmpty.activeFocus || drivePill.activeFocus) return
        if (row.count > 0) { if (!row.activeFocus) row.forceActiveFocus() }
        else if (!emptyState.activeFocus) emptyState.forceActiveFocus()
    }
    onActiveFocusChanged: if (activeFocus) Qt.callLater(focusContent)

    function enterBrowse(cat) {
        if (cat !== undefined && cat !== category) { category = cat; loadGrid(); grid.currentIndex = 0 }
        browsing = true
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
            width: parent.width
            height: home.height - catBar.height

            // Mouse wheel down here scrolls to the grid.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (w) => { if (w.angleDelta.y < 0 && row.count > 0) home.enterBrowse() }
            }

            // Top left, each a pill of its own (there is no bar or shade up
            // here to read it on): background work (scanning, fetching
            // artwork; offline says why nothing arrives), and a drive that isn't connected while other titles still show
            // (its toast is easy to miss on a TV). The drive notice stays
            // until dismissed: ▲ from the row reaches it, A (or a click)
            // dismisses it, until that drive has come back and gone again.
            Column {
                x: Theme.gutter
                y: Math.max(Theme.px(20), Theme.safeY)
                spacing: Theme.px(8)
                Rectangle {
                    id: statusPill
                    readonly property bool offline: library.tmdbKeyStatus === "offline"
                                                    && (library.status !== "" || library.unmatchedCount > 0)
                    visible: library.status !== "" || offline
                    width: statusText.implicitWidth + Theme.px(24)
                    height: Theme.px(32)
                    radius: height / 2
                    color: Theme.glass
                    Text {
                        id: statusText
                        anchors.centerIn: parent
                        text: library.status !== "" ? library.status
                            : qsTr("Offline · artwork and details will load when you're back online")
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSmall
                    }
                }
                // One pill in two parts, a hairline of clear space between:
                // the notice, and its ✕. ▲ from the row focuses the ✕ only;
                // A (or a click on it) dismisses.
                FocusScope {
                    id: drivePill
                    readonly property var away: row.count > 0 && !library.scanning ? home.absentDrives : []
                    // A dismissed drive that came back is forgotten, so its
                    // notice shows again the next time it goes.
                    onAwayChanged: {
                        if (library.scanning) return
                        var keep = settings.dismissedDrives.filter(function(d) { return drivePill.away.indexOf(d) >= 0 })
                        if (keep.length !== settings.dismissedDrives.length) settings.dismissedDrives = keep
                    }
                    readonly property var shown: away.filter(function(d) { return settings.dismissedDrives.indexOf(d) < 0 })
                    visible: shown.length > 0
                    onVisibleChanged: if (!visible && activeFocus) row.forceActiveFocus()
                    width: driveRow.width
                    height: Theme.px(32)
                    function dismiss() {
                        settings.dismissedDrives = settings.dismissedDrives.concat(shown)
                        row.forceActiveFocus()
                    }
                    Row {
                        id: driveRow
                        spacing: Theme.px(2)   // the clear line between the two parts
                        // The notice: rounded on the left only.
                        Item {
                            width: driveText.implicitWidth + Theme.px(28)
                            height: drivePill.height
                            clip: true
                            Rectangle {
                                width: parent.width + height
                                height: parent.height
                                radius: height / 2
                                color: Theme.glass   // the same focused or not: only the ✕ lights up
                                // Focused: a faint outline ties the notice to its lit ✕.
                                border.width: drivePill.activeFocus ? Math.max(1, Theme.px(1)) : 0
                                border.color: Theme.fillStrong
                            }
                            Text {
                                id: driveText
                                anchors { left: parent.left; leftMargin: Theme.px(14); verticalCenter: parent.verticalCenter }
                                text: qsTr("%1 isn't connected · its titles come back when it is").arg(drivePill.shown.join(", "))
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSmall
                            }
                        }
                        // The ✕: rounded on the right only; the focus is here.
                        Item {
                            width: Theme.px(40)
                            height: drivePill.height
                            clip: true
                            Rectangle {
                                x: -height
                                width: parent.width + height
                                height: parent.height
                                radius: height / 2
                                color: drivePill.activeFocus ? Theme.text
                                     : closeMouse.containsMouse && app.hoverAt(closeMouse) ? Theme.surfaceHi
                                     : Theme.glass
                                Behavior on color { ColorAnimation { duration: Theme.anim } }
                            }
                            Icon {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: -Theme.px(2)
                                name: "close"
                                size: Theme.px(14)
                                color: drivePill.activeFocus ? Theme.bg : Theme.text
                            }
                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: drivePill.dismiss()
                            }
                        }
                    }
                    Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) dismiss() }
                    Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) dismiss() }
                    Keys.onDownPressed: row.forceActiveFocus()
                    Keys.onEscapePressed: row.forceActiveFocus()
                }
            }

            // Browse all: what the tile opens.
            Column {
                anchors { left: parent.left; leftMargin: Theme.gutter; bottom: row.top; bottomMargin: Theme.px(34) }
                width: parent.width * 0.5
                spacing: Theme.px(8)
                opacity: row.activeFocus && home.onBrowseAll ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.anim } }
                TitleLogo {
                    width: parent.width
                    title: qsTr("Browse all")
                    raised: true
                }
                Text {
                    width: parent.width
                    text: {
                        var c = home.counts, p = []
                        if (c.movies > 0) p.push(c.movies === 1 ? qsTr("1 movie") : qsTr("%1 movies").arg(c.movies))
                        if (c.shows > 0) p.push(c.shows === 1 ? qsTr("1 series") : qsTr("%1 series").arg(c.shows))
                        if (c.other > 0) p.push(c.other === 1 ? qsTr("1 other video") : qsTr("%1 other videos").arg(c.other))
                        return p.join("   ·   ")
                    }
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideRight
                }
            }

            // Title info for the focused tile. It changes when the new
            // backdrop arrives, not when focus moves: the old words fade out
            // quickly, the new ones rise in with the picture.
            Column {
                anchors { left: parent.left; leftMargin: Theme.gutter; bottom: row.top; bottomMargin: Theme.px(34) }
                width: parent.width * 0.5
                spacing: Theme.px(8)
                opacity: row.activeFocus && home.focusedCard && home.infoCard ? home.infoIn : 0
                Behavior on opacity { enabled: !infoSwap.running; NumberAnimation { duration: Theme.anim } }
                transform: Translate { y: (1 - home.infoIn) * (Theme.reduceMotion ? 0 : Theme.px(8)) }
                readonly property var c: home.infoCard
                TitleLogo {
                    width: parent.width
                    title: parent.c ? parent.c.title : ""
                    logo: parent.c && parent.c.logo ? parent.c.logo : ""
                    useLogo: settings.titleLogos === "both" || settings.titleLogos === "home"
                    raised: true
                }
                Text {
                    width: parent.width
                    text: {
                        var c = parent.c
                        if (!c) return ""
                        var first = c.type === "episode" ? c.code + " · " + c.episodeTitle : (c.runtimeText || "")
                        return Theme.metaLine(first, c.rating, c.genres)
                    }
                    // Plain text colour; the accent is kept for the rating
                    // (and for actions and progress elsewhere).
                    textFormat: Text.StyledText
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideRight
                }
            }

            // --- Featured row ---------------------------------------------
            ListView {
                id: row
                onCurrentIndexChanged: {
                    hero.direction = currentIndex >= home.lastRowIndex ? 1 : -1
                    home.lastRowIndex = currentIndex
                }
                readonly property real tileH: Theme.px(225)
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: Theme.px(8) }
                height: tileH + Theme.px(28)   // room for the focus zoom
                orientation: ListView.Horizontal
                spacing: Theme.px(18)
                focus: true
                clip: false
                model: featuredKeys
                visible: count > 0
                leftMargin: Theme.gutter
                rightMargin: Theme.gutter
                cacheBuffer: Theme.px(1200)
                preferredHighlightBegin: Theme.gutter
                preferredHighlightEnd: width - Theme.gutter - Theme.px(200)
                highlightRangeMode: ListView.ApplyRange
                highlightMoveDuration: 220
                                onCountChanged: Qt.callLater(home.focusContent)

                delegate: Item {
                    id: tile
                    required property int index
                    readonly property var card: home.featured[index] || ({})
                    readonly property bool wide: index === 0 && card.type !== "more"
                    readonly property bool isFocused: ListView.isCurrentItem && row.activeFocus
                    width: wide ? row.tileH * 16 / 9 : row.tileH * 2 / 3
                    height: row.height

                    PosterCard {
                        visible: tile.card.type !== "more"
                        card: tile.card
                        landscape: tile.wide
                        artWidth: tile.width
                        artHeight: row.tileH
                        showLabel: false
                        showFavorite: false
                        focused: tile.isFocused
                        holding: tile.isFocused && rowHold.down
                        pressed: tileMouse.pressed && !tileMouse.menuOpened
                        hovered: tileMouse.containsMouse
                    }
                    // "Browse all" tile at the end of the row.
                    Rectangle {
                        visible: tile.card.type === "more"
                        width: tile.width
                        height: row.tileH
                        radius: Theme.coverRadius
                        color: tile.isFocused ? Theme.fillStrong : (tileMouse.containsMouse && app.hoverAt(tileMouse)) ? Theme.fillSelected : Theme.fillSubtle
                        border.width: tile.isFocused ? Theme.px(3) : 0
                        border.color: Theme.text
                        scale: tileMouse.pressed ? 0.97 : tile.isFocused ? 1.07 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.move(Theme.anim); easing.type: Easing.OutCubic } }
                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.px(12)
                            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "grid"; size: Theme.px(40) }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: qsTr("Browse all")
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                    MouseArea {
                        id: tileMouse
                        pressAndHoldInterval: Theme.holdTime
                        property bool menuOpened: false   // the hold opened the menu: the card stops looking pressed
                        onPressed: menuOpened = false
                        width: tile.width
                        height: row.tileH
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { row.currentIndex = tile.index; row.forceActiveFocus(); home.openFeatured(tile.card) }
                        onPressAndHold: { tileMouse.menuOpened = true;  row.currentIndex = tile.index; row.forceActiveFocus(); app.titleMenu(tile.card) }
                    }
                }

                // Tap A opens, hold A (or ☰) shows the title menu.
                HoldAction {
                    id: rowHold
                    onTap: if (row.currentIndex >= 0) home.openFeatured(home.featured[row.currentIndex])
                    // Browse all has no title menu: holding it opens it like a tap.
                    onHeld: {
                        var c = home.featured[row.currentIndex]
                        if (c && c.type === "more") home.openFeatured(c)
                        else app.titleMenu(c)
                    }
                }
                Keys.onReturnPressed: (e) => rowHold.pressed(e)
                Keys.onEnterPressed: (e) => rowHold.pressed(e)
                Keys.onReleased: (e) => rowHold.keyReleased(e)
                Keys.onDownPressed: home.enterBrowse()
                Keys.onUpPressed: if (drivePill.visible) drivePill.forceActiveFocus()
                Keys.onPressed: (e) => {
                    var c = home.featured[currentIndex]
                    // ☰ on Browse all does nothing (it has no menu) rather
                    // than falling through to Settings.
                    if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && c) {
                        if (c.type !== "more") app.titleMenu(c)
                        e.accepted = true
                    }
                }
            }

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
                // Search and Settings are in the bar below.
                Keys.onDownPressed: searchBtn.forceActiveFocus()
            }
        }

        // --- Category bar (peeks below the row; sticks to the top) -----------
        FocusScope {
            id: catBar
            y: heroSection.height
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
                y: home.browsing ? catBar.edgeRoom : 0
                Behavior on y { NumberAnimation { duration: Theme.move(380); easing.type: Easing.OutCubic } }
            }

            // Frosted while browsing: the grid shows through, blurred. The
            // grid section starts at the bar's top, so the bar's area in it
            // is simply its own size.
            GlassPanel {
                anchors.fill: parent
                sourceItem: gridSection
                sourceRect: Qt.rect(0, 0, catBar.width, catBar.height)
                opacity: home.browsing ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 300 } }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (w) => {
                    if (w.angleDelta.y > 0 && home.browsing) home.leaveBrowse()
                    else if (w.angleDelta.y < 0 && !home.browsing) home.enterBrowse()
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
                    onTap: if (grid.count > 0) grid.forceActiveFocus()
                    onHeld: home.openOptions(0)
                }
                Keys.onReturnPressed: (e) => tabHold.pressed(e)
                Keys.onEnterPressed: (e) => tabHold.pressed(e)
                Keys.onReleased: (e) => tabHold.keyReleased(e)
                Keys.onLeftPressed: {
                    if (home.categoryIndex(home.category) > 0) home.switchCategory(-1)
                    else searchBtn.forceActiveFocus()
                }
                Keys.onRightPressed: {
                    if (home.categoryIndex(home.category) < home.categories.length - 1) home.switchCategory(1)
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
                hint: home.browsing ? "" : "Y"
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
                visible: home.browsing && app.hintsShown && !keyInjector.mouseActive
                btn: "LB"
                anchors { right: tabs.left; rightMargin: Theme.px(16); verticalCenter: barBody.verticalCenter }
            }
            ButtonGlyph {
                visible: home.browsing && app.hintsShown && !keyInjector.mouseActive
                btn: "RB"
                anchors { left: tabs.right; leftMargin: Theme.px(16); verticalCenter: barBody.verticalCenter }
            }
            Row {
                id: tabs
                visible: row.count > 0
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: barBody.verticalCenter }
                spacing: Theme.px(10)
                Repeater {
                    model: home.categories
                    Rectangle {
                        id: tabPill
                        readonly property bool sel: home.category === modelData.k
                        readonly property bool lit: sel && tabsFocus.activeFocus
                        height: Theme.px(44)
                        width: tabRow.implicitWidth + Theme.px(44)
                        radius: height / 2
                        color: lit ? Theme.text
                             : sel && home.browsing ? Theme.fillSelected
                             : (tabMouse.containsMouse && app.hoverAt(tabMouse)) ? Theme.fillControl : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.anim } }
                        scale: tabMouse.pressed && !tabMouse.menuOpened ? 0.96 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.move(100); easing.type: Easing.OutCubic } }
                        Row {
                            id: tabRow
                            anchors.centerIn: parent
                            spacing: Theme.px(8)
                            Text {
                                text: modelData.t
                                color: tabPill.lit ? Theme.bg : tabPill.sel || (tabMouse.containsMouse && app.hoverAt(tabMouse)) ? Theme.text : Theme.textDim
                                font.family: Theme.font
                                font.pixelSize: Theme.px(17)
                                font.weight: Font.Bold
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: Theme.capsSpacing
                            }
                            // Number of titles in the category (with its filters).
                            Text {
                                // (Centred in the tab's row: barBody isn't an
                                // item this text can anchor to.)
                                anchors.verticalCenter: parent.verticalCenter
                                // Empty categories show no number. Same size as
                                // the name, just dimmer.
                                text: home.counts[modelData.k] > 0 ? home.counts[modelData.k] : ""
                                visible: text !== ""
                                color: tabPill.lit ? Qt.rgba(0, 0, 0, 0.6) : Theme.textFaint   // 5.5:1 on the pill
                                font.family: Theme.font
                                font.pixelSize: Theme.px(17)
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                        }
                        // Hold A on the lit tab, or press and hold it: the accent
                        // draws round the pill and Sort & filter opens.
                        HoldRing {
                            radius: tabPill.radius
                            active: (tabPill.lit && tabHold.down) || (tabMouse.pressed && !tabMouse.menuOpened)
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            pressAndHoldInterval: Theme.holdTime
                            property bool menuOpened: false
                            onPressed: menuOpened = false
                            onClicked: {
                                if (!home.browsing) home.enterBrowse(modelData.k)
                                else { home.setCategory(modelData.k); tabsFocus.forceActiveFocus() }
                            }
                            onPressAndHold: {
                                menuOpened = true
                                if (!home.browsing) home.enterBrowse(modelData.k)
                                else { home.setCategory(modelData.k); tabsFocus.forceActiveFocus() }
                                home.openOptions(0)
                            }
                        }
                    }
                }
            }
            Keys.onUpPressed: {
                if (home.browsing) home.leaveBrowse()
                else if (row.count > 0) row.forceActiveFocus()
                else emptyState.forceActiveFocus()
            }
            Keys.onDownPressed: {
                if (home.browsing && grid.count > 0) grid.forceActiveFocus()
                else if (home.browsing && gridEmpty.actionText !== "") gridEmpty.forceActiveFocus()
            }
            Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; if (home.browsing && grid.count > 0) grid.forceActiveFocus() }
            Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; if (home.browsing && grid.count > 0) grid.forceActiveFocus() }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_F2) { home.openOptions(2); e.accepted = true }        // X: filter
                else if (e.key === Qt.Key_F1) { home.openOptions(0); e.accepted = true }   // Y: sort
            }
        }

        // --- Grid ------------------------------------------------------------
        Item {
            id: gridSection
            // From the category bar's top to the bottom of the screen: the
            // grid scrolls under the bar (and under the hint bar), its
            // margins keep the first and last rows clear of them.
            y: catBar.y
            width: parent.width
            height: home.height
            clip: true
            visible: row.count > 0

            // Away from the grid the bar is clear over the backdrop, and a
            // grid left scrolled would show its rows through it: the grid
            // is cut off below the bar then, and runs under it (for the
            // frosted copy) only while browsing.
            Item {
                id: gridClip
                y: home.browsing ? 0 : catBar.height
                Behavior on y { NumberAnimation { duration: Theme.move(300); easing.type: Easing.OutCubic } }
                width: parent.width
                height: parent.height - y
                clip: true

                Item {
                    id: gridHolder
                    y: -gridClip.y
                    width: parent.width
                    height: gridSection.height

                    GridView {
                        id: grid
                        // Fills the width between the gutters (see CoverGridLayout).
                        // Placed with x and an exact width, not left/right margins:
                        // margins kept a stale offset when the window was resized
                        // after start-up.
                        readonly property CoverGridLayout layout: CoverGridLayout { span: gridHolder.width - Theme.gutter * 2 }
                        readonly property int columns: layout.columns
                        anchors { top: parent.top; bottom: parent.bottom }
                        topMargin: catBar.height + Theme.px(12) - layout.cardY + Theme.px(10)
                        // A Flickable keeps its position when the margin grows (the TV
                        // safe area turning on): on the first row, keep it in view.
                        onTopMarginChanged: if (currentIndex < columns) contentY = originY - topMargin
                        x: layout.x
                        width: layout.width
                        bottomMargin: bottomBar.height + Theme.px(8)   // the last row clears the bottom strip
                        cellWidth: layout.cellWidth
                        cellHeight: layout.cellHeight
                        model: gridKeys
                        keyNavigationEnabled: true
                        // Down into a shorter last row lands on its last item instead of doing nothing.
                        Keys.onDownPressed: {
                            var cols = columns
                            if (currentIndex + cols < count) moveCurrentIndexDown()
                            else if (Math.floor(currentIndex / cols) < Math.floor((count - 1) / cols)) currentIndex = count - 1
                        }
                        // Only ever scroll vertically; a trackpad swipe could
                        // otherwise shift the columns sideways.
                        flickableDirection: Flickable.VerticalFlick
                        // Delegates are created only for visible rows (plus this
                        // buffer), so large libraries load progressively.
                        cacheBuffer: Theme.px(600)
                        highlightFollowsCurrentItem: true
                        preferredHighlightBegin: topMargin + Theme.px(10)
                        preferredHighlightEnd: height - Theme.px(80)
                        highlightRangeMode: GridView.ApplyRange
                        
                        delegate: Item {
                            id: cell
                            required property int index
                            readonly property bool isCurrent: GridView.isCurrentItem
                            width: grid.cellWidth
                            height: grid.cellHeight
                            PosterCard {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: grid.layout.cardY
                                artWidth: grid.layout.coverWidth
                                artHeight: grid.layout.coverHeight
                                showLabel: grid.layout.labels
                                card: home.gridItems[cell.index] || ({})
                                showNew: true
                                shineActive: home.browsing
                                shineDelay: Math.min(cell.index, 12) * 50   // a light stagger, capped
                                focused: cell.isCurrent && grid.activeFocus
                                holding: focused && gridHold.down
                                pressed: cellMouse.pressed && !cellMouse.menuOpened
                                hovered: cellMouse.containsMouse
                            }
                            MouseArea {
                                id: cellMouse
                                pressAndHoldInterval: Theme.holdTime
                                property bool menuOpened: false   // the hold opened the menu: the card stops looking pressed
                                onPressed: menuOpened = false
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { grid.currentIndex = cell.index; grid.forceActiveFocus(); app.openCard(home.gridItems[cell.index]) }
                                onPressAndHold: { cellMouse.menuOpened = true;  grid.currentIndex = cell.index; grid.forceActiveFocus(); app.titleMenu(home.gridItems[cell.index]) }
                            }
                        }

                        Keys.onUpPressed: (e) => {
                            if (currentIndex < columns) tabsFocus.forceActiveFocus()
                            else moveCurrentIndexUp()
                        }
                        HoldAction {
                            id: gridHold
                            onTap: if (grid.currentIndex >= 0) app.openCard(home.gridItems[grid.currentIndex])
                            onHeld: app.titleMenu(home.gridItems[grid.currentIndex])
                        }
                        Keys.onReturnPressed: (e) => gridHold.pressed(e)
                        Keys.onEnterPressed: (e) => gridHold.pressed(e)
                        Keys.onReleased: (e) => gridHold.keyReleased(e)
                        Keys.onPressed: (e) => {
                            var c = home.gridItems[currentIndex]
                            if (e.key === Qt.Key_F2) { home.openOptions(2); e.accepted = true }        // X: filter (as in Steam)
                            else if (e.key === Qt.Key_F1) { home.openOptions(0); e.accepted = true }   // Y: sort
                            else if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && c) {
                                app.titleMenu(c)
                                e.accepted = true
                            }
                        }
                    }
                    // Wheel up at the top of the grid goes back to the row.
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        onWheel: (w) => {
                            if (w.angleDelta.y > 0 && grid.atYBeginning) home.leaveBrowse()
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
                anchors.verticalCenterOffset: catBar.height / 2
                visible: grid.count === 0 && !switchAnim.running
                readonly property var opts: home.gridOptionsNow
                readonly property string show: opts.show || (opts.hideWatched ? "unwatched" : "")
                readonly property bool filtered: show !== "" || !!opts.genre || !!opts.decade
                readonly property string name: home.categories[home.categoryIndex(home.category)].t
                art: show === "favorites" ? "heart" : filtered ? "search" : "folder"
                title: show === "favorites" ? qsTr("No favorites in %1").arg(name)
                     : show === "unwatched" && !opts.genre && !opts.decade ? qsTr("All caught up in %1").arg(name)
                     : filtered ? qsTr("Nothing matches these filters")
                     : qsTr("Nothing here yet")
                message: show === "favorites" ? qsTr("Hold A on a title and choose Add to favorites, or use ♥ on its page.")
                       : show === "unwatched" && !opts.genre && !opts.decade ? qsTr("You've watched everything here.")
                       : filtered ? ""
                       : home.category === "other"
                         ? qsTr("Hold A on a title and choose Move to category, or set a library folder's type to Other in Settings.")
                         : ""
                actionText: filtered ? qsTr("Clear filters") : ""
                Keys.onUpPressed: tabsFocus.forceActiveFocus()
                Keys.onEscapePressed: tabsFocus.forceActiveFocus()
                onAction: {
                    // Keep the order; drop what narrows the list.
                    var o = { sort: opts.sort, reverse: opts.reverse }
                    if (!o.sort) delete o.sort
                    if (!o.reverse) delete o.reverse
                    settings.setGridOptions(home.category, o)
                    // Reload now (one press, nothing to wait for), not again
                    // when the options' timer fires.
                    optionsTimer.stop()
                    home.loadGrid()
                    home.refreshCounts()
                    tabsFocus.forceActiveFocus()
                }
            }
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
        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.88)
        visible: opacity > 0
        opacity: home.browsing && hints.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
    }
    HintBar {
        id: hints
        // Browsing: at the left of the bottom strip. Hero screen: top
        // right, where the old top bar was (the category bar has the
        // bottom edge).
        x: home.browsing ? Theme.gutter : parent.width - Theme.gutter - width
        y: home.browsing ? bottomBar.y + (Theme.px(60) - height) / 2 : Math.max(Theme.px(24), Theme.safeY)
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
