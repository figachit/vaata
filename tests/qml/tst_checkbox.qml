import QtQuick
import QtTest
import KinazalaUnderTest

// Checkbox: A, Enter, Space (once, on release) and a click say `toggled`; it never flips itself (the owner binds
// `checked`); disabled ignores everything; a screen reader hears a check box and its state.
TestCase {
    id: tc
    name: "Checkbox"
    width: 500
    height: 200
    visible: true
    when: windowShown

    Component { id: boxComp; Checkbox { width: 400; label: "Movies"; detail: "/mnt/data/Movies" } }
    Component { id: spyComp; SignalSpy {} }
    Item { id: other; x: 450; y: 150; width: 20; height: 20; activeFocusOnTab: true }

    property var box: null
    property var toggles: null
    function make(props) {
        box = createTemporaryObject(boxComp, tc, props || {})
        toggles = createTemporaryObject(spyComp, tc, { target: box, signalName: "toggled" })
        box.forceActiveFocus()
        return box
    }
    function init() { keyInjector.mouseActive = false; app.hoverAll = true }

    function test_returnAndEnterToggleOnPress() {
        make()
        keyPress(Qt.Key_Return)
        compare(toggles.count, 1)
        keyRelease(Qt.Key_Return)
        keyClick(Qt.Key_Enter)
        compare(toggles.count, 2)
    }
    function test_aHeldReturnTogglesOnce() {
        make()
        box.keyDown({ key: Qt.Key_Return, isAutoRepeat: false, accepted: false })
        box.keyDown({ key: Qt.Key_Return, isAutoRepeat: true, accepted: false })
        box.keyDown({ key: Qt.Key_Return, isAutoRepeat: true, accepted: false })
        compare(toggles.count, 1)
    }
    function test_spaceTogglesOnceOnRelease() {
        make()
        keyPress(Qt.Key_Space)
        compare(toggles.count, 0, "not on press")
        keyRelease(Qt.Key_Space)
        compare(toggles.count, 1)
    }
    // A held Space comes as release and press pairs marked as repeats: still one toggle.
    function test_aHeldSpaceTogglesOnce() {
        make()
        keySender.send(Qt.Key_Space, true, false)
        for (let i = 0; i < 3; ++i) {
            keySender.send(Qt.Key_Space, false, true)
            keySender.send(Qt.Key_Space, true, true)
        }
        keySender.send(Qt.Key_Space, false, false)
        compare(toggles.count, 1)
    }
    function test_aClickToggles() {
        make()
        other.forceActiveFocus()
        mouseClick(box)
        compare(toggles.count, 1)
        verify(box.activeFocus, "a click focuses it, so the controller goes on from there")
    }
    function test_itDoesNotFlipItself() {
        make({ checked: false })
        keyClick(Qt.Key_Return)
        compare(box.checked, false)
        box.checked = true
        compare(box.look, "focus")
    }
    function test_disabledIgnoresEverything() {
        make({ enabled: false })
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        mouseClick(box)
        compare(toggles.count, 0)
        compare(box.look, "disabled")
    }
    function test_aScreenReaderHearsACheckBox() {
        make({ checked: true })
        compare(box.Accessible.role, Accessible.CheckBox)
        compare(box.Accessible.name, "Movies")
        verify(box.Accessible.checked)
    }
    function test_everyStateDrawsDifferently() {
        const seen = []
        for (const st of ["rest", "hover", "clickFocus", "focus", "pressed", "disabled"]) {
            const b = createTemporaryObject(boxComp, tc, { previewState: st })
            const f = Qt.rgba(b.fill.r, b.fill.g, b.fill.b, b.fill.a)
            for (const c of seen) verify(!Qt.colorEqual(c, f), st + " has its own fill")
            seen.push(f)
        }
    }
    function test_theLabelAndDetailShow() {
        make()
        const texts = []
        function walk(it) { for (const k of it.children) { if (k.text !== undefined && k.visible && k.width > 0) texts.push(k.text); walk(k) } }
        walk(box)
        verify(texts.indexOf("Movies") >= 0, "label shown: " + texts)
        verify(texts.indexOf("/mnt/data/Movies") >= 0, "detail shown: " + texts)
    }
    // Made while its page is hidden (the wizard builds every step), then shown: the detail still shows.
    Component { id: hiddenComp; Item { visible: false; width: 500; height: 100; property alias box: hb; Checkbox { id: hb; width: 400; label: "Movies"; detail: "/mnt/data/Movies" } } }
    function test_theDetailShowsWhenMadeHidden() {
        const page = createTemporaryObject(hiddenComp, tc)
        page.visible = true
        let detail = null
        function walk(it) { for (const k of it.children) { if (k.text === "/mnt/data/Movies") detail = k; walk(k) } }
        walk(page.box)
        verify(detail.visible)
        verify(detail.width > 0)
    }
}
