import QtQuick
import QtTest
import KinazalaUnderTest

// Fade: the app's fade of opacity. It takes its time, and it stays with Reduce motion (it moves nothing).
TestCase {
    id: tc
    name: "Fade"
    width: 100
    height: 100
    visible: true
    when: windowShown

    Component { id: boxComp; Rectangle { width: 10; height: 10; Fade on opacity { duration: 400 } } }
    function cleanup() { Theme.reduceMotion = false }
    function halfway() {
        const b = createTemporaryObject(boxComp, tc)
        b.opacity = 0
        wait(100)
        return b.opacity > 0 && b.opacity < 1
    }
    function test_fades() { verify(halfway()) }
    function test_staysWithReduceMotion() {
        Theme.reduceMotion = true
        verify(halfway())
    }
}
