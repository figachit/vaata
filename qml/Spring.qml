import QtQuick

// A real mass-spring-damper (mass 1) that follows `target`, as in Material 3's motion tokens: `value` is what to bind.
// Unlike a duration, it keeps its velocity when the target changes mid-flight, so a quick second press or a D-pad
// repeat bends the motion instead of restarting it. Reduce motion: `value` is the target at once.
QtObject {
    id: root
    property real target: 0
    property real value: 0
    property real stiffness: Theme.spatial.stiffness
    property real damping: Theme.spatial.damping     // ratio: 1 is no overshoot, below 1 overshoots
    property real epsilon: 0.001                     // closer than this to the target, and slower than this per second, it stops
    property real velocity: 0
    readonly property bool running: loop.running

    // Not a binding: it would jump to every new target.
    Component.onCompleted: value = target
    onTargetChanged: {
        if (Theme.reduceMotion) { value = target; velocity = 0 } else loop.running = true
    }

    property FrameAnimation loop: FrameAnimation {
        onTriggered: {
            // Fixed small steps keep a stiff spring stable on a slow frame.
            let left = Math.min(frameTime, 0.05)
            const c = 2 * root.damping * Math.sqrt(root.stiffness)
            let x = root.value, v = root.velocity
            while (left > 0) {
                const dt = Math.min(left, 1 / 240)
                v += (-root.stiffness * (x - root.target) - c * v) * dt
                x += v * dt
                left -= dt
            }
            if (Math.abs(x - root.target) < root.epsilon && Math.abs(v) < root.epsilon * 10) {
                root.value = root.target; root.velocity = 0; running = false
            } else { root.value = x; root.velocity = v }
        }
    }
}
