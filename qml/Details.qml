import QtQuick

// Movie or show page. Shows get season tabs and an episode strip.
FocusScope {
    id: page
    property string type: "movie"
    property int itemId: 0
    property var d: ({})
    readonly property bool isShow: type !== "movie"
    property int seasonIndex: 0
    readonly property var season: isShow && d.seasons && d.seasons.length > 0 ? d.seasons[Math.min(seasonIndex, d.seasons.length - 1)] : null
    readonly property var episodes: season ? season.episodes : []
    readonly property var focusedEpisode: episodeList.activeFocus && episodeList.currentIndex >= 0 ? episodes[episodeList.currentIndex] : null
    // The episode the episode block describes: the focused one, else the one
    // Play starts, so the block never empties and the page never jumps.
    readonly property var nextEpisode: {
        var ss = d.seasons || []
        for (var i = 0; i < ss.length; ++i) {
            if (ss[i].favorites) continue
            for (var j = 0; j < ss[i].episodes.length; ++j)
                if (ss[i].episodes[j].id === d.playId) return ss[i].episodes[j]
        }
        return null
    }
    readonly property var shownEpisode: focusedEpisode || nextEpisode

    function refresh() {
        var first = d.id === undefined
        var actionIndex = actions.currentIndex
        d = library.details(type, itemId)
        // The actions model is rebuilt from `d`; keep the focused button.
        Qt.callLater(function() { actions.currentIndex = Math.max(0, Math.min(actionIndex, actions.count - 1)) })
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

    // A Watched/Favorite press rebuilds the buttons; the new one with this
    // key pulses its icon so the change registers.
    property string pulseKey: ""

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
    Connections {
        target: library
        function onRevisionChanged() { page.refresh() }
    }
    onEpisodesChanged: Theme.syncKeys(episodeKeys, episodes, Theme.cardKey)
    ListModel { id: episodeKeys }

    // --- Backdrop ------------------------------------------------------------
    // The show's (or movie's) backdrop; while moving through episodes, the
    // focused episode's still, cross-faded as on the home screen. Episodes
    // without a still keep the show's backdrop (or its aurora).
    Hero {
        anchors.fill: parent
        card: page.focusedEpisode && page.focusedEpisode.still
              ? { still: page.focusedEpisode.still, title: page.d.title || "" }
              : (page.d.id !== undefined ? page.d : null)
    }
    // A little darker than home: text and buttons sit on top of the art here.
    Rectangle { anchors.fill: parent; color: Theme.bg; opacity: 0.3 }
    // The info sits at the bottom: fade the art to dark there, and a little
    // from the left behind the text.
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.75
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.45; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.75) }
            GradientStop { position: 0.75; color: Theme.bg }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.6) }
            GradientStop { position: 0.6; color: "transparent" }
        }
    }

    // --- Info --------------------------------------------------------------
    Row {
        id: info
        // Bottom of the screen, over the dark fade: above the hints for a
        // movie, above the season tabs and episodes for a show.
        anchors { left: parent.left; leftMargin: Theme.gutter; right: parent.right; rightMargin: Theme.gutter
                  bottom: page.isShow ? seasonsCol.top : hints.top; bottomMargin: page.isShow ? Theme.px(24) : Theme.px(20) }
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
            visible: !page.isShow || page.height > Theme.px(700)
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
            Text {
                width: parent.width
                text: Theme.metaLine(page.d.subtitle, page.d.rating, page.d.genres)
                // Plain text colour; the accent is kept for the rating.
                textFormat: Text.StyledText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                elide: Text.ElideRight
            }
            // The movie's or the series' own description; it doesn't change
            // with the focused episode (that has its own block below).
            Text {
                // A readable measure (about 65 characters per line), not the full width.
                width: Math.min(parent.width, Theme.fontBody * 34)
                text: page.d.overview || (page.d.matched === false ? qsTr("No description. Use Identify to match this title.") : "")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                lineHeight: 1.15
                wrapMode: Text.Wrap
                maximumLineCount: page.isShow ? 2 : 7
                elide: Text.ElideRight
            }

            // Shows: the episode in focus (or the one Play starts): code and
            // title, date and runtime, its own description. Fixed height, so
            // moving between episodes never shifts the page.
            Column {
                id: episodeBlock
                visible: page.isShow && !!page.shownEpisode
                width: Math.min(parent.width, Theme.fontBody * 34)
                spacing: Theme.px(4)
                topPadding: Theme.px(6)
                readonly property var ep: page.shownEpisode
                Text {
                    width: parent.width
                    text: episodeBlock.ep ? episodeBlock.ep.code + "  " + episodeBlock.ep.episodeTitle : ""
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    // Keeps its line when empty, so the block's height holds.
                    width: parent.width
                    text: Theme.episodeFacts(episodeBlock.ep)
                    color: Theme.textFaint
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSmall
                }
                Text {
                    id: episodeOverview
                    width: parent.width
                    // Always three lines tall (empty ones too).
                    height: Math.ceil(overviewMetrics.lineSpacing * lineHeight) * 3
                    verticalAlignment: Text.AlignTop
                    readonly property bool missing: !!episodeBlock.ep && !episodeBlock.ep.episodeOverview
                    text: missing ? qsTr("No description for this episode.") : (episodeBlock.ep ? episodeBlock.ep.episodeOverview : "")
                    color: missing ? Theme.textFaint : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    lineHeight: 1.15
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    FontMetrics { id: overviewMetrics; font: episodeOverview.font }
                }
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
                model: {
                    var a = []
                    var playText = page.isShow && page.d.playLabel ? qsTr("Play %1").arg(page.d.playLabel) : qsTr("Play")
                    if (page.d.resume)
                        a.push({ key: "resume", text: qsTr("Resume %1").arg(page.isShow ? page.d.playLabel : Theme.formatTime(page.d.position)), icon: "play", primary: true })
                    else
                        a.push({ key: "play", text: playText, icon: "play", primary: true })
                    if (page.d.resume)
                        a.push({ key: "restart", text: qsTr("Start over"), icon: "restart" })
                    if (page.d.trailer)
                        a.push({ key: "trailer", text: qsTr("Trailer"), icon: "film" })
                    a.push({ key: "watched", text: page.d.watched ? qsTr("Watched") : qsTr("Mark watched"), icon: "check", checked: page.d.watched })
                    a.push({ key: "favorite", text: page.d.favorite ? qsTr("Favorite") : qsTr("Add to favorites"), icon: "heart", checked: page.d.favorite })
                    // Change artwork lives in the ⋯ menu.
                    if (!page.d.matched)
                        a.push({ key: "identify", text: qsTr("Identify…"), icon: "edit" })
                    a.push({ key: "more", text: "", icon: "more" })
                    return a
                }
                delegate: Button {
                    text: modelData.text
                    icon: modelData.icon
                    primary: modelData.primary === true
                    checked: modelData.checked === true
                    focus: ListView.isCurrentItem
                    onActivated: page.action(modelData.key)
                    Component.onCompleted: if (modelData.key === page.pulseKey) { page.pulseKey = ""; pulse() }
                }
                Keys.onDownPressed: if (page.isShow) seasonTabs.forceActiveFocus()
            }
        }
    }

    function action(key) {
        switch (key) {
        case "play": app.startPlayer(d.playId, 0); break
        case "resume": app.startPlayer(d.playId, d.position || library.playInfo(d.playId).position); break
        case "restart": app.startPlayer(d.playId, 0); break
        case "trailer": app.openTrailer(d.trailer, d.title, d.logo); break
        case "watched":
            pulseKey = key
            library.setWatched(type === "movie" ? "movie" : "show", d.id, !d.watched)
            break
        case "favorite": pulseKey = key; library.toggleFavorite(type === "movie" ? "movie" : "show", d.id); break
        case "more": app.titleMenu({ type: type === "movie" ? "movie" : "show", id: d.id }, true); break
        case "identify": app.openIdentify(type === "movie" ? "movie" : "show", d.id, d.title, d.year); break
        }
    }

    // --- Seasons & episodes -------------------------------------------------
    Column {
        id: seasonsCol
        visible: page.isShow
        anchors { left: parent.left; right: parent.right; bottom: hints.top; bottomMargin: Theme.px(16) }
        spacing: Theme.px(14)
        opacity: page.listIn
        transform: Translate { y: Theme.reduceMotion ? 0 : (1 - page.listIn) * Theme.px(16) }

        ListView {
            id: seasonTabs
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
                // Name, then the number of episodes: same size, dimmer (as
                // the categories on Home).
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
                    Text {
                        anchors.baseline: tabText.baseline
                        text: modelData.episodes ? modelData.episodes.length : ""
                        visible: text !== "" && text !== "0"
                        color: seasonTab.lit ? Qt.rgba(0, 0, 0, 0.6) : Theme.textFaint
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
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
            Keys.onUpPressed: seasonTabs.forceActiveFocus()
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
               ? [{ btn: "A", text: qsTr("Play") }, { btn: "☰", text: qsTr("Options") }, { btn: "X", text: qsTr("Toggle watched") }, { btn: "LB/RB", text: qsTr("Season") }, { btn: "B", text: qsTr("Back") }]
               : seasonTabs.activeFocus
               ? [{ btn: "◀▶", text: qsTr("Season") }, { btn: "X", text: qsTr("Season watched") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: app.back()
    Keys.onBackPressed: app.back()
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { app.back(); e.accepted = true } }
}
