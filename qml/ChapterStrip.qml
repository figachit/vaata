import QtQuick
import QtQuick.Window

// The chapter row under the player's controls: a frame from the start of
// each chapter (taken in the background), the playing one marked. A (or a
// click) jumps to a chapter.
ListView {
    id: chapterList
    property var overlay        // the Osd
    property var bar             // its bottom block: stripH
    property Item buttonsRow     // the row above: the strip sits under it
    y: chapterList.buttonsRow.y + chapterList.buttonsRow.height + Theme.px(28)
    width: parent.width
    height: chapterList.bar.stripH - Theme.px(36)
    orientation: ListView.Horizontal
    spacing: Theme.pad(16)
    leftMargin: Theme.gutter
    rightMargin: Theme.gutter
    clip: false
    visible: chapterList.overlay.hasChapters
    model: chapterList.overlay.chaptersLoaded && chapterList.overlay.mpv ? chapterList.overlay.mpv.chapters : []
    // New chapters (first peek with the wheel, next episode): start at the playing one.
    onCountChanged: if (count > 0 && !activeFocus) {
        currentIndex = Math.max(0, Math.min(count - 1, chapterList.overlay.mpv ? chapterList.overlay.mpv.chapter : 0))
        positionViewAtIndex(currentIndex, ListView.Center)
    }
    // The list moves itself on ◀▶, so the controls never hear those keys: moving from tile to tile is activity, and keeps
    // them up. They go away after a rest, as everywhere else.
    onCurrentIndexChanged: if (activeFocus) chapterList.overlay.activity()
    highlightRangeMode: ListView.ApplyRange
    preferredHighlightBegin: Theme.gutter
    preferredHighlightEnd: width - Theme.gutter - Theme.px(220)
    highlightMoveDuration: 200
    delegate: Item {
        id: chapterTile
        required property int index
        required property var modelData
        readonly property bool isCurrent: ListView.isCurrentItem && chapterList.activeFocus
        readonly property bool isPlaying: chapterList.overlay.mpv && chapterList.overlay.mpv.chapter === index
        property string thumb: ""
        width: Theme.px(220)
        height: chapterList.height
        Component.onCompleted: thumb = library.chapterThumb(chapterList.overlay.videoPath, modelData.time)
        Connections {
            target: library
            function onChapterThumbReady(path, seconds, url) {
                if (path === chapterList.overlay.videoPath && Math.abs(seconds - chapterTile.modelData.time) < 0.5) chapterTile.thumb = url
            }
        }
        Rectangle {
            id: frame
            width: parent.width
            height: width * 9 / 16
            radius: Theme.radius
            color: Theme.surface
            transform: PixelScale { item: frame; lift: chapterTile.isCurrent ? Theme.px(7) : (tileMouse.containsMouse && app.hoverAt(tileMouse)) ? Theme.px(3) : 0 }
            Image {
                anchors.fill: parent
                source: chapterTile.thumb
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: width * Screen.devicePixelRatio // not the full video frame
            }
            Badge {
                kind: "current"
                text: qsTr("Now")
                shown: chapterTile.isPlaying
                anchors { top: parent.top; right: parent.right; margins: Theme.pad(6) }
            }
            Rectangle {
                anchors { fill: parent; margins: -Theme.px(3) }
                radius: Theme.radius + Theme.px(3)
                color: "transparent"
                border.width: Theme.px(3)
                border.color: Theme.text
                visible: chapterTile.isCurrent
            }
            MouseArea {
                id: tileMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { chapterList.currentIndex = chapterTile.index; chapterList.overlay.chapterSeek(chapterTile.modelData.time) }
            }
        }
        Column {
            anchors { top: frame.bottom; topMargin: Theme.pad(10); left: parent.left; right: parent.right }
            Text {
                width: parent.width
                text: chapterTile.modelData.title || qsTr("Chapter %1").arg(chapterTile.index + 1)
                color: chapterTile.isCurrent ? Theme.text : Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                elide: Text.ElideRight
            }
            Text {
                text: Theme.formatTime(chapterTile.modelData.time)
                color: Theme.textFaint
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                font.features: { "tnum": 1 }
            }
        }
    }
}
