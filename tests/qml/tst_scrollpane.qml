import QtQuick
import QtTest
import KinazalaUnderTest

// ScrollPane: content taller than its box, scrolled a step at a time by the keys, stopping at the ends.
TestCase {
    id: tc
    name: "ScrollPane"
    width: 200
    height: 200
    visible: true
    when: windowShown

    Component { id: paneComp; ScrollPane { width: 100; height: 100; step: 40; contentHeight: 190 } }
    function cleanup() { Theme.reduceMotion = false }

    function test_stepsAndStops() {
        Theme.reduceMotion = true   // no glide: read the result at once
        const p = createTemporaryObject(paneComp, tc)
        verify(!p.scrollBy(-1))      // at the top already: nothing to do, the key can go on
        verify(p.scrollBy(1))
        compare(p.contentY, 40)
        verify(p.scrollBy(1))
        verify(p.scrollBy(1))
        compare(p.contentY, 90)      // the end, not past it
        verify(!p.scrollBy(1))
    }
    function test_glides() {
        const p = createTemporaryObject(paneComp, tc)
        p.scrollBy(1)
        verify(p.contentY < 40)
        tryCompare(p, "contentY", 40)
    }
    function test_jumpsAtOnce() {
        const p = createTemporaryObject(paneComp, tc)
        p.toEnd()
        compare(p.contentY, 90)
        p.toTop()
        compare(p.contentY, 0)
    }
}
