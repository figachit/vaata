import QtQuick

// Choose a poster or backdrop among the ones TMDB has for a title.
//   ◀▶▲▼ move, A (or a click) uses the image, X goes back to the default,
//   LB/RB (or ▲ to the tabs) switch between Posters and Backdrops.
FocusScope {
    id: page
    property string type: "movie"
    property int itemId: 0
    property string title
    property int tab: 0                 // 0 posters, 1 backdrops
    property var posters: []
    property var backdrops: []
    property string status: qsTr("Loading artwork…")
    // In use: a TMDB path, "none", or "" (unknown, e.g. a local poster.jpg).
    property string currentPoster: ""
    property string currentBackdrop: ""
    readonly property string current: tab === 0 ? currentPoster : currentBackdrop
    // A "None" tile first, then TMDB's images.
    readonly property var items: status !== "" && posters.length + backdrops.length === 0 ? []
                                 : [{ path: "", none: true }].concat(tab === 0 ? posters : backdrops)
    function inUse(it) { return !!it && (it.none ? current === "none" : it.path === current) }
    function focusCurrent() {
        var i = 0
        for (var k = 0; k < items.length; ++k) if (inUse(items[k])) i = k
        grid.currentIndex = i
        grid.positionViewAtIndex(i, GridView.Contain)
    }

    Component.onCompleted: {
        library.artworkOptions(type, itemId)
        grid.forceActiveFocus()
    }
    Connections {
        target: library
        function onArtworkOptionsReady(o) {
            if (o.error) { page.status = o.error; return }
            page.posters = o.posters || []
            page.backdrops = o.backdrops || []
            page.currentPoster = o.currentPoster || ""
            page.currentBackdrop = o.currentBackdrop || ""
            page.status = ""
            Qt.callLater(page.focusCurrent)
        }
    }

    function setTab(t) {
        if (t < 0 || t > 1 || t === tab) return
        tab = t
        Qt.callLater(focusCurrent)
    }
    function choose(i) {
        var it = items[i]
        if (!it) return
        library.setArtwork(type, itemId, tab === 0 ? "poster" : "fanart", it.path)
        if (tab === 0) currentPoster = it.none ? "none" : it.path
        else currentBackdrop = it.none ? "none" : it.path
        app.toast(it.none ? (tab === 0 ? qsTr("Poster removed") : qsTr("Backdrop removed"))
                          : (tab === 0 ? qsTr("Poster changed") : qsTr("Backdrop changed")))
    }
    function resetDefault() {
        library.resetArtwork(type, itemId)
        app.toast(qsTr("Artwork reset to the default"))
        currentPoster = ""
        currentBackdrop = ""
        library.artworkOptions(type, itemId)   // refresh the "in use" marks
    }

    Text {
        id: heading
        x: Theme.gutter
        y: Theme.px(32)
        width: parent.width - Theme.gutter * 2
        text: qsTr("Artwork · %1").arg(page.title)
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontHero * 0.8
        font.weight: Font.Bold
        elide: Text.ElideRight
    }

    FocusScope {
        id: tabBar
        anchors { left: heading.left; top: heading.bottom; topMargin: Theme.px(14) }
        width: tabRow.width
        height: tabRow.height
        Row {
            id: tabRow
            spacing: Theme.px(8)
            ButtonGlyph { visible: app.hintsShown && !keyInjector.mouseActive; btn: "LB"; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: [qsTr("Posters (%1)").arg(page.posters.length), qsTr("Backdrops (%1)").arg(page.backdrops.length)]
                Rectangle {
                    readonly property bool sel: index === page.tab
                    height: Theme.px(38)
                    width: tabText.implicitWidth + Theme.px(32)
                    radius: height / 2
                    color: sel && tabBar.activeFocus ? Theme.text : sel ? Qt.rgba(1, 1, 1, 0.18) : tabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                    Text {
                        id: tabText
                        anchors.centerIn: parent
                        text: modelData
                        color: parent.sel && tabBar.activeFocus ? Theme.bg : parent.sel ? Theme.text : Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }
                    MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.setTab(index) }
                }
            }
            ButtonGlyph { visible: app.hintsShown && !keyInjector.mouseActive; btn: "RB"; anchors.verticalCenter: parent.verticalCenter }
        }
        Keys.onLeftPressed: page.setTab(page.tab - 1)
        Keys.onRightPressed: page.setTab(page.tab + 1)
        Keys.onDownPressed: grid.forceActiveFocus()
        Keys.onReturnPressed: grid.forceActiveFocus()
    }

    GridView {
        id: grid
        readonly property real thumbW: page.tab === 0 ? Theme.px(150) : Theme.px(300)
        readonly property real thumbH: page.tab === 0 ? Theme.px(225) : Theme.px(169)
        anchors { top: tabBar.bottom; topMargin: Theme.px(20); bottom: hints.top; bottomMargin: Theme.px(8); horizontalCenter: parent.horizontalCenter }
        cellWidth: thumbW + Theme.px(24)
        cellHeight: thumbH + Theme.px(24)
        // Whole columns, centred (see Home.qml).
        width: Math.max(1, Math.floor((parent.width - Theme.gutter * 2) / cellWidth)) * cellWidth
        clip: true
        focus: true
        keyNavigationEnabled: true
        // Down into a shorter last row lands on its last item instead of doing nothing.
        Keys.onDownPressed: {
            var cols = Math.max(1, Math.floor(width / cellWidth))
            if (currentIndex + cols < count) moveCurrentIndexDown()
            else if (Math.floor(currentIndex / cols) < Math.floor((count - 1) / cols)) currentIndex = count - 1
        }
        flickableDirection: Flickable.VerticalFlick
        highlightRangeMode: GridView.ApplyRange
        preferredHighlightBegin: Theme.px(10)
        preferredHighlightEnd: height - Theme.px(10)
        model: page.items.length
        delegate: Item {
            id: cell
            required property int index
            readonly property bool isCurrent: GridView.isCurrentItem
            width: grid.cellWidth
            height: grid.cellHeight
            Rectangle {
                anchors.centerIn: parent
                width: grid.thumbW
                height: grid.thumbH
                radius: Theme.radius
                color: Theme.surface
                scale: cell.isCurrent && grid.activeFocus ? 1.06 : thumbMouse.containsMouse ? 1.03 : 1
                Behavior on scale { NumberAnimation { duration: Theme.move(Theme.anim) } }
                readonly property var item: page.items[cell.index]
                Image {
                    anchors.fill: parent
                    visible: !!parent.item && !parent.item.none
                    source: parent.item && !parent.item.none ? parent.item.thumb : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                // "None": no poster/backdrop (the title card / aurora is shown).
                Column {
                    visible: !!parent.item && parent.item.none === true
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
                // The image in use: accent outline and a badge.
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: "transparent"
                    border.width: Theme.px(3)
                    border.color: Theme.accent
                    visible: page.inUse(parent.item) && !(cell.isCurrent && grid.activeFocus)
                }
                Rectangle {
                    visible: page.inUse(parent.item)
                    anchors { left: parent.left; top: parent.top; margins: Theme.px(8) }
                    width: inUseText.implicitWidth + Theme.px(14); height: Theme.px(22); radius: height / 2
                    color: Theme.accent
                    Text { id: inUseText; anchors.centerIn: parent; text: qsTr("In use"); color: Theme.accentText; font.family: Theme.font; font.pixelSize: Theme.px(12); font.bold: true }
                }
                // Full size of the image on TMDB, e.g. 3840 × 2160.
                Rectangle {
                    visible: !!parent.item && parent.item.width > 0
                    anchors { right: parent.right; bottom: parent.bottom; margins: Theme.px(6) }
                    width: sizeText.implicitWidth + Theme.px(12); height: Theme.px(20); radius: Theme.px(4)
                    color: "#b0000000"
                    Text {
                        id: sizeText
                        anchors.centerIn: parent
                        text: parent.parent.item ? parent.parent.item.width + " × " + parent.parent.item.height : ""
                        color: "white"
                        font.family: Theme.font
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.DemiBold
                    }
                }
                Rectangle {
                    anchors { fill: parent; margins: -Theme.px(3) }
                    radius: Theme.radius + Theme.px(3)
                    color: "transparent"
                    border.width: Theme.px(3)
                    border.color: Theme.text
                    visible: cell.isCurrent && grid.activeFocus
                }
                MouseArea {
                    id: thumbMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { grid.currentIndex = cell.index; grid.forceActiveFocus(); page.choose(cell.index) }
                }
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) page.choose(currentIndex) }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) page.choose(currentIndex) }
        Keys.onUpPressed: { if (currentIndex < Math.floor(width / cellWidth)) tabBar.forceActiveFocus(); else moveCurrentIndexUp() }
    }

    Text {
        anchors.centerIn: grid
        visible: page.status !== "" || grid.count === 0
        text: page.status !== "" ? page.status : qsTr("TMDB has no images of this kind for this title.")
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: [{ btn: "A", text: qsTr("Use this") }, { btn: "X", text: qsTr("Use default") },
                { btn: "B", text: qsTr("Back") }]
    }

    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_PageUp: page.setTab(0); break
        case Qt.Key_PageDown: page.setTab(1); break
        case Qt.Key_F2: page.resetDefault(); break
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace: app.back(); break
        default: return
        }
        e.accepted = true
    }
}
