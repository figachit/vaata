import QtQuick

// Every picture the app shows on screen is a Picture, so all of them load the same way, as in a browser:
// - decoded at whole pixels (decodeWidth, decodeHeight rounded up): a fraction would make the same picture a new decode;
// - a new size of the same picture keeps the old one on screen until the new one is ready (`shown` stays true). That
//   includes the app's art addressed at another size (.../w342/x.jpg becomes .../w780/x.jpg when the covers are asked
//   wider after a window resize): it is the same picture;
// - another picture isn't drawn until it has loaded (`shown` is false meanwhile: the owner shows its placeholder);
// - while it loads it counts toward the start-up wait (Main), and once shown it is held decoded (ArtKeeper).
// - when it won't load it shows PictureFailed, unless the owner draws its own failure (failedLook: false).
// Owners test `shown`, not `status === Image.Ready`. Copies decoded ahead and never shown are plain Images.
Image {
    id: pic
    property real decodeWidth: -1    // device pixels; -1: the file's own size
    property real decodeHeight: -1   // -1: in proportion to the width
    readonly property int askedWidth: decodeWidth > 0 ? Math.ceil(decodeWidth) : -1
    readonly property int askedHeight: decodeHeight > 0 ? Math.ceil(decodeHeight) : -1
    readonly property bool shown: status === Image.Ready || (status === Image.Loading && idOf(source) === shownSource)
    property string shownSource: ""
    // The picture's identity: its address without the size folder of image://art/... (w342, w500, original).
    function idOf(s) { return String(s).replace(/^(image:\/\/[^/]+\/.*?)\/(?:w\d+|original)\//, "$1/") }
    property bool counted: false
    property bool failedLook: true
    asynchronous: true
    // Only for a new size: bound to the source, so a new picture clears the old one before it starts loading.
    retainWhileLoading: idOf(source) === shownSource
    sourceSize.width: askedWidth
    // A height only when one is given: one set to -1 is another request to Qt's cache than none, and the held copy
    // (ArtKeeper) would not be found.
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
