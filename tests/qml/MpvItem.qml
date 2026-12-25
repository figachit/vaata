import QtQuick

// Stands in for the C++ player (src/player/MpvItem.h) under the cards that lie over the video.
Item {
    property real position: 0
    property bool paused: false
    property real duration: 0
    property var chapters: []
    property int chapter: -1
    property int seeks: 0
    function seek(t, exact) { position = t; ++seeks }
}
