import QtQuick

// Choose a cover (poster) or backdrop: none, a picture file of your own, the one next to the video, or one of TMDB's.
// An episode (type "still") has one row, its still.
// Two titled rows that scroll sideways: covers, then backdrops. Under each picture its size, and where it came from
// when it is not TMDB's.
//   ◀▶ move along a row, ▲▼ (or LB/RB) switch rows, A (or a click) uses the
//   image, X (or "Use default", shown once artwork was picked by hand) goes
//   back to the default, B leaves.
LibraryPage {
    id: page
    backKeys: false   // its own Back handling, below
    property string type: "movie"
    property int itemId: 0
    readonly property bool still: type === "still"
    // Where focus lands: the covers, or for an episode its one row.
    readonly property Item firstRow: still ? backdropRow : coverRow
    property string title
    property var posters: []
    property var backdrops: []
    property string status: qsTr("Loading artwork…")
    property bool failed: false
    // The pictures on disk (folderPoster, ownPoster, ... and `folder`), from artworkOptionsReady.
    property var files: ({})
    // In use: a TMDB path, a picture file's path, "none", or "" (unknown).
    property string currentPoster: ""
    property string currentBackdrop: ""
    readonly property bool loaded: status === ""
    readonly property bool waiting: !loaded && !failed
    property bool custom: false   // picked by hand: there is a default to go back to
    readonly property alias defaultButton: defaultBtn
    readonly property bool coversFocused: coverRow.activeFocus
    // Drives every placeholder's shimmer (see Shimmer). Runs only while a
    // tile is still waiting (it redraws the window every frame); frozen at 0
    // with Reduce motion.
    property real shimmerPhase: 0
    property int shimmering: 0   // tiles waiting
    NumberAnimation on shimmerPhase {
        running: page.visible && !Theme.reduceMotion && page.shimmering > 0
        from: 0.001; to: 1; duration: Theme.dur.pulse; loops: Animation.Infinite
    }

    // A row's tiles: "None" and "Choose a file" first, then the user's own copy and the picture next to the video, then
    // TMDB's. The first two need nothing, so they are there from the start, also when the list fails or is empty.
    function itemsFor(kind) {
        const own = kind === 0 ? files.ownPoster : files.ownBackdrop
        const folder = kind === 0 ? files.folderPoster : files.folderBackdrop
        const out = [{ path: "", none: true }, { add: true }]
        if (own && own.path) out.push(Object.assign({ source: "own" }, own))
        if (folder && folder.path) out.push(Object.assign({ source: "folder" }, folder))
        return out.concat(loaded ? (kind === 0 ? posters : backdrops) : [])
    }
    function currentFor(kind) { return kind === 0 ? currentPoster : currentBackdrop }
    function inUse(kind, it) {
        const cur = currentFor(kind)
        return !!it && !it.add && (it.none ? cur === "none" : it.path === cur)
    }
    // Each row starts on the image in use.
    function focusCurrent() {
        coverRow.showInUse()
        backdropRow.showInUse()
    }

    Component.onDestruction: library.cancelArtworkOptions()
    Component.onCompleted: {
        custom = library.hasCustomArtwork(type, itemId)
        library.artworkOptions(type, itemId)
        firstRow.forceActiveFocus()
    }
    Connections {
        target: library
        function onArtworkOptionsReady(o) {
            page.files = o
            // Also without TMDB's list: a picture file in use is marked.
            page.currentPoster = o.currentPoster || ""
            page.currentBackdrop = o.currentBackdrop || ""
            // Said once, as the event it is; the rows keep None, which needs nothing from TMDB.
            if (o.error) { page.status = o.error; page.failed = true; app.toast(qsTr("Couldn't load artwork. %1").arg(o.error)); return }
            page.posters = o.posters || []
            page.backdrops = o.backdrops || []
            page.status = ""
            Qt.callLater(page.focusCurrent)
            // Land on a row that has something to choose.
            if (page.posters.length === 0 && page.backdrops.length > 0) backdropRow.forceActiveFocus()
        }
    }

    Connections {
        target: library
        // Refreshes the "in use" marks once the default is back.
        function onArtworkReset() { library.artworkOptions(page.type, page.itemId) }
        function onArtworkImported(kind, error) {
            if (error) { app.toast(error); return }
            page.custom = true
            app.toast(kind === "poster" ? qsTr("Cover changed") : page.still ? qsTr("Still changed") : qsTr("Backdrop changed"))
            // Shows the copy in its row, in use.
            library.artworkOptions(page.type, page.itemId)
        }
    }

    // Any picture file, through the app's own file browser; the app keeps a copy (Library::importArtwork).
    function pickFile(kind) {
        app.openFolderPicker({ title: kind === 0 ? qsTr("Choose a cover") : still ? qsTr("Choose a still") : qsTr("Choose a backdrop"), hint: qsTr("Choose a picture"),
                               useText: "", fileIcon: "image", path: files.folder || "",
                               files: function(p) { return library.listImages(p) },
                               chosen: function(p) { library.importArtwork(page.type, page.itemId, kind === 0 ? "poster" : "fanart", p) } })
    }
    function choose(kind, it) {
        // The one in use already: nothing to change (and no "Use default" to offer for it).
        if (!it || inUse(kind, it)) return
        if (it.add) { pickFile(kind); return }
        if (it.source) library.useArtworkFile(type, itemId, kind === 0 ? "poster" : "fanart", it.path)
        else library.setArtwork(type, itemId, kind === 0 ? "poster" : "fanart", it.path)
        custom = true
        if (kind === 0) currentPoster = it.none ? "none" : it.path
        else currentBackdrop = it.none ? "none" : it.path
        app.toast(it.none ? (kind === 0 ? qsTr("Cover removed") : still ? qsTr("Still removed") : qsTr("Backdrop removed"))
                          : (kind === 0 ? qsTr("Cover changed") : still ? qsTr("Still changed") : qsTr("Backdrop changed")))
    }
    function resetDefault() {
        library.resetArtwork(type, itemId)
        app.toast(qsTr("Artwork reset"))
        currentPoster = ""
        currentBackdrop = ""
        // The button goes: its focus too.
        if (defaultBtn.activeFocus) firstRow.forceActiveFocus()
        custom = false
    }

    // --- One titled, sideways-scrolling row -----------------------------------
    component ArtRow: FocusScope {
        id: rowRoot
        property int kind: 0                 // 0 covers, 1 backdrops
        property string heading
        property real thumbW
        property real thumbH
        readonly property var items: page.itemsFor(kind)
        readonly property int imageCount: items.length - 2   // all but None and Choose a file
        // Two caption lines under each picture: its size, then where it came from and whether it is in use.
        readonly property real captionH: rowRoot.captionGap + 2 * lineProbe.height + Theme.px(1)
        // Clear of the focused picture, which grows 8 px on each side.
        readonly property real captionGap: Theme.pad(12) + Theme.px(8)
        width: parent ? parent.width : 0
        Label { id: lineProbe; role: "caption"; visible: false; text: "0" }
        height: label.height + Theme.px(14) + list.height

        // Opens on the image in use, centred where the row's ends allow, so nothing moves until you navigate.
        function showInUse() {
            let i = 0
            for (let k = 0; k < items.length; ++k) if (page.inUse(kind, items[k])) i = k
            Theme.placeAt(list, i, thumbW, items.length, (list.width - thumbW) / 2)
        }

        // Row title, with the number of pictures.
        Row {
            id: label
            x: Theme.gutter
            spacing: Theme.pad(10)
            Label {
                id: headingText
                role: "title"
                text: rowRoot.heading
                color: rowRoot.activeFocus ? Theme.text : Theme.textDim
                Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            }
            Label {
                role: "title"
                anchors.baseline: headingText.baseline
                visible: page.loaded
                text: rowRoot.imageCount
                color: Theme.textFaint
                font.features: { "tnum": 1 }
            }
        }

        FocusList {
            id: list
            anchors { top: label.bottom; topMargin: Theme.pad(14) }
            width: parent.width
            // Room for the focused tile's zoom and ring, and the captions.
            height: rowRoot.thumbH + Theme.px(20) + rowRoot.captionH
            orientation: ListView.Horizontal
            spacing: Theme.gap(20)
            leftMargin: Theme.gutter
            rightMargin: Theme.gutter
            focus: true
            keyNavigationEnabled: true
            // With keys the current tile stays between the margins; the row scrolls only when it would leave them.
            // The mouse never moves the row by itself: following the current tile, a click on one half off screen (or
            // after scrolling) made the row jump.
            highlightRangeMode: keyInjector.mouseActive ? ListView.NoHighlightRange : ListView.ApplyRange
            highlightFollowsCurrentItem: !keyInjector.mouseActive
            preferredHighlightBegin: Theme.gutter
            preferredHighlightEnd: width - Theme.gutter
            travel: Theme.dur.cursorWide
                        flickableDirection: Flickable.HorizontalFlick
            cacheBuffer: Theme.px(800)
            // Placeholders fill the row after the tiles there are until TMDB's list arrives.
            model: page.waiting ? rowRoot.items.length + Math.ceil(width / (rowRoot.thumbW + spacing)) : rowRoot.items.length
            // The placeholders are not tiles to pick: the keys stop at the last real tile until the list is in.
            Keys.onRightPressed: (e) => { e.accepted = page.waiting && currentIndex >= rowRoot.items.length - 1 }

            delegate: Item {
                id: cell
                required property int index
                readonly property var item: rowRoot.items[index]
                // The picture file, or TMDB's thumbnail kept on disk: empty until saved, which is when the shimmer shows.
                function sourceOf(it) { return !it || it.none || it.add ? "" : it.url || library.previewFor(it.thumb) }
                property string local: sourceOf(cell.item)
                onItemChanged: local = sourceOf(cell.item)
                Connections {
                    target: library
                    function onArtworkPreviewReady(thumb, source) { if (cell.item && cell.item.thumb === thumb) cell.local = source }
                }
                readonly property bool isNone: !!cell.item && cell.item.none === true
                readonly property bool isAdd: !!cell.item && cell.item.add === true
                readonly property bool used: page.inUse(rowRoot.kind, cell.item)
                readonly property bool focused: ListView.isCurrentItem && list.activeFocus && !!cell.item
                width: rowRoot.thumbW
                height: list.height

                Rectangle {
                    id: thumbFrame
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Theme.px(10)
                    width: rowRoot.thumbW
                    height: rowRoot.thumbH
                    radius: Theme.coverRadius
                    color: Theme.surface
                    // Grow by the same number of pixels whatever the width.
                    transform: PixelScale { item: thumbFrame; lift: thumbMouse.pressed ? -Theme.px(4) : cell.focused ? Theme.px(8) : (thumbMouse.hovering) ? Theme.px(4) : 0 }
                    z: cell.focused ? 2 : 0

                    RoundedImage {
                        failedLook: false   // its own icon (below)
                        id: thumbImage
                        anchors.fill: parent
                        visible: !!cell.item && !cell.isNone && !cell.isAdd
                        source: cell.local
                        sourceWidth: Theme.coverDecodeWidth(rowRoot.thumbW, 1)
                        asynchronous: true
                    }
                    // Until the list, then the picture, has arrived. It fades out
                    // over the image rather than snapping off.
                    Shimmer {
                        anchors.fill: parent
                        phase: page.shimmerPhase
                        readonly property bool pending: !cell.isNone && !cell.isAdd && (page.waiting
                            || (thumbImage.visible && (cell.local === "" || (thumbImage.status !== Image.Ready && thumbImage.status !== Image.Error))))
                        opacity: pending ? 1 : 0
                        visible: opacity > 0
                        property bool counted: false
                        function count() {
                            if (pending === counted) return
                            counted = pending
                            page.shimmering += pending ? 1 : -1
                        }
                        onPendingChanged: count()
                        Component.onCompleted: count()
                        Component.onDestruction: if (counted) page.shimmering -= 1
                        Fade on opacity { duration: Theme.anim }
                    }
                    // Couldn't load (offline, removed on TMDB): say so instead of a blank tile.
                    Icon {
                        anchors.centerIn: parent
                        visible: thumbImage.visible && cell.local !== "" && thumbImage.status === Image.Error
                        name: "image"
                        size: Theme.px(32)
                        color: Theme.textDim
                    }
                    // "None": no cover/backdrop (the title card / dot screen shows). "Choose a file": any picture.
                    Column {
                        visible: cell.isNone || cell.isAdd
                        anchors.centerIn: parent
                        spacing: Theme.pad(8)
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: cell.isAdd ? "image" : "close"; size: Theme.px(32); color: Theme.textDim }
                        Label {
                            role: "body"
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: cell.isAdd ? qsTr("Choose a file") : qsTr("None")
                            color: Theme.textDim
                            font.weight: Font.DemiBold
                        }
                    }
                    // The image in use: accent outline and badge, just outside the image like the focus ring.
                    Rectangle {
                        anchors { fill: parent; margins: -Theme.px(3) }
                        radius: Theme.coverRadius + Theme.px(3)
                        color: "transparent"
                        border.width: Theme.px(3)
                        border.color: Theme.accent
                        visible: cell.used && !cell.focused
                    }
                    // Focus ring.
                    FocusRing {
                        opacity: cell.focused ? 1 : 0
                        Fade on opacity { duration: Theme.anim; easing: Easing.OutCubic }
                    }
                    TapArea {
                        id: thumbMouse
                        anchors.fill: parent
                        onClicked: { if (!cell.item) return; list.currentIndex = cell.index; rowRoot.forceActiveFocus(); page.choose(rowRoot.kind, cell.item) }
                    }
                }
                // Under the picture, still while it lifts: its size (e.g. 3840 × 2160), then where it came from when not
                // TMDB, and "In use". Two lines on every tile, so the row lines up.
                Column {
                    anchors { top: thumbFrame.bottom; topMargin: rowRoot.captionGap; horizontalCenter: parent.horizontalCenter }
                    width: rowRoot.thumbW
                    spacing: Theme.px(1)
                    visible: !cell.isAdd
                    Label {
                        role: "caption"
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: cell.item && cell.item.width > 0 ? cell.item.width + " × " + cell.item.height : " "
                        color: cell.focused ? Theme.text : Theme.textDim
                        // Always bold; focus only changes the colour (no width jump), as under the covers.
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                        elide: Text.ElideRight
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        Label {
                            role: "caption"
                            readonly property string from: !cell.item ? "" : cell.item.source === "own" ? qsTr("Your file")
                                                         : cell.item.source === "folder" ? qsTr("From folder") : ""
                            text: from + (from && cell.used ? " · " : "") || " "
                            color: Theme.textFaint
                        }
                        Label {
                            role: "caption"
                            visible: cell.used
                            text: qsTr("In use")
                            color: Theme.accent
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
            Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) page.choose(rowRoot.kind, rowRoot.items[currentIndex]) }
            Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) page.choose(rowRoot.kind, rowRoot.items[currentIndex]) }
        }

    }

    // --- Page ---------------------------------------------------------------
    Label {
        id: heading
        role: "page"
        x: Theme.gutter
        y: Theme.edgeTop
        width: parent.width - Theme.gutter * 2 - (defaultBtn.visible ? defaultBtn.width + Theme.gap(24) : 0)
        text: qsTr("Artwork for %1").arg(page.title)
        elide: Text.ElideRight
    }

    Button {
        id: defaultBtn
        anchors { right: parent.right; rightMargin: Theme.gutter; verticalCenter: heading.verticalCenter }
        visible: page.custom
        text: qsTr("Use default")
        onActivated: page.resetDefault()
        Keys.onDownPressed: page.firstRow.forceActiveFocus()
    }

    Column {
        id: rows
        anchors { top: heading.bottom; topMargin: Theme.gap(24); left: parent.left; right: parent.right }
        spacing: Theme.gap(28)
        ArtRow {
            id: coverRow
            kind: 0
            visible: !page.still
            heading: qsTr("Covers")
            thumbW: Theme.px(160)
            thumbH: Theme.px(240)
            Keys.onDownPressed: backdropRow.forceActiveFocus()
            Keys.onUpPressed: if (page.custom) defaultBtn.forceActiveFocus()
        }
        ArtRow {
            id: backdropRow
            kind: 1
            heading: page.still ? qsTr("Stills") : qsTr("Backdrops")
            thumbW: Theme.px(336)
            thumbH: Theme.px(189)
            Keys.onUpPressed: if (!page.still) coverRow.forceActiveFocus(); else if (page.custom) defaultBtn.forceActiveFocus()
        }
    }

    // Loading: the rows show placeholder tiles after None. An error is a toast; nothing found, the heading's count (0).

    HintBar {
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: [{ btn: "A", text: qsTr("Use this") }]
               .concat(page.custom ? [{ btn: "X", text: qsTr("Use default") }] : [])
               .concat([{ btn: "B", text: qsTr("Back") }])
    }

    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_PageUp: page.firstRow.forceActiveFocus(); break
        case Qt.Key_PageDown: backdropRow.forceActiveFocus(); break
        case Qt.Key_F2: if (!e.isAutoRepeat) page.resetDefault(); break
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace: if (!e.isAutoRepeat) app.back(); break
        default: return
        }
        e.accepted = true
    }
}
