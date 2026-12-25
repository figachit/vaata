import QtQuick
import QtTest
import AppUnderTest

// Picture: every picture on screen loads the same way, as in a browser. A new size of the same picture keeps the old one
// until the new one is ready; another picture is not shown until it has loaded; sizes are whole pixels; a picture
// loading counts toward the start-up wait, and once shown it is held decoded.
TestCase {
    id: tc
    name: "Picture"
    width: 200
    height: 200
    visible: true
    when: windowShown

    readonly property url src: Qt.resolvedUrl("goldens/button.png")
    Item { id: holder }
    Component { id: picComp; Picture { width: 100; height: 150; fillMode: Image.PreserveAspectCrop } }
    Rectangle { id: bg; anchors.fill: parent; color: "black" }
    // The slow provider's pictures are dark cyan: is one drawn at the picture's middle?
    function drawn() { return grabImage(tc).pixel(50, 75) !== Qt.color("black") }
    function make(props) { return createTemporaryObject(picComp, tc, props) }
    function init() { ArtKeeper.holder = holder; ArtKeeper.budget = 256 * 1024 * 1024; ArtKeeper.clear(); ArtKeeper.pending = 0 }

    function test_newSizeKeepsThePicture() {
        const p = make({ source: "image://slow/resize", decodeWidth: 100 })
        tryCompare(p, "shown", true)
        p.decodeWidth = 120
        compare(p.status, Image.Loading)
        verify(p.shown)
        verify(drawn())   // still the old one, until the new size is ready
        tryCompare(p, "status", Image.Ready)
        compare(p.implicitWidth, 120)
    }
    // Covers are asked at another size after a window resize: the address changes in its size folder only, and it is the
    // same picture, so the old one stays until the new one is ready (no placeholder for a moment).
    function test_artAtAnotherSizeKeepsThePicture() {
        compare(tc.idOf("image://art/items/5/poster/w342/a.jpg"), tc.idOf("image://art/items/5/poster/w780/a.jpg"))
        verify(tc.idOf("image://art/items/5/poster/w342/a.jpg") !== tc.idOf("image://art/items/6/poster/w342/a.jpg"))
        verify(tc.idOf("image://art/items/5/poster/w342/a.jpg") !== tc.idOf("image://art/items/5/poster/w342/b.jpg"))
        const p = make({ source: "image://slow/items/5/poster/w342/a.jpg", decodeWidth: 100 })
        tryCompare(p, "shown", true)
        p.source = "image://slow/items/5/poster/w780/a.jpg"
        compare(p.status, Image.Loading)
        verify(p.shown)
        verify(drawn())
        tryCompare(p, "status", Image.Ready)
    }
    function idOf(s) { return make({}).idOf(s) }
    function test_anotherPictureWaits() {
        const p = make({ source: "image://slow/one", decodeWidth: 100 })
        tryCompare(p, "shown", true)
        verify(drawn())
        p.source = "image://slow/two"
        verify(!p.shown)
        verify(!drawn())   // the old picture is not drawn in its place
        tryCompare(p, "shown", true)
    }
    function test_wholePixels() {
        const p = make({ source: "image://slow/whole", decodeWidth: 172.5 })
        compare(p.sourceSize.width, 173)
        tryCompare(p, "shown", true)
        verify(ArtKeeper.has("image://slow/whole", 173, -1, Image.PreserveAspectCrop))
    }
    function test_givenHeight() {
        const p = make({ source: "image://slow/both", decodeWidth: 480.4, decodeHeight: 120 })
        compare(p.sourceSize.width, 481)
        compare(p.sourceSize.height, 120)
        tryCompare(p, "shown", true)
        verify(ArtKeeper.has("image://slow/both", 481, 120, Image.PreserveAspectCrop))
    }
    function test_countsWhileLoading() {
        const p = make({ source: "image://slow/count", decodeWidth: 90 })
        compare(ArtKeeper.pending, 1)
        tryCompare(ArtKeeper, "pending", 0)
        const q = make({ source: "image://slow/gone", decodeWidth: 90 })
        compare(ArtKeeper.pending, 1)
        q.destroy()
        wait(0)
        compare(ArtKeeper.pending, 0)
    }
    // Held by the keeper (as a width only), the same picture shows in its first frame after Qt's own cache let it go.
    function test_heldShowsAtOnce() {
        const p = make({ source: tc.src, decodeWidth: 300 })
        tryCompare(p, "shown", true)
        p.destroy()
        for (let w = 1200; w < 1240; ++w) {
            const o = make({ source: tc.src, decodeWidth: w, fillMode: Image.Stretch })
            tryCompare(o, "status", Image.Ready)
            o.destroy()
        }
        ArtKeeper.clear()   // only the one below is held
        ArtKeeper.keep(tc.src, 300, -1, Image.PreserveAspectCrop)
        wait(50)
        const again = picComp.createObject(tc, { source: tc.src, decodeWidth: 300 })
        const ready = again.status === Image.Ready
        again.destroy()
        verify(ready)
    }

    // A picture that won't load shows the default look (a box with a picture icon), unless its owner draws its own.
    Component { id: roundComp; RoundedImage { width: 100; height: 150 } }
    function failedLook(item) { const l = findChild(item, "failedLook"); return !!l && !!l.item && l.item.visible }
    function test_failedLook() {
        ignoreWarning(/Cannot open: file:\/\/\/nonexistent/)
        const p = make({ source: "file:///nonexistent/picture.png" })
        tryCompare(p, "status", Image.Error)
        verify(failedLook(p))
        p.failedLook = false
        verify(!failedLook(p))
        ignoreWarning(/Cannot open: file:\/\/\/nonexistent/)
        const r = createTemporaryObject(roundComp, tc, { source: "file:///nonexistent/picture.png" })
        tryCompare(r, "status", Image.Error)
        verify(failedLook(r))
        const ok = make({ source: "image://slow/fine" })
        tryCompare(ok, "shown", true)
        verify(!failedLook(ok))
    }
}
