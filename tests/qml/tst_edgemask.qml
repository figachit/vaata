import QtQuick
import QtTest
import KinazalaUnderTest

// A list that overflows by a few pixels must not fade; one that really overflows must.
TestCase {
    id: tc
    name: "EdgeMask"
    width: 200
    height: 200
    visible: true
    when: windowShown

    Component {
        id: comp
        Item {
            property alias flick: f
            property alias mask: m
            width: 100; height: 100
            Flickable { id: f; anchors.fill: parent; contentHeight: 100; clip: true }
            EdgeMask { id: m; view: f; vertical: true; fade: 24; slack: 24 }
        }
    }

    function test_smallOverflowDoesNotFade() {
        const o = createTemporaryObject(comp, tc)
        o.flick.contentHeight = 112
        verify(!o.mask.hiddenEnd)
        verify(!o.mask.hiddenStart)
    }

    function test_realOverflowFadesAtTheEndThenTheStart() {
        const o = createTemporaryObject(comp, tc)
        o.flick.contentHeight = 400
        verify(o.mask.hiddenEnd)
        verify(!o.mask.hiddenStart)
        o.flick.contentY = 150
        verify(o.mask.hiddenStart && o.mask.hiddenEnd)
        o.flick.contentY = 300
        verify(o.mask.hiddenStart && !o.mask.hiddenEnd)
    }
}
