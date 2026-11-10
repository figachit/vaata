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
    readonly property bool hasStrip: isShow || hasParts
    // Episodes that arrived since the page was last looked at and have not
    // been focused yet (the library remembers focused ones; this keeps the
    // page itself in step without reloading it).
    property var seenNew: ({})
    function newIn(season) {
        var eps = season && season.episodes ? season.episodes : []
        return eps.filter(function(e) { return e.isNew && !seenNew[e.id] }).length
    }
    property int seasonIndex: 0
    readonly property var season: isShow && d.seasons && d.seasons.length > 0 ? d.seasons[Math.min(seasonIndex, d.seasons.length - 1)] : null
    readonly property var episodes: season ? season.episodes : hasParts ? d.parts : []
    readonly property var focusedEpisode: episodeList.activeFocus && episodeList.currentIndex >= 0 ? episodes[episodeList.currentIndex] : null
    // The info line and description follow the focused episode; a film's
    // parts have none of their own, so it keeps the film's.
    readonly property var textEpisode: isShow ? focusedEpisode : null

    function refresh() {
        var first = d.id === undefined
        keepFocusedAction()
        // The season shown, by number: the Favorites tab (-1) comes and goes,
        // and the tabs after it shift.
        var shown = season ? season.season : undefined
        d = library.details(type, itemId)
        if (!first && isShow && d.seasons && shown !== undefined) {
            var at = d.seasons.findIndex(function(s) { return s.season === shown })
            seasonIndex = at >= 0 ? at : Math.min(seasonIndex, d.seasons.length - 1)
        }
        if (first && hasStrip) placeToPlay()
        // Back from playing: the episode to watch next may have changed (the
        // player went on to the next one), so the strip follows it. A short
        // window after returning only, so a later scroll of the strip stays.
        else if (hasStrip && returning && onTop && d.playId !== placedPlayId) placeToPlay()
    }
    // Opens the season of the episode we'd play next (a film's parts have
    // none), on that episode or part.
    property int placedPlayId: -1
    property bool returning: false
    onOnTopChanged: { if (!onTop) returning = true; else if (returning) returnTimer.restart() }
    Timer { id: returnTimer; interval: 2500; onTriggered: page.returning = false }
    function placeToPlay() {
        placedPlayId = d.playId
        if (isShow && d.seasons)
            for (var i = 0; i < d.seasons.length; ++i)
                if (d.seasons[i].season === d.playSeason) seasonIndex = i
        Qt.callLater(function() {
            for (var j = 0; j < page.episodes.length; ++j)
                if (page.episodes[j].id === d.playId) page.placeInStrip(j)
        })
    }
    // Where a season's strip starts: on the first episode not watched yet
    // (the watched ones are behind it, a ◀ away), or its first when all are.
    function firstUnwatched(eps) {
        for (var i = 0; i < eps.length; ++i)
            if (!eps[i].watched) return i
        return 0
    }
    // Selects a tile in the strip and scrolls it into place before the page
    // shows (nothing slides in). A series opens on the episode to watch next
    // as the first tile: what's already watched is behind it, a ◀ away. A
    // film's parts open where moving along the strip would leave the part:
    // in place while it fits, else at the strip's resting spot. Either way
    // the strip can't scroll past its last episode.
    function placeInStrip(j) {
        var at = page.isShow ? episodeList.preferredHighlightBegin                   // first, at the left margin
                             : episodeList.preferredHighlightEnd - page.stripTileW // furthest a tile's start may sit
        Theme.placeAt(episodeList, j, page.stripTileW, page.episodes.length, at)
    }
    readonly property real stripTileW: Theme.px(240)

    // --- Reading a long description -----------------------------------------
    // A description that is cut ("…") can be focused (▲ from the buttons) and
    // read by scrolling inside its own block (▲▼). The block never changes
    // size, so nothing around it moves.
    readonly property bool descCut: !textEpisode && overview.truncated
    readonly property int descLines: 5   // how much shows before it is cut
    Component.onCompleted: { refresh(); enterAnim.start() }

    // Entrance: the backdrop is already up (it matches home's), so only the
    // information arrives: it rises into place, the episodes just after.
    // Reduce motion: a plain fade. Going back is StackView's quick fade.
    property real infoIn: 0
    property real listIn: 0
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: page; property: "infoIn"; from: 0; to: 1; duration: Theme.reduceMotion ? 250 : 450; easing.type: Theme.enterEasing }
        SequentialAnimation {
            PauseAnimation { duration: Theme.reduceMotion ? 0 : 60 }
            NumberAnimation { target: page; property: "listIn"; from: 0; to: 1; duration: Theme.reduceMotion ? 250 : 450; easing.type: Theme.enterEasing }
        }
    }

    // The action buttons. The list only changes when a button comes or
    // goes (Resume after watching, a trailer found), not on every refresh:
    // a string only notifies when it really changes, so the buttons aren't
    // rebuilt (and don't blink) when Watched or Favorite flips.
    readonly property string actionKeys: {
        var a = [d.resume ? "resume" : "play"]
        if (d.resume) a.push("restart")
        if (d.trailer) a.push("trailer")
        a.push("watched", "favorite")
        if (d.id !== undefined && !d.matched) a.push("identify")   // Change artwork lives in the ⋯ menu
        a.push("more")
        return a.join(",")
    }
    readonly property var actionList: actionKeys.split(",")
    // Focus stays on the same button when others come or go. The key is
    // taken before `d` changes (a new model resets the list to its start);
    // Play and Resume stand in for each other.
    property string restoreKey: ""
    function keepFocusedAction() {
        var i = actions.currentIndex
        restoreKey = i >= 0 && i < actionList.length ? actionList[i] : ""
    }
    onActionKeysChanged: Qt.callLater(function() {
        var k = page.restoreKey
        var i = page.actionList.indexOf(k)
        if (i < 0 && (k === "play" || k === "restart")) i = page.actionList.indexOf("resume")
        if (i < 0 && k === "resume") i = page.actionList.indexOf("play")
        actions.currentIndex = Math.max(0, i)
    })
    function actionText(k) {
        switch (k) {
        case "play": return hasStrip && d.playLabel ? qsTr("Play %1").arg(d.playLabel) : qsTr("Play")
        // "Resume S1:E2" / "Resume Part 2"; a film, "Resume from 29:33" (as in the menus)
        case "resume": return hasStrip ? qsTr("Resume %1").arg(d.playLabel) : qsTr("Resume from %1").arg(Theme.formatTime(d.position))
        case "restart": return qsTr("Start over")
        case "trailer": return qsTr("Trailer")
        case "watched": return d.watched ? qsTr("Watched") : qsTr("Mark watched")
        case "favorite": return qsTr("Favorite")
        case "identify": return qsTr("Identify…")
        }
        return ""
    }
    readonly property var actionIcons: ({ play: "play", resume: "play", restart: "restart", trailer: "film", watched: "check",
                                          favorite: "heart", identify: "edit", more: "more" })

    // Season change: the episodes slide out the way you went and the new
    // season's slide in (like home's categories). Tabs follow at once.
    property int slideDir: 1
    property int pendingSeason: 0
    readonly property int tabIndex: seasonAnim.running ? pendingSeason : seasonIndex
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
            NumberAnimation { target: episodeList; property: "x"; to: Theme.reduceMotion ? 0 : -page.slideDir * page.width * 0.08; duration: 100; easing.type: Easing.InCubic }
            NumberAnimation { target: episodeList; property: "opacity"; to: 0; duration: 100 }
        }
        ScriptAction {
            script: {
                page.seasonIndex = page.pendingSeason
                var at = page.firstUnwatched(page.episodes)
                if (at > 0) {
                    page.placeInStrip(at)
                } else {
                    episodeList.currentIndex = 0
                    // Start of the list with its gutter showing (positionViewAt-
                    // Beginning would scroll the gutter away).
                    episodeList.contentX = episodeList.originX - episodeList.leftMargin
                }
                episodeList.x = Theme.reduceMotion ? 0 : page.slideDir * page.width * 0.08
            }
        }
        ParallelAnimation {
            NumberAnimation { target: episodeList; property: "x"; to: 0; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: episodeList; property: "opacity"; to: 1; duration: 220 }
        }
    }
    onEpisodesChanged: Theme.syncView(episodeList, episodeKeys, episodes, Theme.cardKey)
    ListModel { id: episodeKeys }

    // --- Backdrop ------------------------------------------------------------
    // The show's (or movie's) backdrop; while moving through episodes, the
    // focused episode's still, cross-faded as on the home screen. Episodes
    // without a still keep the show's backdrop (or its aurora).
    Hero {
        id: hero
        anchors.fill: parent
        sideShade: false
        card: page.focusedEpisode && page.focusedEpisode.still
              ? { still: page.focusedEpisode.still, title: page.d.title || "" }
              : (page.d.id !== undefined ? page.d : null)
    }
    // The info sits at the bottom: fade the art to dark there. No shade
    // from the left: the whole picture shows above the info.
    Scrim {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.75
        from: 0
        to: 1
        end: 0.7
    }

    // --- Info --------------------------------------------------------------
    Row {
        id: info
        // Bottom of the screen, over the dark fade: above the hints for a
        // movie, above the season tabs and episodes for a show.
        anchors { left: parent.left; leftMargin: Theme.gutter; right: parent.right; rightMargin: Theme.gutter
                  bottom: page.hasStrip ? seasonsCol.top : hints.top
                  bottomMargin: page.hasStrip ? Theme.px(24) : Theme.px(20) }
        spacing: Theme.px(32)
        opacity: page.infoIn
        transform: Translate { y: Theme.reduceMotion ? 0 : (1 - page.infoIn) * Theme.px(24) }

        // The cover is exactly as tall as the info beside it, in its 2:3
        // shape: its top lines up with the logo's, its bottom with the
        // buttons'. (Posters are fetched at 342×513, sharp at any size here.)
        PosterCard {
            id: poster
            card: page.d
            showLabel: false
            showCount: false   // the season tabs carry the counts here
            fadeWhenWatched: false   // the Watched button says it; the cover stays as it is
            // Its size follows the info's height, which settles as the page
            // lays out: decode once at the posters' own width (342), at once,
            // so it shows in the first frame and doesn't blink on resizing.
            artSourceWidth: 342
            loadAsync: false
            showFavorite: false      // so does the Favorite button's red heart
            visible: !page.hasStrip || page.height > Theme.px(700)
            readonly property real fitH: infoCol.height
            artHeight: fitH
            artWidth: Math.round(fitH * 2 / 3)
            anchors.bottom: parent.bottom
        }

        Column {
            id: infoCol
            // Room for the widest cover the info can call for, rather than
            // the cover's actual width: the cover follows this column's
            // height, which follows its text wrapping, which would follow
            // its width (a loop). The text is capped narrower than this.
            width: info.width - (poster.visible ? Theme.px(270) + info.spacing : 0)
            spacing: Theme.px(12)
            anchors.bottom: parent.bottom

            TitleLogo {
                width: parent.width
                title: page.d.title || ""
                logo: page.d.logo || ""
                useLogo: settings.titleLogos === "both" || settings.titleLogos === "details"
            }
            // One line and one description under the logo: the focused
            // episode's while moving through episodes, else the title's own.
            // Never both, so the page reads as one thing at a time.
            Text {
                width: parent.width
                text: page.textEpisode ? Theme.episodeLine(page.textEpisode)
                                          : Theme.metaLine(page.d.subtitle, page.d.rating, page.d.genres)
                // Plain text colour; the accent is kept for the rating.
                textFormat: Text.StyledText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                elide: Text.ElideRight
            }
            // The description: focusable when it's cut (▲ from the buttons),
            // A expands it in place, A / B / ▼ collapse it.
            FocusScope {
                id: descBox
                // A readable measure (about 65 characters per line), not the full width.
                width: Math.min(parent.width, Theme.fontBody * 34)
                // The text's real line pitch (a rounded-up guess drifts, and the
                // expanded box then ends half way through its last line).
                readonly property real lineH: overview.lineCount > 0 ? overview.contentHeight / overview.lineCount
                                                                     : overviewMetrics.lineSpacing * overview.lineHeight
                // A show's is always five lines, whatever the text (most
                // descriptions fit in five): moving through the episodes swaps
                // the text, and the cover and buttons must not follow its
                // length. A film's is as tall as its text, up to five lines.
                // Longer scrolls inside (▲▼).
                height: page.isShow ? lineH * page.descLines : Math.min(overview.height, lineH * page.descLines)
                activeFocusOnTab: false
                onActiveFocusChanged: if (!activeFocus) descFlick.contentY = 0

                // Focus: a thin accent bar in the gutter beside the text, and
                // the text itself brightens (below). Quiet over busy artwork;
                // nothing moves.
                Rectangle {
                    x: -Theme.px(12)
                    y: Theme.px(1)
                    width: Theme.px(2)
                    height: parent.height - Theme.px(2)
                    radius: width / 2
                    color: Theme.accent
                    opacity: descBox.activeFocus ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.anim } }
                }
                Flickable {
                    id: descFlick
                    anchors.fill: parent
                    clip: true
                    layer.enabled: descEdges.active
                    layer.effect: descEdges.effect
                    interactive: descBox.activeFocus && contentHeight > height
                    contentHeight: overview.height
                    boundsBehavior: Flickable.StopAtBounds
                    Behavior on contentY { enabled: !Theme.reduceMotion; NumberAnimation { duration: Theme.move(150) } }
                    Text {
                        id: overview
                        width: descBox.width
                        verticalAlignment: Text.AlignTop
                        readonly property var ep: page.textEpisode
                        readonly property bool missing: !!ep && !ep.episodeOverview
                        text: ep ? (missing ? qsTr("No description for this episode.") : ep.episodeOverview)
                                 : (page.d.overview || (page.d.matched === false ? qsTr("No description. Use Identify to match this title.") : ""))
                        color: missing ? Theme.textFaint : descBox.activeFocus ? Theme.text : Theme.textSoft
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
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
                function scroll(dir) {
                    var max = Math.max(0, descFlick.contentHeight - descFlick.height)
                    var to = Math.max(0, Math.min(max, descFlick.contentY + dir * lineH * 2))
                    if (to === descFlick.contentY) return false
                    descFlick.contentY = to
                    return true
                }
                Keys.onUpPressed: scroll(-1)
                Keys.onDownPressed: { if (!scroll(1)) actions.forceActiveFocus() }
                Keys.onEscapePressed: actions.forceActiveFocus()   // collapses on the way (focus leaves)
                Keys.onBackPressed: actions.forceActiveFocus()
            }

            Item { width: 1; height: Theme.px(6) }

            // Actions. If they ever don't fit beside the cover, the row scrolls
            // inside its own box and the buttons fade out at the side that hides some.
            Item {
                width: parent.width
                height: Theme.px(44)   // exactly the buttons' height (see the cover alignment)
                clip: true
                ListView {
                    id: actions
                    anchors.fill: parent
                    layer.enabled: actionEdges.active
                    layer.effect: actionEdges.effect
                    orientation: ListView.Horizontal
                    spacing: Theme.px(12)
                    focus: true
                    interactive: false
                    keyNavigationEnabled: true
                    model: page.actionList
                    delegate: Button {
                        id: actionBtn
                        required property string modelData
                        text: page.actionText(modelData)
                        icon: page.actionIcons[modelData]
                        primary: modelData === "play" || modelData === "resume"
                        checked: modelData === "watched" ? page.d.watched === true : modelData === "favorite" ? page.d.favorite === true : false
                        checkedTint: modelData === "watched" ? Theme.good : modelData === "favorite" ? Theme.danger : "transparent"
                        focus: ListView.isCurrentItem
                        onActivated: page.action(modelData, actionBtn)
                    }
                    Keys.onDownPressed: {
                        if (page.isShow) seasonTabs.forceActiveFocus()
                        else if (page.hasParts) episodeList.forceActiveFocus()
                    }
                    Keys.onUpPressed: if (page.descCut) descBox.forceActiveFocus()
                }
                EdgeMask { id: actionEdges; view: actions }
            }
        }
    }

    // Watched and Favorite change the page at once (the library's refresh
    // comes in batches, about 0.4 s later, and then agrees).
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

    // --- Seasons & episodes -------------------------------------------------
    Column {
        id: seasonsCol
        visible: page.hasStrip
        anchors { left: parent.left; right: parent.right; bottom: hints.top; bottomMargin: Theme.px(16) }
        spacing: Theme.px(14)
        opacity: page.listIn
        transform: Translate { y: Theme.reduceMotion ? 0 : (1 - page.listIn) * Theme.px(16) }

        ListView {
            id: seasonTabs
            visible: page.isShow   // a film's parts have no seasons
            x: Theme.gutter
            width: parent.width - Theme.gutter * 2
            height: Theme.px(40)
            orientation: ListView.Horizontal
            spacing: Theme.px(8)
            model: page.d.seasons || []
            currentIndex: page.tabIndex
            keyNavigationEnabled: false
            // A refreshed season list is a new model, and a new model scrolls the row
            // back to the first tab: keep the selected one in view.
            onModelChanged: Qt.callLater(function() { seasonTabs.positionViewAtIndex(page.tabIndex, ListView.Contain) })
            delegate: TabPill {
                required property var modelData
                required property int index
                label: (modelData.favorites ? "♥  " : "") + modelData.title + (modelData.watched ? "  ✓" : "")
                // Watched of all, like the cover's badge (the Favorites tab just counts).
                count: !modelData.episodes || modelData.episodes.length === 0 ? ""
                     : modelData.favorites ? modelData.episodes.length
                     : modelData.episodes.filter(function(e) { return e.watched }).length + "/" + modelData.episodes.length
                news: page.newIn(modelData)
                chip: true
                sel: index === page.tabIndex
                lit: sel && seasonTabs.activeFocus
                height: seasonTabs.height
                pressedLook: seasonMouse.pressed
                MouseArea { id: seasonMouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.goSeason(index) }
            }
            Keys.onLeftPressed: page.goSeason(page.tabIndex - 1)
            Keys.onRightPressed: page.goSeason(page.tabIndex + 1)
            Keys.onUpPressed: actions.forceActiveFocus()
            Keys.onDownPressed: episodeList.forceActiveFocus()
            Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; episodeList.forceActiveFocus() }
            Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; episodeList.forceActiveFocus() }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_F2 && page.season) {
                    // (not for the Favorites tab, which isn't a real season)
                    if (page.season.season >= 0)
                        library.setSeasonWatched(page.d.id, page.season.season, !page.season.watched)
                    e.accepted = true
                }
            }
        }

        ListView {
            id: episodeList
            width: parent.width
            height: Theme.px(135) + Theme.px(56)
            orientation: ListView.Horizontal
            spacing: Theme.px(16)
            leftMargin: Theme.gutter
            rightMargin: Theme.gutter
            preferredHighlightBegin: Theme.gutter
            // Where the focused tile's far edge may reach: a tile short of the
            // margin, so the next episode always shows (see placeInStrip).
            preferredHighlightEnd: width - Theme.gutter - page.stripTileW
            highlightRangeMode: ListView.ApplyRange
            highlightMoveDuration: 200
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
                showNew: !page.seenNew[card.id]
                onNewSeen: { var s = Object.assign({}, page.seenNew); s[card.id] = true; page.seenNew = s }
                focused: ListView.isCurrentItem && episodeList.activeFocus
                holding: focused && episodeHold.down
                pressed: epMouse.pressedLook
                hovered: epMouse.containsMouse
                HoldMouseArea {
                    id: epMouse
                    anchors.fill: parent
                    // Selects it too, so focus comes back to it after playback.
                    onClicked: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); app.playItem(page.episodes[index].id) }
                    onHeld: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); app.episodeMenu(page.episodes[index]) }
                }
            }
            // Tap A plays, hold A (or ☰) opens the episode menu.
            HoldAction {
                id: episodeHold
                scope: episodeList
                onTap: if (episodeList.currentIndex >= 0) app.playItem(page.episodes[episodeList.currentIndex].id)
                onHeld: app.episodeMenu(page.episodes[episodeList.currentIndex])
            }
            Keys.onUpPressed: page.isShow ? seasonTabs.forceActiveFocus() : actions.forceActiveFocus()
            Keys.onReturnPressed: (e) => episodeHold.pressed(e)
            Keys.onEnterPressed: (e) => episodeHold.pressed(e)
            Keys.onReleased: (e) => episodeHold.keyReleased(e)
            Keys.onPressed: (e) => {
                var ep = page.episodes[currentIndex]
                if (e.key === Qt.Key_F2 && ep) {
                    library.setWatched("episode", ep.id, !ep.watched)
                    e.accepted = true
                } else if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && ep) {
                    app.episodeMenu(ep)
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
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: descBox.activeFocus
               ? [{ btn: "▲▼", text: qsTr("Scroll") }, { btn: "B", text: qsTr("Back") }]
               : episodeList.activeFocus
               ? [{ btn: "A", text: qsTr("Play") }, { btn: "☰", text: qsTr("Options") }, { btn: "X", text: page.focusedEpisode && page.focusedEpisode.watched ? qsTr("Mark unwatched") : qsTr("Mark watched") }]
                 .concat(page.isShow ? [{ btn: "LB/RB", text: qsTr("Season") }] : [])   // a film's parts have no seasons
                 .concat([{ btn: "B", text: qsTr("Back") }])
               : seasonTabs.activeFocus
               ? [{ btn: "◀▶", text: qsTr("Season") }, { btn: "X", text: page.season && page.season.watched ? qsTr("Mark season unwatched") : qsTr("Mark season watched") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
    }

}
