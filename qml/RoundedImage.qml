import QtQuick
import QtQuick.Effects

// An image with slightly rounded corners (covers, episode stills, artwork
// thumbnails). Qt Quick clips only to rectangles, so the corners come from a
// mask; the effect is drawn only once the picture has loaded.
Item {
    id: root
    property alias source: img.source
    property alias fillMode: img.fillMode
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
    // The mask is shared with every image of this size and radius
    // (MaskPool), not drawn again for each one.
    property Item mask: null
    property string maskKey: ""
    function updateMask() {
        if (width < 1 || height < 1) return
        const key = MaskPool.keyFor(width, height, radius)
        if (key === maskKey) return
        const old = maskKey
        mask = MaskPool.acquire(key, width, height, radius)
        maskKey = mask ? key : ""
        if (old !== "") MaskPool.release(old)
    }
    onWidthChanged: updateMask()
    onHeightChanged: updateMask()
    onRadiusChanged: updateMask()
    // (Main sets the pool's holder once the window is built: images made
    // before that pick their mask up then.)
    Connections { target: MaskPool; function onHolderChanged() { root.updateMask() } }
    Component.onCompleted: updateMask()
    Component.onDestruction: if (maskKey !== "") MaskPool.release(maskKey)

    MultiEffect {
        anchors.fill: parent
        visible: root.status === Image.Ready && root.mask !== null
        source: img
        maskEnabled: true
        maskSource: root.mask
        // A one-pixel soft edge, so the corners aren't jagged.
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
    Loader {
        objectName: "failedLook"
        anchors.fill: parent
        active: root.failedLook && img.status === Image.Error
        sourceComponent: PictureFailed { radius: root.radius }
    }
}
