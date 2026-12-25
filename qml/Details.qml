pragma ComponentBehavior: Bound
import QtQuick

// Movie or show page. Shows get season tabs and an episode strip.
LibraryPage {
    id: page
    opaque: false   // the backdrop is the page's own
    followLibrary: true
    onLibraryChanged: refresh()
    property string type: "movie"
    property int itemId: 0
    property var d: ({})
    readonly property bool isShow: type !== "movie"
    // A film split over files: its parts in the strip (no season tabs).
    readonly property bool hasParts: !isShow && !!d.parts && d.parts.length > 1
    // A movie in several files (4K, 1080p): a tile for each, the best first.
    readonly property bool hasVersions: !isShow && !!d.versions && d.versions.length > 1
    readonly property bool hasStrip: isShow || hasParts || hasVersions
    // Down to one version: its tile goes, and the focus with it.
    onHasStripChanged: if (!hasStrip && onTop && !actions.activeFocus) actions.forceActiveFocus()
    // Episodes that arrived since the page was last looked at. Focused ones are cleared by the library; this keeps the page in step without a reload.
    property var seenNew: ({})
    function newIn(season) {
        const eps = season && season.episodes ? season.episodes : []
        return eps.filter(function(e) { return e.isNew && !seenNew[e.id] }).length
    }
    property int seasonIndex: 0
    readonly property var season: isShow && d.seasons && d.seasons.length > 0 ? d.seasons[Math.min(seasonIndex, d.seasons.length - 1)] : null
    readonly property var episodes: season ? season.episodes : hasVersions ? d.versions : hasParts ? d.parts : []
    readonly property var focusedEpisode: episodeList.activeFocus && episodeList.currentIndex >= 0 ? episodes[episodeList.currentIndex] : null
    // The info line and description follow the focused episode. A film's parts keep the film's.
    readonly property var textEpisode: isShow ? focusedEpisode : null

    function refresh() {
        const first = d.id === undefined
        keepFocusedAction()
        // The season shown, by number. The Favorites tab (-1) comes and goes, shifting the tabs after it.
        const shown = season ? season.season : undefined
        let now = library.details(type, itemId)
        // The file the page was opened with was deleted: the movie is still there with the others.
        for (let i = 0; now.id === undefined && hasVersions && i < d.versions.length; ++i) {
            now = library.details(type, d.versions[i].id)
            if (now.id !== undefined) itemId = d.versions[i].id
        }
        d = now
        if (!first && isShow && d.seasons && shown !== undefined) {
            let at = d.seasons.findIndex(function(s) { return s.season === shown })
            seasonIndex = at >= 0 ? at : Math.min(seasonIndex, d.seasons.length - 1)
        }
        if (first && hasStrip) placeToPlay()
        // Back from playing: the next episode may have changed (autoplay moved on), so the strip follows it. Only for a short time after returning.
        else if (hasStrip && returning && onTop && d.playId !== placedPlayId) placeToPlay()
    }
    // Opens the season of the episode to play next, on that episode or part.
    property int placedPlayId: -1
    property bool returning: false
    onOnTopChanged: { if (!onTop) returning = true; else if (returning) returnTimer.restart() }
    Timer { id: returnTimer; interval: 2500; onTriggered: page.returning = false }
    function placeToPlay() {
        placedPlayId = d.playId
        if (isShow && d.seasons)
            for (let i = 0; i < d.seasons.length; ++i)
                if (d.seasons[i].season === d.playSeason) seasonIndex = i
        Qt.callLater(function() {
            for (let j = 0; j < page.episodes.length; ++j)
                if (page.episodes[j].id === (d.playTile || d.playId)) page.placeInStrip(j)
        })
    }
    // A season's strip starts on its first unwatched episode (watched ones sit a ◀ away), or on the first when all are watched.
    function firstUnwatched(eps) {
        for (let i = 0; i < eps.length; ++i)
            if (!eps[i].watched) return i
        return 0
    }
    // Selects a tile and scrolls it into place before the page shows. A series opens on the next episode to watch. A film's parts open where they fit, else at the resting spot. The strip never scrolls past its last episode.
    function placeInStrip(j) {
        let at = page.isShow ? episodeList.preferredHighlightBegin                   // first, at the left margin
                             : episodeList.preferredHighlightEnd - page.stripTileW // furthest a tile's start may sit
        Theme.placeAt(episodeList, j, page.stripTileW, page.episodes.length, at)
    }
    readonly property real stripTileW: Theme.px(240)

    // --- Long description ---
    // A cut description ("…") can be focused (▲ from the buttons) and scrolled inside its own block (▲▼). The block never changes size.
    readonly property bool descCut: !textEpisode && overview.truncated
    readonly property int descLines: 5   // how much shows before it is cut
    Component.onCompleted: { refresh(); enterAnim.start(); library.refreshIfOld(type, itemId) }

    // Entrance: the backdrop is up already, so only the info rises, the episodes just after. Reduce motion: a plain fade.
    property real infoIn: 0
    property real listIn: 0
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: page; property: "infoIn"; from: 0; to: 1; duration: Theme.reduceMotion ? Theme.dur.fade : Theme.dur.entrance; easing.type: Theme.enterEasing }
        SequentialAnimation {
            PauseAnimation { duration: Theme.reduceMotion ? 0 : Theme.dur.stagger }
            NumberAnimation { target: page; property: "listIn"; from: 0; to: 1; duration: Theme.reduceMotion ? Theme.dur.fade : Theme.dur.entrance; easing.type: Theme.enterEasing }
        }
    }

    // The action buttons. The list changes only when a button comes or goes (Resume after watching, a trailer found). A string notifies only when it changes, so Watched or Favorite flipping does not rebuild the buttons.
    readonly property string actionKeys: {
        const a = [d.resume ? "resume" : "play"]
        if (d.resume) a.push("restart")
        if (d.trailer) a.push("trailer")
        a.push("watched", "favorite")
        if (d.id !== undefined && !d.matched) a.push("identify")
        a.push("more")
        return a.join(",")
    }
    readonly property list<string> actionList: actionKeys.split(",")
    // Focus stays on the same button when others come or go. The key is taken before `d` changes (a new model resets the list). Play and Resume stand in for each other.
    property string restoreKey: ""
    function keepFocusedAction() {
        let i = actions.currentIndex
        restoreKey = i >= 0 && i < actionList.length ? actionList[i] : ""
    }
    onActionKeysChanged: Qt.callLater(function() {
        const k = page.restoreKey
        let i = page.actionList.indexOf(k)
        if (i < 0 && (k === "play" || k === "restart")) i = page.actionList.indexOf("resume")
        if (i < 0 && k === "resume") i = page.actionList.indexOf("play")
        actions.currentIndex = Math.max(0, i)
    })
    function actionText(k) {
        switch (k) {
        case "play": return hasStrip && d.playLabel ? qsTr("Play %1").arg(d.playLabel) : qsTr("Play")
        // "Resume S1:E2" / "Resume Part 2"; a film, "Resume from 29:33" (as in the menus)
        case "resume": return qsTr("Resume %1").arg(d.playLabel || Theme.formatTime(d.position))
        case "restart": return qsTr("Start over")
        case "trailer": return qsTr("Trailer")
        case "watched": return d.watched ? qsTr("Watched") : qsTr("Mark watched")
        case "favorite": return d.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites")
        case "identify": return qsTr("Identify…")
        }
        return ""
    }
    readonly property var actionIcons: ({ play: "play", resume: "play", restart: "restart", trailer: "film", watched: "check",
                                          favorite: "heart", identify: "edit", more: "more" })

    // Season change: episodes slide out the way you went, the new season slides in. Tabs follow at once.
    property int slideDir: 1
    property int pendingSeason: 0
    readonly property int tabIndex: seasonAnim.running ? pendingSeason : seasonIndex
    function seasonMenu(s) { app.seasonMenu(page.d.id, page.d.title, s) }
    function goSeason(i) {
        if (!d.seasons || i < 0 || i >= d.seasons.length || i === tabIndex) return
        slideDir = i > tabIndex ? 1 : -1
        hero.direction = slideDir
        pendingSeason = i
        seasonAnim.restart()
    }
    SequentialAnimation {
        id: seasonAnim
        ParallelAnimation {
            NumberAnimation { target: episodeList; property: "x"; to: Theme.reduceMotion ? 0 : -page.slideDir * page.width * 0.08; duration: Theme.dur.exitQuick; easing.type: Easing.InCubic }
            NumberAnimation { target: episodeList; property: "opacity"; to: 0; duration: Theme.dur.exitQuick }
        }
        ScriptAction {
            script: {
                page.seasonIndex = page.pendingSeason
                let at = page.firstUnwatched(page.episodes)
                if (at > 0) {
                    page.placeInStrip(at)
                } else {
                    episodeList.currentIndex = 0
                    // The list's start, with its gutter showing (positionViewAtIndex would scroll the gutter away).
                    episodeList.contentX = episodeList.originX - episodeList.leftMargin
                }
                episodeList.x = Theme.reduceMotion ? 0 : page.slideDir * page.width * 0.08
            }
        }
        ParallelAnimation {
            NumberAnimation { target: episodeList; property: "x"; to: 0; duration: Theme.dur.slide; easing.type: Easing.OutCubic }
            NumberAnimation { target: episodeList; property: "opacity"; to: 1; duration: Theme.dur.slide }
        }
    }
    onEpisodesChanged: Theme.syncView(episodeList, episodeKeys, episodes, Theme.cardKey)
    ListModel { id: episodeKeys }
    // Tiles waiting for a frame of their file: while there are any, one clock drives their shimmer (see Shimmer), so they
    // sweep together. Flat with Reduce motion.
    property int shimmering: 0
    property real shimmerPhase: 0
    NumberAnimation on shimmerPhase {
        running: page.visible && page.shimmering > 0 && !Theme.reduceMotion
        from: 0.001; to: 1; duration: Theme.dur.pulse; loops: Animation.Infinite
    }

    // --- Backdrop ---
    // The show's (or movie's) backdrop, whichever episode is focused: stills are small and may give the episode away; its
    // tile shows it.
    ImmersiveBackdrop {
        id: hero
        anchors.fill: parent
        sideShade: false
        card: page.d.id !== undefined ? page.d : null
    }
    // Art fades to dark at the bottom, where the info sits. No shade from the left. A show's info sits higher, above the season tabs and episodes, so its fade reaches higher and is solid sooner.
    Scrim {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Math.round(parent.height * (page.hasStrip ? 0.95 : 0.75))
        from: 0
        to: 1
        end: page.hasStrip ? 0.6 : 0.7
    }

    // --- Info ---
    Row {
        id: info
        // Bottom of the screen, over the dark fade: above the hints for a movie, above the season tabs and episodes for a show.
        anchors { left: parent.left; leftMargin: Theme.gutter; right: parent.right; rightMargin: Theme.gutter
                  bottom: page.hasStrip ? seasonsCol.top : hints.top
                  bottomMargin: page.hasStrip ? Theme.gap(24) : Theme.gap(20) }
        spacing: Theme.space(32)
        opacity: page.infoIn
        transform: Translate { y: Theme.reduceMotion ? 0 : (1 - page.infoIn) * Theme.px(24) }

        // The cover is as tall as the info beside it, in its 2:3 shape. Posters are fetched at 342×513, sharp at any size here.
        PosterCard {
            id: poster
            card: page.d
            showLabel: false
            showCount: false   // the season tabs carry the counts here
            showProgress: false
            fadeWhenWatched: false   // the Watched button says it; the cover stays as it is
            // Its size follows the info's height, which settles as the page lays out. Decode once at the poster width (342) so it does not blink on resize.
            artSourceWidth: ArtKeeper.pageCoverWidth
            loadAsync: false
            showFavorite: false      // so does the Favorite button's red heart
            visible: !page.isShow && (!page.hasStrip || page.height > Theme.px(700))   // a show's page has no cover for now
            readonly property real fitH: infoCol.height
            artHeight: fitH
            artWidth: Math.round(fitH * 2 / 3)
            anchors.bottom: parent.bottom
        }

        Column {
            id: infoCol
            // Room for the widest cover the info can ask for, not the cover's own width: the cover follows the column height, which follows its wrapping, which would follow its width (a loop).
            width: info.width - (poster.visible ? Theme.px(270) + info.spacing : 0)
            spacing: Theme.pad(12)
            anchors.bottom: parent.bottom

            TitleLogo {
                width: parent.width
                title: page.d.title || ""
                logo: page.d.logo || ""
            }
            // One line and one description under the logo: the focused episode's while moving through episodes, else the title's. Never both.
            Label {
                role: "body"
                width: parent.width
                text: page.textEpisode ? Theme.episodeLine(page.textEpisode)
                                          : Theme.metaLine(page.d.subtitle, page.d.rating, page.d.genres)
                // Plain text colour; the accent is kept for the rating.
                textFormat: Text.StyledText
                elide: Text.ElideRight
            }
            // Who directed or created it: the label dim, the names in the text colour. It stays while moving through episodes, since it is the series' credit.
            Label {
                role: "body"
                width: parent.width
                visible: text !== ""
                text: page.d.credit ? Theme.mute(page.d.creditLabel) + " " + Theme.escapeHtml(page.d.credit) : ""
                textFormat: Text.StyledText
                elide: Text.ElideRight
            }
            // The description: focusable when cut (▲ from the buttons). Focus expands it in place; B or ▼ collapses it.
            FocusScope {
                id: descBox
                // A readable measure (about 65 characters per line), not the full width.
                width: Math.min(parent.width, Theme.fontBody * 34)
                // The text's real line pitch: a rounded-up guess drifts, and the expanded box would end half way through its last line.
                readonly property real lineH: overview.lineCount > 0 ? overview.contentHeight / overview.lineCount
                                                                     : overviewMetrics.lineSpacing * overview.lineHeight
                // As tall as the text, up to five lines. Longer text scrolls inside (▲▼).
                height: Math.min(overview.height, lineH * page.descLines)
                activeFocusOnTab: false
                onActiveFocusChanged: if (!activeFocus) descFlick.contentY = 0

                // Focus: a thin accent bar in the gutter and brighter text. Quiet over busy art; nothing moves.
                Rectangle {
                    x: -Theme.px(12)
                    y: Theme.px(1)
                    width: Theme.px(2)
                    height: parent.height - Theme.px(2)
                    radius: width / 2
                    color: Theme.accent
                    opacity: descBox.activeFocus ? 1 : 0
                    Fade on opacity { duration: Theme.anim; easing: Easing.OutCubic }
                }
                ScrollPane {
                    id: descFlick
                    anchors.fill: parent
                    step: descBox.lineH * 2
                    layer.enabled: descEdges.active
                    layer.effect: descEdges.effect
                    interactive: descBox.activeFocus && contentHeight > height
                    contentHeight: overview.height
                    Label {
                        id: overview
                        role: "body"
                        width: descBox.width
                        verticalAlignment: Text.AlignTop
                        readonly property var ep: page.textEpisode
                        readonly property bool missing: !!ep && !ep.episodeOverview
                        text: ep ? (missing ? qsTr("No description for this episode.") : ep.episodeOverview)
                                 : (page.d.overview || (page.d.matched === false ? qsTr("No description yet. Choose Identify to find one.") : ""))
                        color: missing ? Theme.textFaint : descBox.activeFocus ? Theme.text : Theme.textSoft
                        lineHeight: 1.15
                        wrapMode: Text.Wrap
                        maximumLineCount: descBox.activeFocus ? 1000 : page.descLines
                        elide: Text.ElideRight
                    }
                }
                FontMetrics { id: overviewMetrics; font: overview.font }
                // The text fades out where more is hidden, above or below.
                EdgeMask { id: descEdges; view: descFlick; vertical: true; fade: descBox.lineH }
                TapHandler { enabled: page.descCut; onTapped: descBox.forceActiveFocus() }
                Keys.onUpPressed: descFlick.scrollBy(-1)
                Keys.onDownPressed: { if (!descFlick.scrollBy(1)) actions.forceActiveFocus() }
                Keys.onEscapePressed: actions.forceActiveFocus()
                Keys.onBackPressed: actions.forceActiveFocus()
            }

            Item { width: 1; height: Theme.px(6) }

            // Actions. If they don't fit beside the cover, the row scrolls in its own box and fades out at the side that hides buttons.
            Item {
                width: parent.width
                height: Theme.controlH
                clip: true
                ListView {
                    id: actions
                    anchors.fill: parent
                    layer.enabled: actionEdges.active
                    layer.effect: actionEdges.effect
                    orientation: ListView.Horizontal
                    spacing: Theme.pad(12)
                    focus: true
                    interactive: false
                    keyNavigationEnabled: true
                    model: page.actionList
                    delegate: Button {
                        id: actionBtn
                        required property string modelData
                        text: page.actionText(modelData)
                        icon.name: page.actionIcons[modelData]
                        tone: modelData === "play" || modelData === "resume" ? "accent" : "neutral"
                        checked: modelData === "watched" ? page.d.watched === true : modelData === "favorite" ? page.d.favorite === true : false
                        iconColor: !checked ? "transparent" : modelData === "watched" ? Theme.good : modelData === "favorite" ? Theme.danger : "transparent"
                        focus: ListView.isCurrentItem
                        onActivated: page.action(modelData, actionBtn)
                    }
                    Keys.onDownPressed: {
                        if (page.isShow) seasonTabs.forceActiveFocus()
                        else if (page.hasStrip) episodeList.forceActiveFocus()
                    }
                    Keys.onUpPressed: if (page.descCut) descBox.forceActiveFocus()
                }
                EdgeMask { id: actionEdges; view: actions }
            }
        }
    }

    function tileMenu(card) {
        if (!hasVersions) { app.episodeMenu(card); return }
        // The menu can make this file another movie. The page stays with the movie, through one of the others.
        const other = d.versions.find(function(v) { return v.id !== card.id })
        if (other) itemId = other.id
        app.versionMenu(card)
    }

    // Watched and Favorite change the page at once. The library's refresh arrives in batches about 0.4 s later and then agrees.
    function action(key, button) {
        switch (key) {
        case "play": app.startPlayer(d.playId, 0); break
        case "resume": app.startPlayer(d.playId, d.position || library.playInfo(d.playId).position); break
        case "restart": app.startPlayer(d.playId, 0); break
        case "trailer": app.openTrailer(d.trailer, d.title, d.logo); break
        case "watched":
            if (button) button.pulse()
            keepFocusedAction()
            library.setWatched(type === "movie" ? "movie" : "show", d.id, !d.watched)
            // Either way the position goes back to the start, so Resume goes too.
            d = Object.assign({}, d, { watched: !d.watched, resume: false, position: 0 })
            break
        case "favorite":
            if (button) button.pulse()
            library.toggleFavorite(type === "movie" ? "movie" : "show", d.id)
            d = Object.assign({}, d, { favorite: !d.favorite })
            break
        case "more": app.titleMenu({ type: type === "movie" ? "movie" : "show", id: d.id }, true); break
        case "identify": app.openIdentify(type === "movie" ? "movie" : "show", d.id, d.title, d.year); break
        }
    }

    // --- Seasons & episodes ---
    Column {
        id: seasonsCol
        visible: page.hasStrip
        anchors { left: parent.left; right: parent.right; bottom: hints.top; bottomMargin: Theme.gap(16) }
        spacing: Theme.pad(14)
        opacity: page.listIn
        transform: Translate { y: Theme.reduceMotion ? 0 : (1 - page.listIn) * Theme.px(16) }

        ListView {
            id: seasonTabs
            visible: page.isShow   // a film's parts have no seasons
            x: Theme.gutter
            width: parent.width - Theme.gutter * 2
            height: Theme.tabH
            orientation: ListView.Horizontal
            spacing: Theme.pad(8)
            model: page.d.seasons || []
            currentIndex: page.tabIndex
            keyNavigationEnabled: false
            // A refreshed season list is a new model, which scrolls the row back to the first tab: keep the selected one in view.
            onModelChanged: Qt.callLater(function() { seasonTabs.positionViewAtIndex(page.tabIndex, ListView.Contain) })
            delegate: TabPill {
                required property var modelData
                required property int index
                label: (modelData.favorites ? "♥  " : "") + modelData.title + (modelData.watched ? "  ✓" : "")
                // How many episodes (the chip turns the accent colour when some are new; a watched season has its ✓).
                count: !modelData.episodes || modelData.episodes.length === 0 ? "" : modelData.episodes.length
                news: page.newIn(modelData)
                sel: index === page.tabIndex
                lit: sel && seasonTabs.activeFocus
                height: seasonTabs.height
                pressedLook: seasonMouse.pressed
                // Hold A on the lit tab, or press and hold it: the accent draws round the pill and the season's actions
                // open (as Sort & filter does on Home's tabs).
                HoldRing {
                    radius: parent.radius
                    active: modelData.season >= 0 && ((parent.lit && seasonHold.down) || seasonMouse.pressedLook)
                    delay: parent.lit && seasonHold.down ? Theme.ringDelay : Theme.mouseRingDelay
                }
                HoldMouseArea {
                    id: seasonMouse
                    anchors.fill: parent
                    clickText: qsTr("Show")
                    holdText: modelData.season >= 0 ? qsTr("Season actions") : ""
                    onClicked: page.goSeason(index)
                    onHeld: { page.goSeason(index); page.seasonMenu(modelData) }
                }
            }
            HoldAction {
                id: seasonHold
                scope: seasonTabs
                onTap: episodeList.forceActiveFocus()
                onHeld: page.seasonMenu(page.season)
            }
            Keys.onLeftPressed: page.goSeason(page.tabIndex - 1)
            Keys.onRightPressed: page.goSeason(page.tabIndex + 1)
            Keys.onUpPressed: actions.forceActiveFocus()
            Keys.onDownPressed: episodeList.forceActiveFocus()
            Keys.onReturnPressed: (e) => seasonHold.pressed(e)
            Keys.onEnterPressed: (e) => seasonHold.pressed(e)
            Keys.onReleased: (e) => seasonHold.keyReleased(e)
            Keys.onPressed: (e) => {
                if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && page.season) {
                    if (!e.isAutoRepeat) page.seasonMenu(page.season)
                    e.accepted = true
                } else if (e.key === Qt.Key_F2 && page.season) {
                    // (not for the Favorites tab, which isn't a real season)
                    if (page.season.season >= 0)
                        library.setSeasonWatched(page.d.id, page.season.season, !page.season.watched)
                    e.accepted = true
                }
            }
        }

        FocusList {
            id: episodeList
            width: parent.width
            // Faded as one picture while the season changes (as Home's grid): part by part, a watched episode's dark layer
            // fades with its still and it looks no darker than the others until the fade ends.
            layer.enabled: seasonAnim.running
            height: Theme.px(135) + Theme.px(56)
            orientation: ListView.Horizontal
            spacing: Theme.gap(16)
            leftMargin: Theme.gutter
            rightMargin: Theme.gutter
            preferredHighlightBegin: Theme.gutter
            // The farthest the focused tile's edge may reach: short of the margin, so the next episode always shows.
            preferredHighlightEnd: width - Theme.gutter - page.stripTileW
            travel: Theme.dur.cursorWide
            model: episodeKeys
            cacheBuffer: Theme.px(1000)
            // The backdrop slides the way focus moves, as on the home screen.
            property int lastIndex: 0
            onCurrentIndexChanged: {
                hero.direction = currentIndex >= lastIndex ? 1 : -1
                lastIndex = currentIndex
            }
            delegate: PosterCard {
                required property int index
                landscape: true
                // On the Favorites tab every episode is one: no heart needed.
                showFavorite: !(page.season && page.season.favorites)
                artWidth: page.stripTileW   // placeInStrip counts on it
                card: page.episodes[index] || ({})
                waitForFrame: true
                shimmerPhase: page.shimmerPhase
                property bool counted: false
                function count() {
                    if (shimmering === counted) return
                    counted = shimmering
                    page.shimmering += counted ? 1 : -1
                }
                onShimmeringChanged: count()
                Component.onCompleted: count()
                Component.onDestruction: if (counted) page.shimmering -= 1
                showNew: !page.seenNew[card.id]
                onNewSeen: { const s = Object.assign({}, page.seenNew); s[card.id] = true; page.seenNew = s }
                focused: ListView.isCurrentItem && episodeList.activeFocus
                holding: focused && episodeHold.down
                pressed: epMouse.pressedLook
                hovered: epMouse.containsMouse
                HoldMouseArea {
                    id: epMouse
                    anchors.fill: parent
                    clickText: qsTr("Play")
                    holdText: qsTr("More options")
                    // Selects it too, so focus comes back to it after playback.
                    onClicked: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); app.playItem(page.episodes[index].id) }
                    onHeld: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); page.tileMenu(page.episodes[index]) }
                }
            }
            // Tap A plays, hold A (or ☰) opens the episode menu.
            HoldAction {
                id: episodeHold
                scope: episodeList
                onTap: if (episodeList.currentIndex >= 0) app.playItem(page.episodes[episodeList.currentIndex].id)
                onHeld: if (episodeList.currentIndex >= 0) page.tileMenu(page.episodes[episodeList.currentIndex])
            }
            Keys.onUpPressed: page.isShow ? seasonTabs.forceActiveFocus() : actions.forceActiveFocus()
            Keys.onReturnPressed: (e) => episodeHold.pressed(e)
            Keys.onEnterPressed: (e) => episodeHold.pressed(e)
            Keys.onReleased: (e) => episodeHold.keyReleased(e)
            Keys.onPressed: (e) => {
                const ep = page.episodes[currentIndex]
                if (e.key === Qt.Key_F2 && ep) {
                    if (page.hasVersions) library.setWatched("movie", page.d.id, !page.d.watched)
                    else library.setWatched("episode", ep.id, !ep.watched)
                    e.accepted = true
                } else if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && ep) {
                    page.tileMenu(ep)
                    e.accepted = true
                } else if (e.key === Qt.Key_PageDown && page.tabIndex < seasonTabs.count - 1) {
                    page.goSeason(page.tabIndex + 1); e.accepted = true
                } else if (e.key === Qt.Key_PageUp && page.tabIndex > 0) {
                    page.goSeason(page.tabIndex - 1); e.accepted = true
                }
            }
        }
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: descBox.activeFocus
               ? [{ btn: "▲▼", text: qsTr("Scroll") }, { btn: "B", text: qsTr("Back") }]
               : episodeList.activeFocus
               ? [{ btn: "A", text: qsTr("Play") }, { btn: "A", text: qsTr("More options"), hold: true }, { btn: "☰", text: qsTr("More options") }, { btn: "X", text: (page.hasVersions ? page.d.watched : page.focusedEpisode && page.focusedEpisode.watched) ? qsTr("Mark unwatched") : qsTr("Mark watched") }]
                 .concat(page.isShow ? [{ btn: "LB/RB", text: qsTr("Season") }] : [])
                 .concat([{ btn: "B", text: qsTr("Back") }])
               : seasonTabs.activeFocus
               ? [{ btn: "◀▶", text: qsTr("Season") }]
                 .concat(page.season && page.season.season >= 0 ? [{ btn: "A", text: qsTr("Season actions"), hold: true }, { btn: "☰", text: qsTr("More options") }] : [])
                 .concat([{ btn: "X", text: page.season && page.season.watched ? qsTr("Mark season unwatched") : qsTr("Mark season watched") }, { btn: "B", text: qsTr("Back") }])
               : [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
    }

}
