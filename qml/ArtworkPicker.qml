import QtQuick

// Choose a cover (poster) or backdrop among the ones TMDB has for a title.
// Two titled rows that scroll sideways: covers, then backdrops.
//   ◀▶ move along a row, ▲▼ (or LB/RB) switch rows, A (or a click) uses the
//   image, X goes back to the default, B leaves.
LibraryPage {
    id: page
    backKeys: false   // its own Back handling, below
    property string type: "movie"
    property int itemId: 0
    property string title
    property var posters: []
    property var backdrops: []
    property string status: qsTr("Loading artwork…")
    property bool failed: false
    // In use: a TMDB path, "none", or "" (unknown, e.g. a local poster.jpg).
    property string currentPoster: ""
    property string currentBackdrop: ""
    readonly property bool loaded: status === ""
    readonly property bool waiting: !loaded && !failed
    // Drives every placeholder's shimmer (see Shimmer). Runs while the page
    // has tiles to wait for; frozen at 0 with Reduce motion.
    property real shimmerPhase: 0
    NumberAnimation on shimmerPhase {
        running: page.visible && !Theme.reduceMotion
        from: 0.001; to: 1; duration: 1400; loops: Animation.Infinite
    }

    // A row's tiles: a "None" tile first, then TMDB's images.
    function itemsFor(kind) {
        if (!loaded) return []
        var list = kind === 0 ? posters : backdrops
        return list.length > 0 ? [{ path: "", none: true }].concat(list) : []
    }
    function currentFor(kind) { return kind === 0 ? currentPoster : currentBackdrop }
    function inUse(kind, it) {
        var cur = currentFor(kind)
        return !!it && (it.none ? cur === "none" : it.path === cur)
    }
    // Each row starts on the image in use.
    function focusCurrent() {
        coverRow.showInUse()
        backdropRow.showInUse()
    }

    Component.onDestruction: library.cancelArtworkOptions()
    Component.onCompleted: {
        library.artworkOptions(type, itemId)
        coverRow.forceActiveFocus()
    }
    Connections {
        target: library
        function onArtworkOptionsReady(o) {
            if (o.error) { page.status = o.error; page.failed = true; return }
            page.posters = o.posters || []
            page.backdrops = o.backdrops || []
            page.currentPoster = o.currentPoster || ""
            page.currentBackdrop = o.currentBackdrop || ""
            page.status = ""
            Qt.callLater(page.focusCurrent)
            // Land on a row that has something to choose.
            if (page.posters.length === 0 && page.backdrops.length > 0) backdropRow.forceActiveFocus()
        }
    }

    function choose(kind, it) {
        if (!it) return
        library.setArtwork(type, itemId, kind === 0 ? "poster" : "fanart", it.path)
        if (kind === 0) currentPoster = it.none ? "none" : it.path
        else currentBackdrop = it.none ? "none" : it.path
        app.toast(it.none ? (kind === 0 ? qsTr("Cover removed") : qsTr("Backdrop removed"))
                          : (kind === 0 ? qsTr("Cover changed") : qsTr("Backdrop changed")))
    }
    function resetDefault() {
        library.resetArtwork(type, itemId)
        app.toast(qsTr("Artwork reset to the default"))
        currentPoster = ""
        currentBackdrop = ""
        library.artworkOptions(type, itemId)   // refresh the "in use" marks
    }

    // --- One titled, sideways-scrolling row -----------------------------------
    component ArtRow: FocusScope {
        id: rowRoot
        property int kind: 0                 // 0 covers, 1 backdrops
        property string heading
        property real thumbW
        property real thumbH
        readonly property var items: page.itemsFor(kind)
        readonly property int imageCount: kind === 0 ? page.posters.length : page.backdrops.length
        width: parent ? parent.width : 0
        height: label.height + Theme.px(14) + list.height

        // Opens on the image in use, centred (as far as the row's ends
        // allow), so it's inside the range the row keeps the current tile in
        // and nothing moves until you navigate.
        function showInUse() {
            var i = 0
            for (var k = 0; k < items.length; ++k) if (page.inUse(kind, items[k])) i = k
            Theme.placeAt(list, i, thumbW, items.length, (list.width - thumbW) / 2)
        }

        // Row title, with the number of images TMDB has.
        Row {
            id: label
            x: Theme.gutter
            spacing: Theme.px(10)
            Text {
                id: headingText
                text: rowRoot.heading
                color: rowRoot.activeFocus ? Theme.text : Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                font.weight: Font.Bold
                Behavior on color { ColorAnimation { duration: Theme.anim } }
            }
            Text {
                anchors.baseline: headingText.baseline
                visible: page.loaded
                text: rowRoot.imageCount
                color: Theme.textFaint
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        ListView {
            id: list
            anchors { top: label.bottom; topMargin: Theme.px(14) }
            width: parent.width
            // Room for the focused tile's zoom and ring.
            height: rowRoot.thumbH + Theme.px(20)
            orientation: ListView.Horizontal
            spacing: Theme.px(20)
            leftMargin: Theme.gutter
            rightMargin: Theme.gutter
            focus: true
            keyNavigationEnabled: true
            highlightRangeMode: ListView.ApplyRange
            // The current tile stays between the margins; the row scrolls only
            // when it would leave them. (The end is where the tile's far edge
            // may reach, not its start.)
            preferredHighlightBegin: Theme.gutter
            preferredHighlightEnd: width - Theme.gutter
            highlightMoveDuration: 200
                        flickableDirection: Flickable.HorizontalFlick
            cacheBuffer: Theme.px(800)
            // Placeholders fill the row until TMDB's list arrives.
            model: page.waiting ? Math.ceil(width / (rowRoot.thumbW + spacing)) : rowRoot.items.length

            delegate: Item {
                id: cell
                required property int index
                readonly property var item: rowRoot.items[index]
                // The thumbnail kept on disk (library.previewFor); empty until
                // it has been saved, which is when the shimmer shows.
                property string local: cell.item && !cell.item.none ? library.previewFor(cell.item.thumb) : ""
                onItemChanged: local = cell.item && !cell.item.none ? library.previewFor(cell.item.thumb) : ""
                Connections {
                    target: library
                    function onArtworkPreviewReady(thumb, source) { if (cell.item && cell.item.thumb === thumb) cell.local = source }
                }
                readonly property bool focused: ListView.isCurrentItem && list.activeFocus && page.loaded
                width: rowRoot.thumbW
                height: list.height

                Rectangle {
                    anchors.centerIn: parent
                    width: rowRoot.thumbW
                    height: rowRoot.thumbH
                    radius: Theme.coverRadius
                    color: Theme.surface
                    // Grow by about the same number of pixels whatever the width.
                    scale: thumbMouse.pressed ? 1 - Theme.px(8) / width : cell.focused ? 1 + Theme.px(16) / width : (thumbMouse.containsMouse && app.hoverAt(thumbMouse)) ? 1 + Theme.px(8) / width : 1
                    Behavior on scale { NumberAnimation { duration: Theme.move(Theme.anim); easing.type: Easing.OutCubic } }
                    z: cell.focused ? 2 : 0

                    RoundedImage {
                        id: thumbImage
                        anchors.fill: parent
                        visible: !!cell.item && !cell.item.none
                        source: cell.local
                        sourceWidth: rowRoot.thumbW * 1.15
                        asynchronous: true
                    }
                    // Until the list, then the picture, has arrived. It fades out
                    // over the image rather than snapping off.
                    Shimmer {
                        anchors.fill: parent
                        phase: page.shimmerPhase
                        readonly property bool pending: page.waiting
                            || (thumbImage.visible && (cell.local === "" || (thumbImage.status !== Image.Ready && thumbImage.status !== Image.Error)))
                        opacity: pending ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.move(Theme.anim) } }
                    }
                    // Couldn't load (offline, removed on TMDB): say so instead of a blank tile.
                    Icon {
                        anchors.centerIn: parent
                        visible: thumbImage.visible && cell.local !== "" && thumbImage.status === Image.Error
                        name: "image"
                        size: Theme.px(32)
                        color: Theme.textDim
                    }
                    // "None": no cover/backdrop (the title card / aurora shows).
                    Column {
                        visible: !!cell.item && cell.item.none === true
                        anchors.centerIn: parent
                        spacing: Theme.px(8)
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "close"; size: Theme.px(32); color: Theme.textDim }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("None")
                            color: Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontBody
                            font.weight: Font.DemiBold
                        }
                    }
                    // The image in use: accent outline and a badge. The
                    // outline sits just outside the image, like the focus
                    // ring, its corners 3 px rounder than the image's.
                    Rectangle {
                        anchors { fill: parent; margins: -Theme.px(3) }
                        radius: Theme.coverRadius + Theme.px(3)
                        color: "transparent"
                        border.width: Theme.px(3)
                        border.color: Theme.accent
                        visible: page.inUse(rowRoot.kind, cell.item) && !cell.focused
                    }
                    // State at the top right, facts at the bottom right (see Badge).
                    Badge {
                        kind: "current"
                        text: qsTr("In use")
                        shown: page.inUse(rowRoot.kind, cell.item)
                        anchors { top: parent.top; right: parent.right; margins: Theme.px(6) }
                    }
                    // Full size of the image on TMDB, e.g. 3840 × 2160.
                    Badge {
                        kind: "neutral"
                        text: cell.item ? cell.item.width + " × " + cell.item.height : ""
                        shown: !!cell.item && cell.item.width > 0
                        anchors { right: parent.right; bottom: parent.bottom; margins: Theme.px(6) }
                    }
                    // Focus ring.
                    Rectangle {
                        anchors { fill: parent; margins: -Theme.px(3) }
                        radius: Theme.coverRadius + Theme.px(3)
                        color: "transparent"
                        border.width: Theme.px(3)
                        border.color: Theme.text
                        opacity: cell.focused ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.anim } }
                    }
                    MouseArea {
                        id: thumbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { list.currentIndex = cell.index; rowRoot.forceActiveFocus(); page.choose(rowRoot.kind, cell.item) }
                    }
                }
            }
            Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) page.choose(rowRoot.kind, rowRoot.items[currentIndex]) }
            Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) page.choose(rowRoot.kind, rowRoot.items[currentIndex]) }
        }

        // Nothing to choose in this row.
        Text {
            x: Theme.gutter
            anchors.verticalCenter: list.verticalCenter
            visible: page.loaded && rowRoot.items.length === 0
            text: rowRoot.kind === 0 ? qsTr("TMDB has no covers for this title.")
                                     : qsTr("TMDB has no backdrops for this title.")
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
        }
    }

    // --- Page ---------------------------------------------------------------
    Text {
        id: heading
        x: Theme.gutter
        y: Theme.edgeTop
        width: parent.width - Theme.gutter * 2
        text: qsTr("Artwork · %1").arg(page.title)
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontPage
        font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
        font.weight: Font.Bold
        elide: Text.ElideRight
    }

    Column {
        id: rows
        anchors { top: heading.bottom; topMargin: Theme.px(24); left: parent.left; right: parent.right }
        spacing: Theme.px(28)
        ArtRow {
            id: coverRow
            kind: 0
            heading: qsTr("Covers")
            thumbW: Theme.px(160)
            thumbH: Theme.px(240)
            Keys.onDownPressed: backdropRow.forceActiveFocus()
        }
        ArtRow {
            id: backdropRow
            kind: 1
            heading: qsTr("Backdrops")
            thumbW: Theme.px(336)
            thumbH: Theme.px(189)
            Keys.onUpPressed: coverRow.forceActiveFocus()
        }
    }

    // Loading: the rows show placeholder tiles. Errors: below.
    EmptyState {
        anchors.centerIn: rows
        visible: !page.loaded && page.failed
        art: "image"
        error: true
        title: qsTr("No artwork to choose from")
        message: page.status
    }

    HintBar {
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: [{ btn: "A", text: qsTr("Use this") }, { btn: "X", text: qsTr("Use default") },
                { btn: "B", text: qsTr("Back") }]
    }

    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_PageUp: coverRow.forceActiveFocus(); break
        case Qt.Key_PageDown: backdropRow.forceActiveFocus(); break
        case Qt.Key_F2: page.resetDefault(); break
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace: if (!e.isAutoRepeat) app.back(); break
        default: return
        }
        e.accepted = true
    }
}
