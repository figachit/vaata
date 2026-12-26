import QtQuick

// The same art at another size (w342, w780) is the same picture: the old one stays until the new one is ready. Test
// `shown`, not `status`.
Image {
    id: pic
    property real decodeWidth: -1
    property real decodeHeight: -1
    readonly property int askedWidth: decodeWidth > 0 ? Math.ceil(decodeWidth) : -1
    readonly property int askedHeight: decodeHeight > 0 ? Math.ceil(decodeHeight) : -1
    readonly property bool shown: status === Image.Ready || (status === Image.Loading && idOf(source) === shownSource)
    property string shownSource: ""
    function idOf(s) { return String(s).replace(/^(image:\/\/[^/]+\/.*?)\/(?:w\d+|original)\//, "$1/") }
    property bool counted: false
    property bool failedLook: true
    asynchronous: true
    // Bound to the source, so a new picture clears the old one first.
    retainWhileLoading: idOf(source) === shownSource
    sourceSize.width: askedWidth
    // -1 is another request to Qt's cache than no height, and ArtKeeper's copy would be missed.
    Binding on sourceSize.height { value: pic.askedHeight; when: pic.decodeHeight > 0 }
    onStatusChanged: {
        if (status === Image.Ready) shownSource = idOf(source)
        else if (status !== Image.Loading) shownSource = ""
        ArtKeeper.shown(pic, askedWidth, askedHeight)
    }
    Component.onDestruction: if (counted) ArtKeeper.pending -= 1
    Loader {
        objectName: "failedLook"
        anchors.fill: parent
        active: pic.failedLook && pic.status === Image.Error
        sourceComponent: PictureFailed { radius: Theme.radius }
    }
}
