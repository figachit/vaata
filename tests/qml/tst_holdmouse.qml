import QtQuick
import QtTest
import KinazalaUnderTest

// A long press that opens a dialog (a poster, a season tab): letting go afterwards neither clicks what was held nor
// presses the dialog's button that appeared under the pointer.
TestCase {
    id: tc
    name: "HoldMouse"
    width: 600
    height: 400
    visible: true
    when: windowShown

    property int clicks: 0
    Rectangle {
        id: tab
        x: 250; y: 180; width: 100; height: 40
        HoldMouseArea { anchors.fill: parent; onClicked: tc.clicks++; onHeld: dialog.shown = true }
    }
    Modal {
        id: dialog
        cardWidth: 300
        cardHeight: 200
        Button { id: choice; x: 100; y: 80; width: 100; height: 40; text: "Mark season watched" }
    }
    SignalSpy { id: chosen; target: choice; signalName: "activated" }

    function test_releaseAfterHoldDoesNothing() {
        mousePress(tab, 50, 20)
        tryVerify(function() { return dialog.opened }, 3000)
        mouseRelease(tc, 300, 200)
        wait(50)
        compare(clicks, 0)
        compare(chosen.count, 0)
        verify(dialog.shown)
    }
}
