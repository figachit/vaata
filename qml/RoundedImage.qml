import QtQuick

// Qt Quick clips only to rectangles, so a shader cuts the corners.
Item {
    id: root
    property alias source: img.source
    property alias asynchronous: img.asynchronous
    property alias cache: img.cache
    property real sourceWidth: 0
    readonly property int status: img.shown ? Image.Ready : img.status
    property real radius: Theme.coverRadius
    property bool failedLook: true

    Picture {
        id: img
        anchors.fill: parent
        visible: false
        decodeWidth: root.sourceWidth > 0 ? root.sourceWidth : -1
        failedLook: false
        fillMode: Image.PreserveAspectCrop
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.status === Image.Ready
        property Item source: img
        property real radius: root.radius
        property size size: Qt.size(width, height)
        // By hand: the shader reads the whole picture, not the crop.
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
