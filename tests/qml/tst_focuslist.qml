import QtQuick
import QtTest
import KinazalaUnderTest

// FocusList: the view follows the focused item, gliding with motion on, at once with Reduce motion, and at once when
// told to jump; the setting is followed live, also after a jump.
TestCase {
    id: tc
    name: "FocusList"
    width: 200
    height: 200
    visible: true
    when: windowShown

    Component {
        id: listComp
        FocusList {
            width: 100; height: 100
            travel: 300
            preferredHighlightBegin: 0; preferredHighlightEnd: 20
            model: 50
            delegate: Rectangle { width: 100; height: 20 }
        }
    }
    function cleanup() { Theme.reduceMotion = false }

    function test_glides() {
        const l = createTemporaryObject(listComp, tc)
        compare(l.highlightMoveDuration, 300)
        l.currentIndex = 20
        wait(50)
        verify(l.contentY > 0 && l.contentY < 400)
    }
    function test_cutWithReduceMotion() {
        const l = createTemporaryObject(listComp, tc)
        Theme.reduceMotion = true
        compare(l.highlightMoveDuration, 0)
    }
    function test_jumpKeepsTheRule() {
        const l = createTemporaryObject(listComp, tc)
        Theme.placeAt(l, 10, 100, 50, 0)
        compare(l.highlightMoveDuration, 300)
        Theme.reduceMotion = true
        compare(l.highlightMoveDuration, 0)   // still bound to the setting after the jump
    }
}
