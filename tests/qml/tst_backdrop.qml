import QtQuick
import QtTest
import AppUnderTest

// The full-screen backdrop changes, with its fade and settle, only when what it shows changes.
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

    // The frame of the video, taken while the title's own backdrop is on screen, isn't drawn: no change.
    function test_aFrameTakenIsNoChange() {
        const card = { type: "movie", id: 5, title: "Metropolis", fanart: picture, poster: picture, framePending: true, frameItem: 5 }
        const b = make(card)
        const was = b.flip
        b.card = Object.assign({}, card, { framePending: false, frame: picture })
        b.swap()   // as after the timer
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
    // With no picture of its own, the frame is the backdrop: it comes in.
    function test_aFrameIsTheBackdropWhenThereIsNoOther() {
        const card = { type: "movie", id: 5, title: "Party", framePending: true, frameItem: 5 }
        const b = make(card)
        const was = b.flip
        b.card = Object.assign({}, card, { framePending: false, frame: picture })
        b.swap()
        compare(b.flip, !was)
    }
}
