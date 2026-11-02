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
    Component.onCompleted: refresh()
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

        PosterCard {
            id: poster
            card: page.d
            showLabel: false
            visible: !page.isShow || page.height > Theme.px(700)
            anchors.bottom: parent.bottom
        }

        Column {
            width: info.width - (poster.visible ? poster.width + info.spacing : 0)
            spacing: Theme.px(12)
            // Buttons line up with the cover's bottom edge.
            anchors.bottom: parent.bottom

            TitleLogo {
                width: parent.width
                title: page.d.title || ""
                logo: page.d.logo || ""
                useLogo: settings.titleLogos === "both" || settings.titleLogos === "details"
            }
            Text {
                width: parent.width
                text: {
                    var p = []
                    if (page.d.subtitle) p.push(page.d.subtitle)
                    if (page.d.rating > 0) p.push("★ " + page.d.rating.toFixed(1))
                    if (page.d.genres) p.push(page.d.genres)
                    return p.join("   ·   ")
                }
                color: Theme.accent
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                elide: Text.ElideRight
            }
            Text {
                // A readable measure (about 65 characters per line), not the full width.
                width: Math.min(parent.width, Theme.fontBody * 34)
                text: page.focusedEpisode
                      ? page.focusedEpisode.code + " · " + page.focusedEpisode.episodeTitle + "\n" + (page.focusedEpisode.overview || "")
                      : (page.d.overview || (page.d.matched === false ? qsTr("No description. Use Identify to match this title.") : ""))
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                lineHeight: 1.15
                wrapMode: Text.Wrap
                maximumLineCount: page.isShow ? 4 : 7
                elide: Text.ElideRight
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
            library.setWatched(type === "movie" ? "movie" : "show", d.id, !d.watched)
            break
        case "favorite": library.toggleFavorite(type === "movie" ? "movie" : "show", d.id); break
        case "more": app.titleMenu({ type: type === "movie" ? "movie" : "show", id: d.id }, true); break
        case "artwork": app.openArtwork(type === "movie" ? "movie" : "show", d.id, d.title); break
        case "identify": app.openIdentify(type === "movie" ? "movie" : "show", d.id, d.title, d.year); break
        }
    }

    // --- Seasons & episodes -------------------------------------------------
    Column {
        id: seasonsCol
        visible: page.isShow
        anchors { left: parent.left; right: parent.right; bottom: hints.top; bottomMargin: Theme.px(16) }
        spacing: Theme.px(14)

        ListView {
            id: seasonTabs
            x: Theme.gutter
            width: parent.width - Theme.gutter * 2
            height: Theme.px(40)
            orientation: ListView.Horizontal
            spacing: Theme.px(8)
            model: page.d.seasons || []
            currentIndex: page.seasonIndex
            keyNavigationEnabled: false
            delegate: Rectangle {
                readonly property bool sel: index === page.seasonIndex
                height: seasonTabs.height
                width: tabText.implicitWidth + Theme.px(28)
                radius: height / 2
                color: sel && seasonTabs.activeFocus ? Theme.text : sel ? Qt.rgba(1, 1, 1, 0.18) : "transparent"
                Text {
                    id: tabText
                    anchors.centerIn: parent
                    text: (modelData.favorites ? "♥  " : "") + modelData.title + (modelData.watched ? "  ✓" : "")
                    color: parent.sel && seasonTabs.activeFocus ? Theme.bg : parent.sel ? Theme.text : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.seasonIndex = index }
            }
            Keys.onLeftPressed: if (page.seasonIndex > 0) { page.seasonIndex--; episodeList.currentIndex = 0 }
            Keys.onRightPressed: if (page.seasonIndex < count - 1) { page.seasonIndex++; episodeList.currentIndex = 0 }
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
                hovered: epMouse.containsMouse
                MouseArea {
                    id: epMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: app.playItem(page.episodes[index].id)
                    onPressAndHold: { episodeList.currentIndex = index; episodeList.forceActiveFocus(); app.episodeMenu(page.episodes[index]) }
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
                } else if (e.key === Qt.Key_PageDown && page.seasonIndex < seasonTabs.count - 1) {
                    page.seasonIndex++; currentIndex = 0; e.accepted = true
                } else if (e.key === Qt.Key_PageUp && page.seasonIndex > 0) {
                    page.seasonIndex--; currentIndex = 0; e.accepted = true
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
