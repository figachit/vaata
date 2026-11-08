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
        if (first && hasParts)
            Qt.callLater(function() {
                for (var k = 0; k < page.episodes.length; ++k)
                    if (page.episodes[k].id === d.playId) episodeList.currentIndex = k
            })
        if (first && isShow && d.seasons) {
            // Open on the season of the episode we'd play next.
            for (var i = 0; i < d.seasons.length; ++i)
                if (d.seasons[i].season === d.playSeason) seasonIndex = i
            Qt.callLater(function() {
                for (var j = 0; j < page.episodes.length; ++j)
                    if (page.episodes[j].id === d.playId) { episodeList.currentIndex = j; episodeList.positionViewAtIndex(j, ListView.Center) }
            })
        }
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
                  bottom: page.hasStrip ? seasonsCol.top : hints.top; bottomMargin: page.hasStrip ? Theme.px(24) : Theme.px(20) }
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
            showFavorite: false      // so does the Favorite button's red heart
            visible: !page.hasStrip || page.height > Theme.px(700)
            artHeight: infoCol.height
            artWidth: Math.round(infoCol.height * 2 / 3)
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
            Text {
                id: overview
                // A readable measure (about 65 characters per line), not the full width.
                width: Math.min(parent.width, Theme.fontBody * 34)
                // Shows: always three lines tall, so moving between the series
                // and its episodes never shifts the page.
                height: page.isShow ? Math.ceil(overviewMetrics.lineSpacing * lineHeight) * 3 : implicitHeight
                verticalAlignment: Text.AlignTop
                readonly property var ep: page.textEpisode
                readonly property bool missing: !!ep && !ep.episodeOverview
                text: ep ? (missing ? qsTr("No description for this episode.") : ep.episodeOverview)
                         : (page.d.overview || (page.d.matched === false ? qsTr("No description. Use Identify to match this title.") : ""))
                color: missing ? Theme.textFaint : Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                lineHeight: 1.15
                wrapMode: Text.Wrap
                maximumLineCount: page.isShow ? 3 : 7
                elide: Text.ElideRight
                FontMetrics { id: overviewMetrics; font: overview.font }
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
                        // A shade of what's under it: darker on the lit tab, lighter elsewhere.
                        color: seasonTab.lit ? Qt.rgba(0, 0, 0, 0.12) : Theme.fillSelected
                        Text {
                            id: countText
                            anchors.centerIn: parent
                            text: parent.count
                            color: seasonTab.lit ? Qt.rgba(0, 0, 0, 0.7) : Theme.textDim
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
            Keys.onReturnPressed: episodeList.forceActiveFocus()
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
            preferredHighlightEnd: width - Theme.gutter - Theme.px(240)
            highlightRangeMode: ListView.ApplyRange
            highlightMoveDuration: 200
            model: episodeKeys
            cacheBuffer: Theme.px(1000)
            delegate: PosterCard {
                required property int index
                landscape: true
                card: page.episodes[index] || ({})
                focused: ListView.isCurrentItem && episodeList.activeFocus
                holding: focused && episodeHold.down
                pressed: epMouse.pressed && !epMouse.menuOpened
                hovered: epMouse.containsMouse
                MouseArea {
                    id: epMouse
                    pressAndHoldInterval: 550   // as holding A
                    property bool menuOpened: false   // the hold opened the menu: the card stops looking pressed
                    onPressed: menuOpened = false
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: app.playItem(page.episodes[index].id)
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
            Keys.onReleased: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) episodeHold.released(e) }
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
        hints: episodeList.activeFocus
               ? [{ btn: "A", text: qsTr("Play") }, { btn: "☰", text: qsTr("Options") }, { btn: "X", text: page.focusedEpisode && page.focusedEpisode.watched ? qsTr("Mark unwatched") : qsTr("Mark watched") }, { btn: "LB/RB", text: qsTr("Season") }, { btn: "B", text: qsTr("Back") }]
               : seasonTabs.activeFocus
               ? [{ btn: "◀▶", text: qsTr("Season") }, { btn: "X", text: page.season && page.season.watched ? qsTr("Mark season unwatched") : qsTr("Mark season watched") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: app.back()
    Keys.onBackPressed: app.back()
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { app.back(); e.accepted = true } }
}
