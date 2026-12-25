import QtQuick

// An image with slightly rounded corners (covers, episode stills, artwork
// thumbnails). Qt Quick clips only to rectangles, so a shader cuts the corners
// (rounded.frag); it is drawn only once the picture has loaded.
Item {
    id: root
    property alias source: img.source
    property alias asynchronous: img.asynchronous
    property alias cache: img.cache
    property real sourceWidth: 0
    // Ready while a new size of the same picture decodes (Picture keeps the old one meanwhile): no placeholder for that.
    readonly property int status: img.shown ? Image.Ready : img.status
    property real radius: Theme.coverRadius
    property bool failedLook: true   // PictureFailed when it won't load; off when the owner draws its own

    Picture {
        id: img
        anchors.fill: parent
        visible: false
        decodeWidth: root.sourceWidth > 0 ? root.sourceWidth : -1
        failedLook: false   // drawn below, with this item's corners (this one isn't drawn itself)
        fillMode: Image.PreserveAspectCrop
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.status === Image.Ready
        property Item source: img
        property real radius: root.radius
        property size size: Qt.size(width, height)
        // PreserveAspectCrop by hand: the shader reads the whole picture, not what the hidden item would draw.
        readonly property real wider: img.implicitWidth * height / Math.max(1, img.implicitHeight * width)
        property size crop: Qt.size(Math.min(1, 1 / wider), Math.min(1, wider))
        fragmentShader: "qrc:/shaders/rounded.frag.qsb"
    }
    Loader {
        objectName: "failedLook"
        anchors.fill: parent
        active: root.failedLook && img.status === Image.Error
        sourceComponent: PictureFailed { radius: root.radius }
    }
}
