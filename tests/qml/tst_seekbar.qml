import QtQuick
import QtTest
import AppUnderTest

// The seek bar for a screen reader: named, read in words, and moved by its increase and decrease actions.
TestCase {
    id: tc
    name: "SeekBar"
    width: 800
    height: 200
    visible: true
    when: windowShown

    Component {
        id: barComp
        SeekBar {
            overlay: QtObject {
                property var mpv: null
                property real seekPreview: -1
                property int chapterFocus: -1
                signal seekKey(int dir, bool autoRepeat, int step)
                signal seekRelease()
                function endPreview(committed) { }
                function activity() { }
            }
            bar: QtObject { property real dur: 7323; property real pos: 3723 }
            timesRow: Item { height: 20 }
        }
    }

    function test_readInWords() {
        const b = createTemporaryObject(barComp, tc)
        compare(b.Accessible.role, Accessible.Slider)
        compare(b.Accessible.name, "Seek")
        compare(b.Accessible.description, "1 hour, 2 minutes, 3 seconds of 2 hours, 2 minutes, 3 seconds")
    }

    function test_spokenTimeEdges() {
        compare(Theme.spokenTime(0), "0 seconds")
        compare(Theme.spokenTime(-5), "0 seconds")
        compare(Theme.spokenTime(NaN), "0 seconds")
        compare(Theme.spokenTime(1), "1 second")
        compare(Theme.spokenTime(60), "1 minute")
        compare(Theme.spokenTime(3600), "1 hour")
    }

    function test_stepsLikeTheKeys() {
        const b = createTemporaryObject(barComp, tc)
        const keys = createTemporaryObject(spyComp, tc, { target: b.overlay, signalName: "seekKey" })
        const rel = createTemporaryObject(spyComp, tc, { target: b.overlay, signalName: "seekRelease" })
        b.Accessible.increaseAction()
        compare(keys.count, 1)
        compare(Array.from(keys.signalArguments[0]), [1, false, 10])
        b.Accessible.decreaseAction()
        compare(Array.from(keys.signalArguments[1]), [-1, false, 10])
        compare(rel.count, 2)
    }
    Component { id: spyComp; SignalSpy { } }
}
