pragma ComponentBehavior: Bound
import QtQuick

FocusList {
    id: chapterList
    property var overlay
    property var bar
    property Item buttonsRow
    // Closed, the strip must lie wholly below the screen edge.
    y: Math.max(chapterList.buttonsRow.y + chapterList.buttonsRow.height + Theme.px(28), chapterList.bar.baseH)
    width: parent.width
    height: chapterList.bar.stripH - Theme.px(36)
    orientation: ListView.Horizontal
    spacing: Theme.pad(16)
    leftMargin: Theme.gutter
    rightMargin: Theme.gutter
    clip: false
    visible: chapterList.overlay.hasChapters
    model: chapterList.overlay.chaptersLoaded && chapterList.overlay.mpv ? chapterList.overlay.mpv.chapters : []
    onCountChanged: if (count > 0 && !activeFocus) {
        currentIndex = Math.max(0, Math.min(count - 1, chapterList.overlay.mpv ? chapterList.overlay.mpv.chapter : 0))
        positionViewAtIndex(currentIndex, ListView.Center)
    }
    // The list takes Left/Right itself, so tell the controls: they stay up.
    onCurrentIndexChanged: if (activeFocus) chapterList.overlay.activity()
    preferredHighlightBegin: Theme.gutter
    preferredHighlightEnd: width - Theme.gutter - Theme.px(220)
    travel: Theme.dur.cursorWide
    delegate: Item {
        id: chapterTile
        required property int index
        required property var modelData
        readonly property bool isCurrent: ListView.isCurrentItem && chapterList.activeFocus
        readonly property bool isPlaying: chapterList.overlay.mpv && chapterList.overlay.mpv.chapter === index
        readonly property real chapterEnd: chapterList.overlay.mpv ? (index + 1 < chapterList.count ? chapterList.model[index + 1].time : chapterList.overlay.mpv.duration) : 0
        readonly property real fraction: !isPlaying || chapterEnd <= modelData.time ? 0
            : Math.max(0, Math.min(1, (chapterList.overlay.mpv.position - modelData.time) / (chapterEnd - modelData.time)))
        property string thumb: ""
        readonly property var file: chapterList.overlay.fileAt(modelData.time + 0.5)   // mpv rounds a part's start
        readonly property real fileTime: Math.max(0, modelData.time - file.start)
        width: Theme.px(220)
        height: chapterList.height
        Component.onCompleted: thumb = library.chapterThumb(file.path, fileTime)
        Connections {
            target: library
            function onChapterThumbReady(path, seconds, url) {
                if (path === chapterTile.file.path && Math.abs(seconds - chapterTile.fileTime) < 0.5) chapterTile.thumb = url
            }
        }
        Rectangle {
            id: frame
            width: parent.width
            height: width * 9 / 16
            radius: Theme.radius
            color: Theme.surface
            transform: PixelScale { item: frame; lift: chapterTile.isCurrent ? Theme.px(7) : (tileMouse.hovering) ? Theme.px(3) : 0 }
            Picture {
                anchors.fill: parent
                source: chapterTile.thumb
                fillMode: Image.PreserveAspectCrop
                decodeWidth: width * Screen.devicePixelRatio
            }
            EdgeProgress {
                visible: chapterTile.isPlaying
                value: chapterTile.fraction
                cornerRadius: Theme.radius
            }
            FocusRing {
                cornerRadius: Theme.radius
                visible: chapterTile.isCurrent
            }
            TapArea {
                id: tileMouse
                anchors.fill: parent
                onClicked: { chapterList.currentIndex = chapterTile.index; chapterList.overlay.chapterSeek(chapterTile.modelData.time) }
            }
        }
        Column {
            anchors { top: frame.bottom; topMargin: Theme.pad(10); left: parent.left; right: parent.right }
            Label {
                role: "caption"
                width: parent.width
                text: chapterTile.modelData.title || qsTr("Chapter %1").arg(chapterTile.index + 1)
                color: chapterTile.isCurrent ? Theme.text : Theme.textDim
                elide: Text.ElideRight
            }
            Label {
                role: "caption"
                text: Theme.formatTime(chapterTile.modelData.time)
                color: Theme.textFaint
                font.features: { "tnum": 1 }
            }
        }
    }
}
