import QtQuick
import QtQuick.Controls as QQC

// Movie or show page. Shows get season tabs and an episode strip.
FocusScope {
    id: page
    property string type: "movie"
    property int itemId: 0
    property var d: ({})
    readonly property bool isShow: type !== "movie"
    // A film split over files: its parts in the strip (no season tabs).
    readonly property bool hasParts: !isShow && !!d.parts && d.parts.length > 1
    readonly property bool hasStrip: isShow || hasParts
    property int seasonIndex: 0
    readonly property var season: isShow && d.seasons && d.seasons.length > 0 ? d.seasons[Math.min(seasonIndex, d.seasons.length - 1)] : null
    readonly property var episodes: season ? season.episodes : hasParts ? d.parts : []
    readonly property var focusedEpisode: episodeList.activeFocus && episodeList.currentIndex >= 0 ? episodes[episodeList.currentIndex] : null
    // The info line and description follow the focused episode; a film's
    // parts have none of their own, so it keeps the film's.
    readonly property var textEpisode: isShow ? focusedEpisode : null

    function refresh() {
        stale = false
        var first = d.id === undefined
        keepFocusedAction()
        d = library.details(type, itemId)
        if (first && hasStrip) {
            // Open on the season of the episode we'd play next (a film's
            // parts have none), on that episode or part.
            if (isShow && d.seasons)
                for (var i = 0; i < d.seasons.length; ++i)
                    if (d.seasons[i].season === d.playSeason) seasonIndex = i
            Qt.callLater(function() {
                for (var j = 0; j < page.episodes.length; ++j)
                    if (page.episodes[j].id === d.playId) page.placeInStrip(j)
            })
        }
    }
    // Selects a tile in the strip and scrolls it into place before the page
    // shows (nothing slides in). A series opens on the episode to watch next
    // as the first tile: what's already watched is behind it, a ◀ away. A
    // film's parts open where moving along the strip would leave the part:
    // in place while it fits, else at the strip's resting spot. Either way
    // the strip can't scroll past its last episode.
    function placeInStrip(j) {
        var list = episodeList
        var duration = list.highlightMoveDuration
        list.highlightMoveDuration = 0
        list.currentIndex = j
        var step = page.stripTileW + list.spacing
        var span = page.episodes.length * step - list.spacing
        var at = page.isShow ? list.preferredHighlightBegin                   // first, at the left margin
                             : list.preferredHighlightEnd - page.stripTileW // furthest a tile's start may sit
        list.contentX = Math.max(-list.leftMargin, Math.min(j * step - at, span + list.rightMargin - list.width))
        list.highlightMoveDuration = duration
    }
    readonly property real stripTileW: Theme.px(240)

    // --- Reading a long description -----------------------------------------
    // A cut description can be focused (▲ from the buttons) and expanded in
    // place: only the text grows, downwards. The cover keeps its size and the
    // logo, meta line and cover keep their place; the buttons and the episode
    // strip below are pushed down.
    readonly property bool descCut: !textEpisode && overview.truncated
    property bool descExpanded: false
    // The layout stays frozen (cover size, info block's place) from expanding
    // until the collapse has finished animating: handing back to the live
    // layout mid-animation rescaled the cover and jumped the block.
    property bool descHeld: false
    property real frozenInfoH: 0
    property real frozenDescH: 0   // the text's collapsed height
    property real descRoom: 0      // the expanded text's most height (measured when it expands)
    readonly property real descGrow: descHeld ? Math.max(0, infoCol.height - frozenInfoH) : 0
    function expandDesc() {
        if (descExpanded) return
        frozenInfoH = infoCol.height
        frozenDescH = descBox.height
        // From the text's top to just above the hint bar; the buttons are
        // pushed down below it.
        // Whole lines only, so the last one isn't cut in half (more scrolls).
        descRoom = Math.floor((hints.y - Theme.px(12) - descBox.mapToItem(page, 0, 0).y) / descBox.lineH) * descBox.lineH
        descHeld = true
        descExpanded = true   // releases the info row's bottom anchor: it keeps its y and grows down
        sounds.play("menu-open")
    }
    function collapseDesc() {
        if (!descExpanded) return
        descFlick.contentY = 0
        descExpanded = false
        sounds.play("menu-close")
        // No animation to wait for (Reduce motion, or no change in height).
        Qt.callLater(function() { if (!page.descExpanded && Math.abs(descBox.height - page.frozenDescH) < 0.5) page.descHeld = false })
    }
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
        case "favorite": return d.favorite ? qsTr("Favorite") : qsTr("Add to favorites")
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
                episodeList.currentIndex = 0
                // Start of the list with its gutter showing (positionViewAt-
                // Beginning would scroll the gutter away).
                episodeList.contentX = episodeList.originX - episodeList.leftMargin
                episodeList.x = Theme.reduceMotion ? 0 : page.slideDir * page.width * 0.08
            }
        }
        ParallelAnimation {
            NumberAnimation { target: episodeList; property: "x"; to: 0; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: episodeList; property: "opacity"; to: 1; duration: 220 }
        }
    }
    // Library changes while another page is on top (the player saves its
    // progress every few seconds) are caught up on when this page is back.
    readonly property bool onTop: QQC.StackView.status === QQC.StackView.Active
    property bool stale: false
    onOnTopChanged: if (onTop && stale) refresh()
    Connections {
        target: library
        function onRevisionChanged() { if (page.onTop) page.refresh(); else page.stale = true }
    }
    onEpisodesChanged: Theme.syncKeys(episodeKeys, episodes, Theme.cardKey)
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
                  bottom: page.descHeld ? undefined : page.hasStrip ? seasonsCol.top : hints.top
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
            // While a description is expanded the cover keeps its size and
            // place (its top stays where it was; the info grows below).
            readonly property real fitH: page.descHeld ? page.frozenInfoH : infoCol.height
            artHeight: fitH
            artWidth: Math.round(fitH * 2 / 3)
            anchors.bottom: page.descHeld ? undefined : parent.bottom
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
                readonly property real lineH: Math.ceil(overviewMetrics.lineSpacing * overview.lineHeight)
                // Shows: always three lines tall, so moving between the series
                // and its episodes never shifts the page. Films: up to four.
                readonly property real collapsedH: page.descHeld ? page.frozenDescH : page.isShow ? lineH * 3 : overview.height
                // Expanded: the whole text, as far as the screen allows with the
                // buttons still showing below it; longer still scrolls (▲▼).
                height: page.descExpanded ? Math.max(collapsedH, Math.min(overview.height, page.descRoom)) : collapsedH
                // Only expanding and collapsing animate: text arriving or
                // changing (the page opening, details downloading) sizes at
                // once, so the cover beside it never grows on screen.
                Behavior on height { enabled: page.descHeld && !Theme.reduceMotion; NumberAnimation { duration: Theme.move(200); easing.type: Easing.OutCubic } }
                // Collapsed all the way back: the live layout takes over again.
                onHeightChanged: if (!page.descExpanded && page.descHeld && Math.abs(height - page.frozenDescH) < 0.5) page.descHeld = false
                activeFocusOnTab: false
                onActiveFocusChanged: if (!activeFocus) page.collapseDesc()

                // Focus: a soft backdrop around the text (no layout change).
                Rectangle {
                    anchors { fill: parent; margins: -Theme.px(10) }
                    radius: Theme.radius
                    color: Theme.fillSelected
                    opacity: descBox.activeFocus ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.anim } }
                }
                Flickable {
                    id: descFlick
                    anchors.fill: parent
                    clip: page.descExpanded
                    interactive: page.descExpanded && contentHeight > height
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
                        color: missing ? Theme.textFaint : descBox.activeFocus ? Theme.text : Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
                        lineHeight: 1.15
                        wrapMode: Text.Wrap
                        maximumLineCount: page.descExpanded ? 1000 : page.isShow ? 3 : 4
                        elide: Text.ElideRight
                    }
                }
                FontMetrics { id: overviewMetrics; font: overview.font }
                MouseArea {
                    anchors.fill: parent
                    enabled: page.descCut || page.descExpanded
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { descBox.forceActiveFocus(); page.descExpanded ? page.collapseDesc() : page.expandDesc() }
                }
                function scroll(dir) {
                    var max = Math.max(0, descFlick.contentHeight - descFlick.height)
                    var to = Math.max(0, Math.min(max, descFlick.contentY + dir * lineH * 2))
                    if (to === descFlick.contentY) return false
                    descFlick.contentY = to
                    return true
                }
                Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) (page.descExpanded ? page.collapseDesc() : page.expandDesc()) }
                Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) (page.descExpanded ? page.collapseDesc() : page.expandDesc()) }
                Keys.onUpPressed: { if (page.descExpanded) scroll(-1) }
                Keys.onDownPressed: { if (!(page.descExpanded && scroll(1))) actions.forceActiveFocus() }
                Keys.onEscapePressed: actions.forceActiveFocus()   // collapses on the way (focus leaves)
                Keys.onBackPressed: actions.forceActiveFocus()
            }

            Item { width: 1; height: Theme.px(6) }

            // Actions
            ListView {
                id: actions
                width: parent.width
                height: Theme.px(44)   // exactly the buttons' height (see the cover alignment)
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
        transform: [Translate { y: Theme.reduceMotion ? 0 : (1 - page.listIn) * Theme.px(16) },
                    Translate { y: page.descGrow }]   // pushed down by an expanded description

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
            delegate: Rectangle {
                readonly property bool sel: index === page.tabIndex
                height: seasonTabs.height
                id: seasonTab
                readonly property bool lit: sel && seasonTabs.activeFocus
                width: tabRow.implicitWidth + Theme.px(28)
                radius: height / 2
                color: lit ? Theme.text : sel ? Theme.fillSelected : "transparent"
                // Name, then the number of episodes in a small chip of its
                // own, so "Season 1" and "22" don't read as one name.
                Row {
                    id: tabRow
                    anchors.centerIn: parent
                    spacing: Theme.px(8)
                    Text {
                        id: tabText
                        text: (modelData.favorites ? "♥  " : "") + modelData.title + (modelData.watched ? "  ✓" : "")
                        color: seasonTab.lit ? Theme.bg : seasonTab.sel ? Theme.text : Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }
                    Rectangle {
                        readonly property int count: modelData.episodes ? modelData.episodes.length : 0
                        visible: count > 0
                        anchors.verticalCenter: tabText.verticalCenter
                        height: Theme.px(22)
                        width: Math.max(height, countText.implicitWidth + Theme.px(14))
                        radius: height / 2
                        // Solid, so the number reads over any backdrop (a
                        // translucent chip on a translucent tab vanished on
                        // light ones); on the lit (white) tab, a shade of it.
                        color: seasonTab.lit ? Qt.rgba(0, 0, 0, 0.12) : Theme.surfaceHi
                        Text {
                            id: countText
                            anchors.centerIn: parent
                            text: parent.count
                            color: seasonTab.lit ? Qt.rgba(0, 0, 0, 0.7) : seasonTab.sel ? Theme.text : Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontCaption
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                }
                scale: seasonMouse.pressed ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: Theme.move(100); easing.type: Easing.OutCubic } }
                MouseArea { id: seasonMouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.goSeason(index) }
            }
            Keys.onLeftPressed: page.goSeason(page.tabIndex - 1)
            Keys.onRightPressed: page.goSeason(page.tabIndex + 1)
            Keys.onUpPressed: actions.forceActiveFocus()
            Keys.onDownPressed: episodeList.forceActiveFocus()
            Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; episodeList.forceActiveFocus() }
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
                focused: ListView.isCurrentItem && episodeList.activeFocus
                holding: focused && episodeHold.down
                pressed: epMouse.pressed && !epMouse.menuOpened
                hovered: epMouse.containsMouse
                MouseArea {
                    id: epMouse
                    pressAndHoldInterval: Theme.holdTime
                    property bool menuOpened: false   // the hold opened the menu: the card stops looking pressed
                    onPressed: menuOpened = false
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // Selects it too, so focus comes back to it after playback.
                    onClicked: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); app.playItem(page.episodes[index].id) }
                    onPressAndHold: { epMouse.menuOpened = true;  episodeList.currentIndex = index; episodeList.forceActiveFocus(); app.episodeMenu(page.episodes[index]) }
                }
            }
            // Tap A plays, hold A (or ☰) opens the episode menu.
            HoldAction {
                id: episodeHold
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
               ? [{ btn: "A", text: page.descExpanded ? qsTr("Show less") : qsTr("Read more") }, { btn: "B", text: qsTr("Back") }]
               : episodeList.activeFocus
               ? [{ btn: "A", text: qsTr("Play") }, { btn: "☰", text: qsTr("Options") }, { btn: "X", text: page.focusedEpisode && page.focusedEpisode.watched ? qsTr("Mark unwatched") : qsTr("Mark watched") }]
                 .concat(page.isShow ? [{ btn: "LB/RB", text: qsTr("Season") }] : [])   // a film's parts have no seasons
                 .concat([{ btn: "B", text: qsTr("Back") }])
               : seasonTabs.activeFocus
               ? [{ btn: "◀▶", text: qsTr("Season") }, { btn: "X", text: page.season && page.season.watched ? qsTr("Mark season unwatched") : qsTr("Mark season watched") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: app.back()
    Keys.onBackPressed: app.back()
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { app.back(); e.accepted = true } }
}
