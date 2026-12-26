import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "ImmersiveBackdrop"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Component { id: backdropComp; ImmersiveBackdrop { width: 400; height: 300 } }
    readonly property string picture: Qt.resolvedUrl("goldens/button.png")

    function make(card) {
        const b = createTemporaryObject(backdropComp, tc, { card: card })
        verify(b)
        tryCompare(b, "animated", true)
        return b
    }

    function test_aFrameTakenIsNoChange() {
        const card = { type: "movie", id: 5, title: "Metropolis", fanart: picture, poster: picture, framePending: true, frameItem: 5 }
        const b = make(card)
        const was = b.flip
        b.card = Object.assign({}, card, { framePending: false, frame: picture })
        b.swap()
        compare(b.flip, was)
    }
    function test_anotherPictureIsAChange() {
        const card = { type: "movie", id: 5, title: "Metropolis", fanart: picture }
        const b = make(card)
        const was = b.flip
        b.card = Object.assign({}, card, { fanart: Qt.resolvedUrl("goldens/keycap.png") })
        b.swap()
        compare(b.flip, !was)
    }
    function test_aFrameIsTheBackdropWhenThereIsNoOther() {
        const card = { type: "movie", id: 5, title: "Party", framePending: true, frameItem: 5 }
        const b = make(card)
        const was = b.flip
        b.card = Object.assign({}, card, { framePending: false, frame: picture })
        b.swap()
        compare(b.flip, !was)
    }
}
