import QtQuick
import QtTest
import KinazalaUnderTest

// The Material 3 spring: settles on its target, overshoots only when under-damped, keeps its velocity, snaps when motion is reduced.
TestCase {
    id: tc
    name: "Spring"
    when: windowShown

    Component { id: comp; Spring { stiffness: 800; damping: 1 } }
    function cleanup() { Theme.reduceMotion = false }

    function test_startsAtTarget() { compare(createTemporaryObject(comp, tc, { target: 3 }).value, 3) }

    function test_settlesWithoutOvershootWhenCriticallyDamped() {
        const s = createTemporaryObject(comp, tc, { target: 0 })
        let peak = 0
        s.valueChanged.connect(function() { peak = Math.max(peak, s.value) })
        s.target = 1
        tryCompare(s, "running", false)
        compare(s.value, 1)
        verify(peak <= 1.0001, "overshot to " + peak)
    }

    function test_overshootsWhenUnderDamped() {
        const s = createTemporaryObject(comp, tc, { target: 0, damping: 0.4 })
        let peak = 0
        s.valueChanged.connect(function() { peak = Math.max(peak, s.value) })
        s.target = 1
        tryCompare(s, "running", false)
        verify(peak > 1.05, "peak " + peak)
        compare(s.value, 1)
    }

    function test_retargetKeepsVelocity() {
        const s = createTemporaryObject(comp, tc, { target: 0 })
        s.target = 1
        tryVerify(function() { return s.velocity > 0.5 })
        s.target = 2
        verify(s.velocity > 0.5)   // not restarted from rest
        tryCompare(s, "running", false)
        compare(s.value, 2)
    }

    function test_reducedMotionSnaps() {
        Theme.reduceMotion = true
        const s = createTemporaryObject(comp, tc, { target: 0 })
        s.target = 5
        compare(s.value, 5)
        verify(!s.running)
    }
}
