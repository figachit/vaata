import QtQuick

// Fix a wrong or missing match: type a title (optionally ending in a year),
// search TMDB and pick a result, or just save the typed title. Two panels: the input on the left, the results on the right.
LibraryPage {
    id: page
    property string type: "movie"
    property int itemId: 0
    property string initialQuery: ""
    property var results: []
    property bool searching: false
    property bool searchFailed: false   // the last search got no answer from TMDB
    property bool searched: false        // a search has answered (for "no matches")
    property string searchedFor: ""
    // Covers still arriving: while there are any, one clock drives every cover's shimmer (see Shimmer), so they sweep together. Flat with Reduce motion.
    property int loadingCovers: 0
    property real shimmerPhase: 0
    NumberAnimation on shimmerPhase {
        running: page.visible && page.loadingCovers > 0 && !Theme.reduceMotion
        from: 0.001; to: 1; duration: Theme.dur.pulse; loops: Animation.Infinite
    }
    // The rows. A ListModel, so a director that arrives later changes its row without resetting the list.
    ListModel { id: resultModel }
    function setResults(list) {
        results = list
        resultModel.clear()
        for (let i = 0; i < list.length; ++i)
            resultModel.append({ tmdbId: list[i].tmdbId, title: list[i].title, year: list[i].year, overview: list[i].overview,
                                 poster: list[i].poster, rating: list[i].rating || 0, genres: list[i].genres || "", director: "" })
    }
    // What to look for. A show can be searched as a movie: picking a result
    // then makes its files movies (a film in parts, say).
    property string searchAs: type === "movie" ? "movie" : "show"
    onSearchAsChanged: { setResults([]); searched = false; if (kb.text.trim() !== "") search() }
    // Original file / folder names, in case the cleaned-up title lost something.
    readonly property list<string> origins: library.sourceNames(type, itemId)
    // Puts one of the names in the field; searching is the Search button's.
    function useOrigin(name) {
        kb.text = name
        kb.typing = true
        kb.forceActiveFocus()
    }

    readonly property var parsed: {
        const m = kb.text.trim().match(/^(.*?)[\s(]*((?:19|20)\d{2})\)?$/)
        return m && m[1].length > 0 ? { title: m[1].trim(), year: parseInt(m[2]) } : { title: kb.text.trim(), year: 0 }
    }

    // Uses the typed text as the title (no TMDB match).
    function saveTitle() {
        if ((page.parsed.title || "").trim() === "") {
            app.toast(qsTr("Type a title first"))
            return
        }
        library.setManualTitle(page.type, page.itemId, page.parsed.title, page.parsed.year)
        app.toast(qsTr("Title saved"))
        app.back()
    }
    // A film only: it goes back to a plain video named after its file, in Other.
    function keepPlain() {
        library.unmatchMovie(page.itemId)
        app.toast(qsTr("Kept as a plain video"))
        app.back()
    }
    function search() {
        if (!library.metadataOnline || parsed.title === "") return
        searching = true
        setResults([])
        searchedFor = parsed.title
        library.identifySearch(searchAs, parsed.title, parsed.year)
    }
    Connections {
        target: library
        function onIdentifyDirector(tmdbId, director) {
            for (let i = 0; i < resultModel.count; ++i)
                if (resultModel.get(i).tmdbId === tmdbId) { resultModel.setProperty(i, "director", director); break }
        }
        function onIdentifyGenres(genres) {
            for (let i = 0; i < resultModel.count; ++i) {
                const g = genres[String(resultModel.get(i).tmdbId)]
                if (g !== undefined) resultModel.setProperty(i, "genres", g)
            }
        }
        function onIdentifyResults(list, failed) {
            page.searching = false
            page.searched = true
            page.searchFailed = failed
            page.setResults(list)
            if (list.length > 0) resultList.forceActiveFocus()
        }
    }
    Component.onCompleted: { kb.text = initialQuery; kb.forceActiveFocus() }
    // An answer that comes after the page is gone is for nobody (or for the next Identify page).
    Component.onDestruction: library.cancelIdentifySearch()

    // What ☰ (and Enter after typing) does: look the title up online, or, with no TMDB key, just keep the typed title.
    function submit() { library.metadataOnline ? search() : saveTitle() }
    function focusType() { (page.searchAs === "movie" ? asMovie : asShow).forceActiveFocus() }
    function focusAboveField() {
        if (nameList.count > 0) { nameList.currentIndex = nameList.count - 1; nameList.forceActiveFocus() }
        else focusType()
    }
    function focusButtons() { (searchBtn.visible ? searchBtn : typedBtn).forceActiveFocus() }

    // Two panels: what you type on the left, what TMDB found on the right.
    Column {
        id: left
        x: Theme.gutter
        y: Theme.edgeTop   // below a TV's cropped edge
        width: kb.width
        spacing: Theme.gap(14)

        // The title, and what to search as right beside it. A show can be searched as a movie (it may be one film in parts), and a movie as a series (episodes taken for films).
        Row {
            spacing: Theme.gap(18)
            Label {
                id: pageTitle
                role: "page"
                text: qsTr("Identify")
            }
            Row {
                anchors.verticalCenter: pageTitle.verticalCenter
                spacing: Theme.pad(8)
                Button {
                    id: asMovie
                    text: qsTr("Movie")
                    checked: page.searchAs === "movie"
                    onActivated: page.searchAs = "movie"
                    KeyNavigation.right: asShow
                    Keys.onDownPressed: if (nameList.count > 0) nameList.forceActiveFocus(); else kb.forceActiveFocus()
                }
                Button {
                    id: asShow
                    text: qsTr("Series")
                    checked: page.searchAs === "show"
                    onActivated: page.searchAs = "show"
                    KeyNavigation.left: asMovie
                    Keys.onDownPressed: if (nameList.count > 0) nameList.forceActiveFocus(); else kb.forceActiveFocus()
                    Keys.onRightPressed: if (resultList.count > 0) resultList.forceActiveFocus()
                }
            }
        }
        // The file's and its folder's own names, as plain text: A puts one in the field, in case the cleaned-up title lost something.
        ListView {
            id: nameList
            // Wider than the panel by the highlight's padding on each side, so the text lines up with the title.
            x: -Theme.pad(10)
            width: left.width + 2 * Theme.pad(10)
            height: contentHeight
            interactive: false
            keyNavigationEnabled: true
            spacing: Theme.pad(2)
            model: page.origins
            delegate: Rectangle {
                readonly property bool cur: ListView.isCurrentItem && nameList.activeFocus
                width: nameList.width
                height: Theme.even(Theme.fs(14) * 1.9)
                radius: Theme.radius
                border.width: cur ? Theme.ringRowWidth : 0
                border.color: Theme.ringRow
                color: cur ? Theme.fillRow : (nameMouse.hovering) ? Theme.fillRowHover : "transparent"
                Text {
                    anchors { fill: parent; leftMargin: Theme.pad(10); rightMargin: Theme.pad(10) }
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    textFormat: Text.PlainText   // names and text from outside, shown as they are
                    color: parent.cur ? Theme.text : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fs(14)
                    elide: Text.ElideMiddle
                }
                TapArea { id: nameMouse; anchors.fill: parent
                            onClicked: page.useOrigin(modelData) }
            }
            Keys.onUpPressed: { if (currentIndex > 0) decrementCurrentIndex(); else page.focusType() }
            Keys.onDownPressed: { if (currentIndex < count - 1) incrementCurrentIndex(); else kb.forceActiveFocus() }
            Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; page.useOrigin(page.origins[currentIndex]) }
            Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; page.useOrigin(page.origins[currentIndex]) }
            Keys.onRightPressed: if (resultList.count > 0) resultList.forceActiveFocus()
        }
        EntryField {
            id: field
            width: kb.width
            board: kb
            placeholder: qsTr("Title")
            onButtonUp: page.focusAboveField()
            onButtonDown: if (kb.shown) kb.forceActiveFocus(); else page.focusButtons()
            onButtonRight: if (resultList.count > 0) resultList.forceActiveFocus()
        }
        OnScreenKeyboard {
            id: kb
            focus: true
            wrapRight: false   // ▶ from the last key goes to the results
            onDone: page.submit()
            onExitUp: if (shown) field.button.forceActiveFocus(); else page.focusAboveField()
            onExitDown: page.focusButtons()
            // Hidden keys: EntryField moves ▶ on through its buttons, and from the last one to the results. Shown: the keyboard button is above the keys, the buttons below them.
            onExitRight: if (shown && resultList.count > 0) resultList.forceActiveFocus()
        }
        // Search, and the quieter way out: keep the typed title as it is. The buttons are as wide as the field.
        Button {
            id: searchBtn
            visible: library.metadataOnline
            width: left.width
            tone: "accent"
            text: qsTr("Search")
            icon.name: "search"
            busy: page.searching
            onActivated: if (!page.searching) page.search()
            Keys.onUpPressed: kb.forceActiveFocus()
            Keys.onDownPressed: typedBtn.forceActiveFocus()
            Keys.onRightPressed: if (resultList.count > 0) resultList.forceActiveFocus()
        }
        Button {
            id: typedBtn
            width: left.width
            // With no TMDB key this is the only action: lit like the main one.
            tone: library.metadataOnline ? "neutral" : "accent"
            text: qsTr("Use “%1” as title").arg(page.parsed.title)
            onActivated: page.saveTitle()
            Keys.onUpPressed: (searchBtn.visible ? searchBtn : kb).forceActiveFocus()
            Keys.onDownPressed: if (plainBtn.visible) plainBtn.forceActiveFocus()
            Keys.onRightPressed: if (resultList.count > 0) resultList.forceActiveFocus()
        }
        // The way back for a wrong match: not a film at all (a home video).
        Button {
            id: plainBtn
            visible: page.type === "movie"
            width: left.width
            quiet: true
            text: qsTr("Keep as a plain video")
            onActivated: page.keepPlain()
            Keys.onUpPressed: typedBtn.forceActiveFocus()
            Keys.onRightPressed: if (resultList.count > 0) resultList.forceActiveFocus()
        }
        Label {
            role: "caption"
            width: kb.width
            visible: !library.metadataOnline
            wrapMode: Text.Wrap
            text: qsTr("Online search is off. Add a TMDB API key in Settings to find covers and descriptions.")
            color: Theme.textFaint
        }
    }

    Label {
        id: countText
        role: "body"
        anchors { left: left.right; leftMargin: Theme.space(32) + Theme.px(10); top: parent.top; topMargin: Theme.edgeTop }  // the covers' left edge
        visible: resultList.count > 0
        text: resultList.count === 1 ? qsTr("1 result for “%1”").arg(page.searchedFor) : qsTr("%1 results for “%2”").arg(resultList.count).arg(page.searchedFor)
        color: Theme.textDim
    }
    EdgeMask { id: resultEdges; view: resultList; vertical: true; fade: Theme.px(40) }
    FocusList {
        id: resultList
        // Rows fade out at the edge where more is hidden, as in the panels (nothing where all fits); the current row stays clear of the fade.
        layer.enabled: resultEdges.active
        layer.effect: resultEdges.effect
        preferredHighlightBegin: resultEdges.fade
        preferredHighlightEnd: height - resultEdges.fade
        anchors { left: left.right; leftMargin: Theme.space(32); right: parent.right; rightMargin: Theme.gutter; top: countText.bottom; topMargin: Theme.pad(10); bottom: parent.bottom; bottomMargin: Theme.space(56) }
        clip: true
        spacing: Theme.pad(6)
        model: resultModel
        // The first rows asked for their director with the search; the others do when the focus reaches them.
        onCurrentIndexChanged: if (currentIndex >= 0 && currentIndex < count) library.loadIdentifyDirector(resultModel.get(currentIndex).tmdbId)
        delegate: Rectangle {
            id: row
            required property int index
            required property string title
            required property int year
            required property string overview
            required property string poster
            required property real rating
            required property string genres
            required property string director
            readonly property bool cur: ListView.isCurrentItem && resultList.activeFocus
            readonly property string who: director ? (page.searchAs === "show" ? qsTr("Created by %1") : qsTr("Directed by %1")).arg(director) : ""
            width: resultList.width
            height: Theme.px(140)
            radius: Theme.radius
            border.width: cur ? Theme.ringRowWidth : 0
            border.color: Theme.ringRow
            color: cur ? Theme.fillRow : "transparent"
            Item {
                id: cover
                x: Theme.px(10); anchors.verticalCenter: parent.verticalCenter
                width: Theme.px(80); height: Theme.px(120)
                // Until the picture has arrived: the shimmer. Without one, or when it failed: the icon.
                readonly property bool pending: row.poster !== "" && !thumb.shown && thumb.status !== Image.Error
                readonly property bool missing: row.poster === "" || thumb.status === Image.Error
                onPendingChanged: page.loadingCovers += pending ? 1 : -1
                Component.onCompleted: if (pending) page.loadingCovers++
                Component.onDestruction: if (pending) page.loadingCovers--
                Rectangle { anchors.fill: parent; radius: Theme.coverRadius; color: Theme.surfaceHi }
                Picture {
                    id: thumb
                    failedLook: false   // its own icon (below)
                    anchors.fill: parent
                    decodeWidth: width * 2
                    source: row.poster
                    fillMode: Image.PreserveAspectCrop
                    opacity: shown ? 1 : 0
                    Fade on opacity { duration: Theme.anim }
                }
                Shimmer {
                    anchors.fill: parent
                    phase: page.shimmerPhase
                    opacity: cover.pending ? 1 : 0
                    visible: opacity > 0
                    Fade on opacity { duration: Theme.anim }
                }
                Icon {
                    anchors.centerIn: parent
                    visible: cover.missing
                    name: "image"
                    size: Theme.px(26)
                    color: Theme.textFaint
                }
            }
            Column {
                anchors { left: cover.right; leftMargin: Theme.pad(14); right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                spacing: Theme.pad(4)
                Item {
                    width: parent.width
                    height: titleText.implicitHeight
                    Text {
                        id: titleText
                        width: Math.min(implicitWidth, parent.width - yearText.width - Theme.pad(8))
                        text: row.title
                        textFormat: Text.PlainText   // names and text from outside, shown as they are
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fs(18)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        id: yearText
                        anchors { left: titleText.right; leftMargin: Theme.pad(8); baseline: titleText.baseline }
                        visible: row.year > 0
                        text: "(" + row.year + ")"
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fs(18)
                    }
                }
                // One line of facts: the rating, genres, and the director when known.
                Text {
                    width: parent.width
                    visible: text !== ""
                    textFormat: Text.StyledText
                    text: {
                        const p = []
                        if (row.rating > 0)
                            p.push("<font color=\"" + Theme.accent + "\">★ " + row.rating.toFixed(1) + "</font>")
                        if (row.genres) p.push(Theme.escapeHtml(row.genres))
                        if (row.who !== "") p.push(Theme.escapeHtml(row.who))
                        return p.join("  ·  ")
                    }
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fs(14)
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: row.overview
                    textFormat: Text.PlainText   // names and text from outside, shown as they are
                    color: Theme.textSoft
                    font.family: Theme.font
                    font.pixelSize: Theme.fs(14)
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }
            TapArea { anchors.fill: parent; onClicked: page.apply(index) }
        }
        Keys.onLeftPressed: kb.forceActiveFocus()
        Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; page.apply(currentIndex) }
        Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; page.apply(currentIndex) }
    }
    function apply(i) {
        const r = results[i]
        if (!r) return
        if (type !== "movie" && searchAs === "movie") {
            // The show becomes movies matched to this film; its page is gone.
            const n = library.convertToMovies(itemId, r.tmdbId).length
            if (n === 0) return   // not saved: the library error says why
            sounds.play("success")
            app.toast(n === 1 ? qsTr("“%1” is now a movie").arg(r.title) : qsTr("“%1” split into %2 movies").arg(r.title).arg(n))
            app.backPast("show", itemId)
            return
        }
        if (type === "movie" && searchAs === "show") {
            // The movie (and the others in its folder) become this series.
            const showId = library.convertToShow(itemId, r.tmdbId)
            if (showId <= 0) return
            sounds.play("success")
            app.toast(qsTr("“%1” is now a series").arg(r.title))
            app.backPast("movie", itemId)
            app.openDetails("show", showId)
            return
        }
        library.applyMatch(type, itemId, r.tmdbId)
        sounds.play("success")
        app.toast(qsTr("Matched to “%1”").arg(r.title))
        app.back()
    }

    // Waiting for TMDB: a magnifier breathes in the results panel, as the player's logo does while a file opens (opacity 1 to 0.25 and back, 1.4 s each way; held at half with Reduce motion).
    Column {
        anchors.centerIn: resultList
        visible: page.searching
        spacing: Theme.gap(14)
        Icon {
            id: breath
            anchors.horizontalCenter: parent.horizontalCenter
            name: "search"
            size: Theme.px(40)
            color: Theme.textDim
            opacity: 0.5
            SequentialAnimation on opacity {
                running: page.searching && !Theme.reduceMotion
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.25; duration: Theme.dur.pulse; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.25; to: 1; duration: Theme.dur.pulse; easing.type: Easing.InOutSine }
            }
        }
        Label {
            role: "body"
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Looking up “%1”…").arg(page.searchedFor)
            color: Theme.textFaint
        }
    }
    Label {
        role: "body"
        anchors.centerIn: resultList
        visible: !page.searching && resultList.count === 0 && library.metadataOnline && !page.searched
        text: qsTr("Edit the title, then choose Search.")
        color: Theme.textFaint
    }
    // A search that found nothing: say so (or that TMDB couldn't be
    // reached), instead of the same prompt as before searching.
    EmptyState {
        anchors.centerIn: resultList
        width: Math.min(resultList.width, Theme.px(460))
        visible: !page.searching && page.searched && resultList.count === 0 && library.metadataOnline
        compact: true
        readonly property bool offline: page.searchFailed || library.tmdbKeyStatus === "offline"
        art: offline ? "offline" : "search"
        error: offline
        title: offline ? qsTr("Can't reach TMDB") : qsTr("No matches for “%1”").arg(page.searchedFor)
        message: offline ? qsTr("Check your internet, then search again.")
                         : qsTr("Try the original title, use fewer words, or skip the year.")
    }

    HintBar {
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: nameList.activeFocus ? [{ btn: "A", text: qsTr("Add to title") }, { btn: "B", text: qsTr("Back") }]
                                    : [{ btn: "LB", text: qsTr("Delete word") }, { btn: "B", text: qsTr("Back") }]
    }
}
