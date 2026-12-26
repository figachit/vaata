pragma ComponentBehavior: Bound
import QtQuick

LibraryPage {
    id: page
    opaque: false
    followLibrary: true
    onLibraryChanged: refresh()
    property string type: "movie"
    property int itemId: 0
    property var d: ({})
    readonly property bool isShow: type !== "movie"
    readonly property bool hasParts: !isShow && !!d.parts && d.parts.length > 1
    readonly property bool hasVersions: !isShow && !!d.versions && d.versions.length > 1
    readonly property bool hasStrip: isShow || hasParts || hasVersions
    onHasStripChanged: if (!hasStrip && onTop && !actions.activeFocus) actions.forceActiveFocus()
    // Kept here, so the page needs no reload.
    property var seenNew: ({})
    function newIn(season) {
        const eps = season && season.episodes ? season.episodes : []
        return eps.filter(function(e) { return e.isNew && !seenNew[e.id] }).length
    }
    property int seasonIndex: 0
    readonly property var season: isShow && d.seasons && d.seasons.length > 0 ? d.seasons[Math.min(seasonIndex, d.seasons.length - 1)] : null
    readonly property var episodes: season ? season.episodes : hasVersions ? d.versions : hasParts ? d.parts : []
    readonly property var focusedEpisode: episodeList.activeFocus && episodeList.currentIndex >= 0 ? episodes[episodeList.currentIndex] : null
    readonly property var textEpisode: isShow ? focusedEpisode : null

    function refresh() {
        const first = d.id === undefined
        keepFocusedAction()
        const shown = season ? season.season : undefined
        let now = library.details(type, itemId)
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
        // Autoplay may have moved on. Only shortly after returning.
        else if (hasStrip && returning && onTop && d.playId !== placedPlayId) placeToPlay()
    }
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
    function firstUnwatched(eps) {
        for (let i = 0; i < eps.length; ++i)
            if (!eps[i].watched) return i
        return 0
    }
    function placeInStrip(j) {
        let at = page.isShow ? episodeList.preferredHighlightBegin
                             : episodeList.preferredHighlightEnd - page.stripTileW
        Theme.placeAt(episodeList, j, page.stripTileW, page.episodes.length, at)
    }
    readonly property real stripTileW: Theme.px(240)

    readonly property bool descCut: !textEpisode && overview.truncated
    readonly property int descLines: 5
    Component.onCompleted: { refresh(); enterAnim.start(); library.refreshIfOld(type, itemId) }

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

    // A string notifies only when it changes, so flipping Watched does not rebuild the buttons.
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
    // The key is taken before `d` changes: a new model resets the list.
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
                    // positionViewAtIndex would scroll the gutter away.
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
    property int shimmering: 0
    property real shimmerPhase: 0
    NumberAnimation on shimmerPhase {
        running: page.visible && page.shimmering > 0 && !Theme.reduceMotion
        from: 0.001; to: 1; duration: Theme.dur.pulse; loops: Animation.Infinite
    }

    // The show's, whichever episode has focus: stills are small and may give the episode away.
    ImmersiveBackdrop {
        id: hero
        anchors.fill: parent
        sideShade: false
        card: page.d.id !== undefined ? page.d : null
    }
    Scrim {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Math.round(parent.height * (page.hasStrip ? 0.95 : 0.75))
        from: 0
        to: 1
        end: page.hasStrip ? 0.6 : 0.7
    }

    Row {
        id: info
        anchors { left: parent.left; leftMargin: Theme.gutter; right: parent.right; rightMargin: Theme.gutter
                  bottom: page.hasStrip ? seasonsCol.top : hints.top
                  bottomMargin: page.hasStrip ? Theme.gap(24) : Theme.gap(20) }
        spacing: Theme.space(32)
        opacity: page.infoIn
        transform: Translate { y: Theme.reduceMotion ? 0 : (1 - page.infoIn) * Theme.px(24) }

        PosterCard {
            id: poster
            card: page.d
            showLabel: false
            showCount: false
            showProgress: false
            fadeWhenWatched: false
            // Decoded once at the poster width, or it blinks as the info settles.
            artSourceWidth: ArtKeeper.pageCoverWidth
            loadAsync: false
            showFavorite: false
            visible: !page.isShow && (!page.hasStrip || page.height > Theme.px(700))
            readonly property real fitH: infoCol.height
            artHeight: fitH
            artWidth: Math.round(fitH * 2 / 3)
            anchors.bottom: parent.bottom
        }

        Column {
            id: infoCol
            // Not the cover's own width: that follows the text's wrapping, a loop.
            width: info.width - (poster.visible ? Theme.px(270) + info.spacing : 0)
            spacing: Theme.pad(12)
            anchors.bottom: parent.bottom

            TitleLogo {
                width: parent.width
                title: page.d.title || ""
                logo: page.d.logo || ""
            }
            Label {
                role: "body"
                width: parent.width
                text: page.textEpisode ? Theme.episodeLine(page.textEpisode)
                                          : Theme.metaLine(page.d.subtitle, page.d.rating, page.d.genres)
                textFormat: Text.StyledText
                elide: Text.ElideRight
            }
            Label {
                role: "body"
                width: parent.width
                visible: text !== ""
                text: page.d.credit ? Theme.mute(page.d.creditLabel) + " " + Theme.escapeHtml(page.d.credit) : ""
                textFormat: Text.StyledText
                elide: Text.ElideRight
            }
            FocusScope {
                id: descBox
                width: Math.min(parent.width, Theme.fontBody * 34)
                // The real line pitch: a rounded one ends the box half way through its last line.
                readonly property real lineH: overview.lineCount > 0 ? overview.contentHeight / overview.lineCount
                                                                     : overviewMetrics.lineSpacing * overview.lineHeight
                height: Math.min(overview.height, lineH * page.descLines)
                activeFocusOnTab: false
                onActiveFocusChanged: if (!activeFocus) descFlick.contentY = 0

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
                EdgeMask { id: descEdges; view: descFlick; vertical: true; fade: descBox.lineH }
                TapHandler { enabled: page.descCut; onTapped: descBox.forceActiveFocus() }
                Keys.onUpPressed: descFlick.scrollBy(-1)
                Keys.onDownPressed: { if (!descFlick.scrollBy(1)) actions.forceActiveFocus() }
                Keys.onEscapePressed: actions.forceActiveFocus()
                Keys.onBackPressed: actions.forceActiveFocus()
            }

            Item { width: 1; height: Theme.px(6) }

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
        // The menu can make this file another movie: the page stays with the others.
        const other = d.versions.find(function(v) { return v.id !== card.id })
        if (other) itemId = other.id
        app.versionMenu(card)
    }

    // At once: the library's refresh comes about 0.4 s later.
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

    Column {
        id: seasonsCol
        visible: page.hasStrip
        anchors { left: parent.left; right: parent.right; bottom: hints.top; bottomMargin: Theme.gap(16) }
        spacing: Theme.pad(14)
        opacity: page.listIn
        transform: Translate { y: Theme.reduceMotion ? 0 : (1 - page.listIn) * Theme.px(16) }

        ListView {
            id: seasonTabs
            visible: page.isShow
            x: Theme.gutter
            width: parent.width - Theme.gutter * 2
            height: Theme.tabH
            orientation: ListView.Horizontal
            spacing: Theme.pad(8)
            model: page.d.seasons || []
            currentIndex: page.tabIndex
            keyNavigationEnabled: false
            // A new model scrolls the row back to the first tab.
            onModelChanged: Qt.callLater(function() { seasonTabs.positionViewAtIndex(page.tabIndex, ListView.Contain) })
            delegate: TabPill {
                required property var modelData
                required property int index
                label: (modelData.favorites ? "♥  " : "") + modelData.title + (modelData.watched ? "  ✓" : "")
                count: !modelData.episodes || modelData.episodes.length === 0 ? "" : modelData.episodes.length
                news: page.newIn(modelData)
                sel: index === page.tabIndex
                lit: sel && seasonTabs.activeFocus
                height: seasonTabs.height
                pressedLook: seasonMouse.pressed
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
                    if (page.season.season >= 0)
                        library.setSeasonWatched(page.d.id, page.season.season, !page.season.watched)
                    e.accepted = true
                }
            }
        }

        FocusList {
            id: episodeList
            width: parent.width
            // Faded as one picture: part by part, a watched episode looks no darker than the others.
            layer.enabled: seasonAnim.running
            height: Theme.px(135) + Theme.px(56)
            orientation: ListView.Horizontal
            spacing: Theme.gap(16)
            leftMargin: Theme.gutter
            rightMargin: Theme.gutter
            preferredHighlightBegin: Theme.gutter
            preferredHighlightEnd: width - Theme.gutter - page.stripTileW
            travel: Theme.dur.cursorWide
            model: episodeKeys
            cacheBuffer: Theme.px(1000)
            property int lastIndex: 0
            onCurrentIndexChanged: {
                hero.direction = currentIndex >= lastIndex ? 1 : -1
                lastIndex = currentIndex
            }
            delegate: PosterCard {
                required property int index
                landscape: true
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
                    // So focus comes back to it after playback.
                    onClicked: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); app.playItem(page.episodes[index].id) }
                    onHeld: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); page.tileMenu(page.episodes[index]) }
                }
            }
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
