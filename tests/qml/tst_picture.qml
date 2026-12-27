import QtQuick
import QtTest
import AppUnderTest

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
    // The slow provider's pictures are dark cyan.
    function drawn() { return grabImage(tc).pixel(50, 75) !== Qt.color("black") }
    function make(props) { return createTemporaryObject(picComp, tc, props) }
    function init() { ArtKeeper.holder = holder; ArtKeeper.budget = 256 * 1024 * 1024; ArtKeeper.clear(); ArtKeeper.pending = 0 }

    function test_newSizeKeepsThePicture() {
        const p = make({ source: "image://slow/resize", decodeWidth: 100 })
        tryCompare(p, "shown", true)
        p.decodeWidth = 120
        compare(p.status, Image.Loading)
        verify(p.shown)
        verify(drawn())
        tryCompare(p, "status", Image.Ready)
        compare(p.implicitWidth, 120)
    }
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
        verify(!drawn())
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
    function test_heldShowsAtOnce() {
        const p = make({ source: tc.src, decodeWidth: 300 })
        tryCompare(p, "shown", true)
        p.destroy()
        for (let w = 1200; w < 1240; ++w) {
            const o = make({ source: tc.src, decodeWidth: w, fillMode: Image.Stretch })
            tryCompare(o, "status", Image.Ready)
            o.destroy()
        }
        ArtKeeper.clear()
        ArtKeeper.keep(tc.src, 300, -1, Image.PreserveAspectCrop)
        wait(50)
        const again = picComp.createObject(tc, { source: tc.src, decodeWidth: 300 })
        const ready = again.status === Image.Ready
        again.destroy()
        verify(ready)
    }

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
