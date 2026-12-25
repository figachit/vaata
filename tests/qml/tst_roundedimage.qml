import QtQuick
import QtTest
import AppUnderTest

// RoundedImage: the picture fills the item, cropped like PreserveAspectCrop, with its corners cut.
TestCase {
    id: tc
    name: "RoundedImage"
    when: windowShown
    visible: true
    width: 200; height: 200

    // Black behind; the picture is a red middle between blue sides (or blue above and below when `tall`).
    function picture(w, h, tall) {
        const mid = tall ? "x='0' y='" + h / 4 + "' width='" + w + "' height='" + h / 2 + "'"
                         : "x='" + w / 4 + "' y='0' width='" + w / 2 + "' height='" + h + "'"
        return "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='" + w + "' height='" + h + "'><rect width='" + w
             + "' height='" + h + "' fill='blue'/><rect " + mid + " fill='red'/></svg>"
    }
    Component {
        id: comp
        Rectangle {
            property alias image: img
            width: 100; height: 100; color: "black"
            RoundedImage { id: img; anchors.fill: parent; radius: 20; asynchronous: false }
        }
    }

    function test_cropsAndRounds_data() {
        return [{ tag: "wide", w: 200, h: 100, tall: false }, { tag: "tall", w: 100, h: 200, tall: true }]
    }
    function test_cropsAndRounds(d) {
        if (GraphicsInfo.api === GraphicsInfo.Software) skip("the software renderer has no shaders")
        const box = createTemporaryObject(comp, tc)
        box.image.source = picture(d.w, d.h, d.tall)
        tryCompare(box.image, "status", Image.Ready)
        const shot = grabImage(box)
        compare(shot.pixel(50, 50), "#ff0000")
        // The blue sides are cropped away: red up to the edges.
        for (const at of [[3, 50], [96, 50], [50, 3], [50, 96]]) compare(shot.pixel(at[0], at[1]), "#ff0000", at.join())
        for (const at of [[1, 1], [98, 1], [1, 98], [98, 98]]) compare(shot.pixel(at[0], at[1]), "#000000", at.join())
    }
}
