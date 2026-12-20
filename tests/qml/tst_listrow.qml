import QtQuick
import QtTest
import KinazalaUnderTest

// The row base (ListRow) and the player-panel row on it (SettingRow).
TestCase {
    id: tc
    name: "ListRow"
    width: 600
    height: 300
    visible: true
    when: windowShown

    Component { id: baseComp; ListRow { width: 400; height: 60 } }
    Component { id: panelComp; SettingRow { width: 400; label: "Delay"; value: "0.5 s" } }
    Item { id: other; x: 500; y: 200; width: 40; height: 40 }

    function init() { app.hoverAll = true; keyInjector.mouseActive = false }
    function fill(r) { return Qt.rgba(r.fillColor.r, r.fillColor.g, r.fillColor.b, r.fillColor.a) }

    function test_everyStateHasItsOwnFill() {
        const seen = []
        for (const st of ["rest", "hover", "clickFocus", "focus", "pressed"]) {
            const r = createTemporaryObject(baseComp, tc, { previewState: st })
            compare(r.rowLook, st)
            for (const c of seen) verify(!Qt.colorEqual(c, fill(r)), st + " differs from the others")
            seen.push(fill(r))
        }
    }
    // Hover, a click's focus and a press are Material state layers of the text colour; focus by keys is the row fill.
    function test_fillsAreStateLayers() {
        function at(st) { return fill(createTemporaryObject(baseComp, tc, { previewState: st })) }
        verify(Qt.colorEqual(at("hover"), Theme.layered("transparent", Theme.text, "hover")))
        verify(Qt.colorEqual(at("clickFocus"), Theme.layered("transparent", Theme.text, "clickFocus")))
        verify(Qt.colorEqual(at("focus"), Theme.fillRow))
        verify(Qt.colorEqual(at("pressed"), Theme.layered(Theme.fillRow, Theme.text, "pressed")))
        verify(at("hover").a < at("clickFocus").a && at("clickFocus").a < at("focus").a && at("focus").a < at("pressed").a)
    }
    // What the eye sees: each state's fill over the page, brighter step by step (a layer of white lightens, never darkens).
    function test_eachStateLightensThePage() {
        function seen(c) { return c.r * c.a + Theme.bg.r * (1 - c.a) }
        function at(st) { return seen(fill(createTemporaryObject(baseComp, tc, { previewState: st }))) }
        const rest = Theme.bg.r
        verify(at("hover") > rest + 0.02, "hover shows: " + at("hover") + " over " + rest)
        verify(at("clickFocus") > at("hover"), "clickFocus is above hover")
        verify(at("focus") > at("clickFocus"), "focus is above clickFocus")
        verify(at("pressed") > at("focus"), "pressed is above focus")
    }
    function test_currentByKeysIsFullAndByClickIsFaint() {
        const r = createTemporaryObject(baseComp, tc, { current: true })
        compare(r.rowLook, "focus")
        verify(r.keyFocus)
        keyInjector.mouseActive = true
        compare(r.rowLook, "clickFocus")
        verify(!r.keyFocus)
    }
    function test_clickedRowKeepsItsFillUnderThePointer() {
        keyInjector.mouseActive = true
        const r = createTemporaryObject(baseComp, tc, { current: true })
        mouseMove(other, 2, 2)
        mouseMove(r, 100, 30)
        compare(r.rowLook, "clickFocus")   // hover would be fainter than the click's fill
    }
    function test_pressFeedbackOnlyOnARowThatActs() {
        const r = createTemporaryObject(baseComp, tc, { pressFeedback: false })
        mousePress(r, 100, 30)
        compare(r.rowLook, "rest")
        mouseRelease(r, 100, 30)
        r.pressFeedback = true
        mousePress(r, 100, 30)
        compare(r.rowLook, "pressed")
        mouseRelease(r, 100, 30)
    }
    function test_disabledRowDimsAndTakesNoClick() {
        const r = createTemporaryObject(panelComp, tc, { enabled: false, dimmed: true })
        compare(r.rowLook, "disabled")
        compare(r.opacity, 0.38)
        const spy = createTemporaryObject(spyComp, tc, { target: r, signalName: "clicked" })
        mouseClick(r, 100, 20)
        compare(spy.count, 0)
    }
    function test_headerIsNotDimmedAndNotClickable() {
        const r = createTemporaryObject(panelComp, tc, { header: true })
        compare(r.opacity, 1)
        const spy = createTemporaryObject(spyComp, tc, { target: r, signalName: "clicked" })
        mouseClick(r, 100, 20)
        compare(spy.count, 0)
    }
    function test_panelRowControlsFollowItsKind() {
        const plain = createTemporaryObject(panelComp, tc)
        compare(plain.Accessible.name, "Delay")
        const step = createTemporaryObject(panelComp, tc, { adjustable: true })
        const seen = []
        step.adjust.connect(function(d) { seen.push(d) })
        const next = findByName(step, "Next")
        verify(next, "a stepper is drawn")
        mouseClick(next)
        compare(seen, [1])
    }
    function test_theCheckMarksAPickedRow() {
        const r = createTemporaryObject(panelComp, tc, { picked: true })
        verify(findIcon(r, "check"))
        const q = createTemporaryObject(panelComp, tc)
        verify(!findIcon(q, "check"))
    }
    function findByName(item, name) {
        for (const c of item.children) {
            if (c.visible && c.Accessible.name === name) return c
            const d = findByName(c, name); if (d) return d
        }
        return null
    }
    function findIcon(item, name) {
        for (const c of item.children) {
            if (c.visible && c.name === name) return c
            const d = findIcon(c, name); if (d) return d
        }
        return null
    }
    Component { id: spyComp; SignalSpy {} }
}
