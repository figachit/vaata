import QtQuick

// Fix a wrong or missing match: type a title (optionally ending in a year),
// search TMDB and pick a result, or just save the typed title.
LibraryPage {
    id: page
    property string type: "movie"
    property int itemId: 0
    property string initialQuery: ""
    property var results: []
    property bool searching: false
    property bool searched: false        // a search has answered (for "no matches")
    property string searchedFor: ""
    // What to look for. A show can be searched as a movie: picking a result
    // then makes its files movies (a film in parts, say).
    property string searchAs: type === "movie" ? "movie" : "show"
    onSearchAsChanged: { results = []; searched = false; if (kb.text.trim() !== "") search() }
    // Original file / folder names, in case the cleaned-up title lost something.
    readonly property var origins: library.sourceNames(type, itemId)
    function useOrigin(name) {
        kb.text = name
        kb.typing = true
        if (library.metadataOnline) search()
        else kb.forceActiveFocus()
    }

    readonly property var parsed: {
        var m = kb.text.trim().match(/^(.*?)[\s(]*((?:19|20)\d{2})\)?$/)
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
    function search() {
        if (!library.metadataOnline || parsed.title === "") return
        searching = true
        results = []
        searchedFor = parsed.title
        library.identifySearch(searchAs, parsed.title, parsed.year)
    }
    Connections {
        target: library
        function onIdentifyResults(list) {
            page.searching = false
            page.searched = true
            page.results = list
            if (list.length > 0) resultList.forceActiveFocus()
        }
    }
    Component.onCompleted: { kb.text = initialQuery; kb.forceActiveFocus() }
    // An answer that comes after the page is gone is for nobody (or for the next Identify page).
    Component.onDestruction: library.cancelIdentifySearch()

    Column {
        id: left
        x: Theme.gutter
        y: Theme.edgeTop   // below a TV's cropped edge
        spacing: Theme.gap(16)

        Text {
            text: page.type === "movie" ? qsTr("Identify movie") : qsTr("Identify series")
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
        }
        // A show can be searched as a movie (it may be one film in parts),
        // and a movie as a series (episodes taken for films).
        Row {
            id: asRow
            spacing: Theme.pad(8)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Search as")
                color: Theme.textFaint
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
            }
            Button {
                id: asShow
                text: qsTr("Series")
                checked: page.searchAs === "show"
                onActivated: page.searchAs = "show"
                KeyNavigation.right: asMovie
                Keys.onDownPressed: kb.forceActiveFocus()
            }
            Button {
                id: asMovie
                text: qsTr("Movie")
                checked: page.searchAs === "movie"
                onActivated: page.searchAs = "movie"
                KeyNavigation.left: asShow
                Keys.onDownPressed: kb.forceActiveFocus()
            }
        }
        Text {
            width: kb.width
            text: kb.displayText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
            font.weight: Font.DemiBold
            elide: Text.ElideLeft
        }
        OnScreenKeyboard {
            id: kb
            focus: true
            doneLabel: library.metadataOnline ? qsTr("Search") : qsTr("Save")
            wrapRight: false   // ▶ from the last key goes to the results
            onDone: library.metadataOnline ? page.search() : page.saveTitle()
            onExitDown: originList.count > 0 ? originList.forceActiveFocus() : saveBtn.forceActiveFocus()
            onExitRight: if (resultList.count > 0) resultList.forceActiveFocus()
            onExitUp: if (asRow.visible) (page.searchAs === "movie" ? asMovie : asShow).forceActiveFocus()
        }
        Text {
            visible: originList.count > 0
            text: qsTr("Original name")
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
            font.capitalization: Font.AllUppercase
            font.letterSpacing: Theme.capsSpacing
        }
        ListView {
            id: originList
            width: kb.width
            height: contentHeight
            interactive: false
            keyNavigationEnabled: true
            spacing: Theme.pad(4)
            model: page.origins
            delegate: Rectangle {
                readonly property bool cur: ListView.isCurrentItem && originList.activeFocus
                width: originList.width
                height: Theme.tabH
                radius: Theme.radius
                color: cur ? Theme.text : (originMouse.containsMouse && app.hoverAt(originMouse)) ? Theme.fillSelected : Theme.fillSubtle
                Text {
                    anchors { fill: parent; leftMargin: Theme.pad(12); rightMargin: Theme.pad(12) }
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    color: parent.cur ? Theme.bg : Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                    elide: Text.ElideMiddle
                }
                MouseArea { id: originMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: page.useOrigin(modelData) }
            }
            Keys.onUpPressed: { if (currentIndex > 0) decrementCurrentIndex(); else kb.forceActiveFocus() }
            Keys.onDownPressed: { if (currentIndex < count - 1) incrementCurrentIndex(); else saveBtn.forceActiveFocus() }
            Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; page.useOrigin(page.origins[currentIndex]) }
            Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; page.useOrigin(page.origins[currentIndex]) }
            Keys.onRightPressed: if (resultList.count > 0) resultList.forceActiveFocus()
        }
        Button {
            id: saveBtn
            text: qsTr("Use “%1” as title").arg(page.parsed.title)
            onActivated: page.saveTitle()
            Keys.onUpPressed: originList.count > 0 ? originList.forceActiveFocus() : kb.forceActiveFocus()
            Keys.onRightPressed: if (resultList.count > 0) resultList.forceActiveFocus()
        }
        Text {
            width: kb.width
            visible: !library.metadataOnline
            wrapMode: Text.Wrap
            text: qsTr("Online lookup is off. Add a TMDB API key in Settings to search for posters and descriptions.")
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
        }
    }

    ListView {
        id: resultList
        anchors { left: left.right; leftMargin: Theme.space(36); right: parent.right; rightMargin: Theme.gutter; top: parent.top; topMargin: Theme.edgeTop; bottom: parent.bottom; bottomMargin: Theme.space(56) }
        clip: true
        spacing: Theme.pad(8)
        model: page.results
        delegate: Rectangle {
            readonly property bool cur: ListView.isCurrentItem && resultList.activeFocus
            width: resultList.width
            height: Theme.px(118)
            radius: Theme.radius
            color: cur ? Theme.surfaceHi : "transparent"
            border.width: cur ? Theme.px(2) : 0
            border.color: Theme.text
            Image {
                id: thumb
                x: Theme.px(10); anchors.verticalCenter: parent.verticalCenter
                width: Theme.px(66); height: Theme.px(99)
                sourceSize.width: width * 2
                source: modelData.poster
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                // No poster, or it didn't load: a placeholder, not an empty box.
                Icon {
                    anchors.centerIn: parent
                    visible: thumb.status !== Image.Ready
                    name: "image"
                    size: Theme.px(26)
                    color: Theme.textFaint
                }
            }
            Column {
                anchors { left: thumb.right; leftMargin: Theme.pad(14); right: parent.right; rightMargin: Theme.pad(12); verticalCenter: parent.verticalCenter }
                spacing: Theme.pad(4)
                Text {
                    width: parent.width
                    text: modelData.title + (modelData.year ? "  (" + modelData.year + ")" : "")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: modelData.overview
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.apply(index) }
        }
        Keys.onLeftPressed: kb.forceActiveFocus()
        Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; page.apply(currentIndex) }
        Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; page.apply(currentIndex) }
    }
    function apply(i) {
        var r = results[i]
        if (!r) return
        if (type !== "movie" && searchAs === "movie") {
            // The show becomes movies matched to this film; its page is gone.
            var n = library.convertToMovies(itemId, r.tmdbId).length
            if (n === 0) return   // not saved: the library error says why
            sounds.play("success")
            app.toast(n === 1 ? qsTr("“%1” is now a movie").arg(r.title) : qsTr("“%1” is now %2 movies").arg(r.title).arg(n))
            app.backPast("show", itemId)
            return
        }
        if (type === "movie" && searchAs === "show") {
            // The movie (and the others in its folder) become this series.
            var showId = library.convertToShow(itemId, r.tmdbId)
            if (showId <= 0) return
            sounds.play("success")
            app.toast(qsTr("“%1” is now a series").arg(r.title))
            app.backPast("movie", itemId)
            app.openDetails("show", showId)
            return
        }
        library.applyMatch(type, itemId, r.tmdbId)
        sounds.play("success")
        app.toast(qsTr("Matched to %1").arg(r.title))
        app.back()
    }

    Text {
        anchors.centerIn: resultList
        visible: page.searching || (resultList.count === 0 && library.metadataOnline && !page.searched)
        text: page.searching ? qsTr("Searching…") : qsTr("Edit the title and press Search")
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }
    // A search that found nothing: say so (or that TMDB couldn't be
    // reached), instead of the same prompt as before searching.
    EmptyState {
        anchors.centerIn: resultList
        width: Math.min(resultList.width, Theme.px(460))
        visible: !page.searching && page.searched && resultList.count === 0 && library.metadataOnline
        compact: true
        readonly property bool offline: library.tmdbKeyStatus === "offline"
        art: offline ? "offline" : "search"
        error: offline
        title: offline ? qsTr("Can't reach TMDB") : qsTr("No matches for “%1”").arg(page.searchedFor)
        message: offline ? qsTr("Check the connection, then search again.")
                         : qsTr("Try the original title, fewer words, or leave out the year.")
    }

    HintBar {
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: [{ btn: "LB", text: qsTr("Delete word"), key: Qt.Key_PageUp }, { btn: "B", text: qsTr("Back") }]
    }
}
