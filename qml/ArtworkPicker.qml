import QtQuick

LibraryPage {
    id: page
    backKeys: false
    property string type: "movie"
    property int itemId: 0
    readonly property bool still: type === "still"
    readonly property Item firstRow: still ? backdropRow : coverRow
    property string title
    property var posters: []
    property var backdrops: []
    property string status: qsTr("Loading artwork…")
    property bool failed: false
    // From artworkOptionsReady: folderPoster, ownPoster, folder.
    property var files: ({})
    // A TMDB path, a file's path, "none", or "" (unknown).
    property string currentPoster: ""
    property string currentBackdrop: ""
    readonly property bool loaded: status === ""
    readonly property bool waiting: !loaded && !failed
    property bool custom: false
    readonly property alias defaultButton: defaultBtn
    readonly property bool coversFocused: coverRow.activeFocus
    // Runs only while a tile waits: it redraws the window every frame.
    property real shimmerPhase: 0
    property int shimmering: 0
    NumberAnimation on shimmerPhase {
        running: page.visible && !Theme.reduceMotion && page.shimmering > 0
        from: 0.001; to: 1; duration: Theme.dur.pulse; loops: Animation.Infinite
    }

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
            page.currentPoster = o.currentPoster || ""
            page.currentBackdrop = o.currentBackdrop || ""
            if (o.error) { page.status = o.error; page.failed = true; app.toast(qsTr("Couldn't load artwork. %1").arg(o.error)); return }
            page.posters = o.posters || []
            page.backdrops = o.backdrops || []
            page.status = ""
            Qt.callLater(page.focusCurrent)
            if (page.posters.length === 0 && page.backdrops.length > 0) backdropRow.forceActiveFocus()
        }
    }

    Connections {
        target: library
        function onArtworkReset() { library.artworkOptions(page.type, page.itemId) }
        function onArtworkImported(kind, error) {
            if (error) { app.toast(error); return }
            page.custom = true
            app.toast(kind === "poster" ? qsTr("Cover changed") : page.still ? qsTr("Still changed") : qsTr("Backdrop changed"))
            library.artworkOptions(page.type, page.itemId)
        }
    }

    function pickFile(kind) {
        app.openFolderPicker({ title: kind === 0 ? qsTr("Choose a cover") : still ? qsTr("Choose a still") : qsTr("Choose a backdrop"), hint: qsTr("Choose a picture"),
                               useText: "", fileIcon: "image", path: files.folder || "",
                               files: function(p) { return library.listImages(p) },
                               chosen: function(p) { library.importArtwork(page.type, page.itemId, kind === 0 ? "poster" : "fanart", p) } })
    }
    function choose(kind, it) {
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
        if (defaultBtn.activeFocus) firstRow.forceActiveFocus()
        custom = false
    }

    component ArtRow: FocusScope {
        id: rowRoot
        property int kind: 0
        property string heading
        property real thumbW
        property real thumbH
        readonly property var items: page.itemsFor(kind)
        readonly property int imageCount: items.length - 2
        readonly property real captionH: rowRoot.captionGap + 2 * lineProbe.height + Theme.px(1)
        readonly property real captionGap: Theme.pad(12) + Theme.px(8)
        width: parent ? parent.width : 0
        Label { id: lineProbe; role: "caption"; visible: false; text: "0" }
        height: label.height + Theme.px(14) + list.height

        function showInUse() {
            let i = 0
            for (let k = 0; k < items.length; ++k) if (page.inUse(kind, items[k])) i = k
            Theme.placeAt(list, i, thumbW, items.length, (list.width - thumbW) / 2)
        }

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
            height: rowRoot.thumbH + Theme.px(20) + rowRoot.captionH
            orientation: ListView.Horizontal
            spacing: Theme.gap(20)
            leftMargin: Theme.gutter
            rightMargin: Theme.gutter
            focus: true
            keyNavigationEnabled: true
            // The mouse never moves the row: a click on a tile half off screen made it jump.
            highlightRangeMode: keyInjector.mouseActive ? ListView.NoHighlightRange : ListView.ApplyRange
            highlightFollowsCurrentItem: !keyInjector.mouseActive
            preferredHighlightBegin: Theme.gutter
            preferredHighlightEnd: width - Theme.gutter
            travel: Theme.dur.cursorWide
                        flickableDirection: Flickable.HorizontalFlick
            cacheBuffer: Theme.px(800)
            model: page.waiting ? rowRoot.items.length + Math.ceil(width / (rowRoot.thumbW + spacing)) : rowRoot.items.length
            Keys.onRightPressed: (e) => { e.accepted = page.waiting && currentIndex >= rowRoot.items.length - 1 }

            delegate: Item {
                id: cell
                required property int index
                readonly property var item: rowRoot.items[index]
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
                    // The same number of pixels at any width.
                    transform: PixelScale { item: thumbFrame; lift: thumbMouse.pressed ? -Theme.px(4) : cell.focused ? Theme.px(8) : (thumbMouse.hovering) ? Theme.px(4) : 0 }
                    z: cell.focused ? 2 : 0

                    RoundedImage {
                        failedLook: false
                        id: thumbImage
                        anchors.fill: parent
                        visible: !!cell.item && !cell.isNone && !cell.isAdd
                        source: cell.local
                        sourceWidth: Theme.coverDecodeWidth(rowRoot.thumbW, 1)
                        asynchronous: true
                    }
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
                    Icon {
                        anchors.centerIn: parent
                        visible: thumbImage.visible && cell.local !== "" && thumbImage.status === Image.Error
                        name: "image"
                        size: Theme.px(32)
                        color: Theme.textDim
                    }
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
                    Rectangle {
                        anchors { fill: parent; margins: -Theme.px(3) }
                        radius: Theme.coverRadius + Theme.px(3)
                        color: "transparent"
                        border.width: Theme.px(3)
                        border.color: Theme.accent
                        visible: cell.used && !cell.focused
                    }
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
                        // Always bold: a weight change on focus would change the width.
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
