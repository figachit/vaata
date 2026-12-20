import QtQuick
import QtTest
import KinazalaUnderTest

// Golden image tests: each shared control in each state, drawn and compared with tests/qml/goldens/<name>.png. A pixel is
// off when a channel differs by more than 40; at most 0.5 % may be off. A missing golden is written and the test fails,
// so a person looks at the new picture; KINAZALA_UPDATE_GOLDENS=1 rewrites them all after a deliberate change.
TestCase {
    id: tc
    name: "Golden"
    width: 1400
    height: 900
    visible: true
    when: windowShown

    function init() { keyInjector.mouseActive = false; app.hoverAll = true }

    // The comparer: the same picture is 0 off; a 10×10 block changed in 100×100 is 1 % off, over the 0.5 % allowed.
    Component { id: plainComp; Rectangle { width: 100; height: 100; color: "#336699" } }
    Component { id: markedComp; Rectangle { width: 100; height: 100; color: "#336699"; Rectangle { width: 10; height: 10; color: "#FFCC00" } } }
    Component { id: nearComp; Rectangle { width: 100; height: 100; color: "#3A6C9F" } }
    Component { id: shorterComp; Rectangle { width: 100; height: 90; color: "#336699" } }
    function saved(comp, name) {
        const it = createTemporaryObject(comp, tc)
        wait(50)
        const path = golden.tempPath(name)
        grabImage(it).save(path)
        compare(golden.offShare(path, path), 0, "saved " + path)
        return path
    }
    // Every state of a control side by side, compared with goldens/<name>.png. Colour animations settle before the grab.
    readonly property var looks: ["rest", "hover", "clickFocus", "focus", "pressed", "disabled"]
    // On the app's background, as the controls are drawn to be seen.
    Component { id: flowComp; Rectangle { color: Theme.bg; width: 1360; height: flow.height + 32; property alias flow: flow
            Flow { id: flow; x: 16; y: 16; width: parent.width - 32; spacing: 16 } } }
    function match(comp, props, name) {
        const sheet = createTemporaryObject(flowComp, tc)
        for (const p of props) verify(comp.createObject(sheet.flow, p), name + " " + JSON.stringify(p))
        wait(400)
        const path = golden.tempPath(name)
        grabImage(sheet).save(path)
        const r = golden.check(path, name)
        verify(r.ok, r.message)
    }
    function states(extra) { return looks.map(l => Object.assign({ previewState: l }, extra || {})) }

    Component { id: buttonComp; Button { text: "Play" } }
    Component { id: keyComp; KeyCap { label: "a"; width: 100; height: 60 } }
    Component { id: switchComp; Switch { accessibleName: "Subtitles" } }
    Component { id: stepperComp; Stepper { property string segLook; value: "10 s"; accessibleName: "Skip"; previous.previewState: segLook } }
    Component { id: rowComp; ListRow { width: 420; height: 64; Label { x: 24; anchors.verticalCenter: parent.verticalCenter; text: "Language" } } }
    Component { id: checkComp; Checkbox { label: "Movies"; detail: "/mnt/data" } }
    Component { id: fieldComp; EntryField { id: f; property string typed; width: 420; placeholder: "Search movies and shows"
            board: OnScreenKeyboard { visible: false; text: f.typed } } }
    Component { id: actionsComp; DialogActions { width: 600 } }

    function test_button() { match(buttonComp, states().concat(states({ tone: "accent" }), states({ tone: "danger" })), "button") }
    function test_keyCap() { match(keyComp, states(), "keycap") }
    function test_switch() { match(switchComp, states().concat(states({ checked: true })), "switch") }
    function test_stepper() {
        match(stepperComp, [{}, { segLook: "hover" }, { segLook: "pressed" }, { canPrevious: false }, { canNext: false }], "stepper")
    }
    function test_listRow() { match(rowComp, states().concat([{ current: true }]), "listrow") }
    function test_checkbox() { match(checkComp, states().concat(states({ checked: true })), "checkbox") }
    function test_entryField() {
        match(fieldComp, ["rest", "hover", "disabled"].map(l => ({ previewState: l }))
              .concat([{ previewState: "rest", typed: "Blade Runner" }, { previewState: "rest", invalid: true, typed: "8f2a91c04d7e" }]), "entryfield")
    }
    function test_dialogActions() {
        const two = [{ text: "Remove" }, { text: "Cancel", action: null }]
        match(actionsComp, [{ actions: [{ text: "OK" }] }, { actions: two }, { actions: two, highlighted: 0 },
                            { actions: [{ text: "Rescan the library" }, { text: "Choose folders" }, { text: "Cancel", action: null }] }], "dialogactions")
    }

    function test_theComparerCountsOffPixels() {
        const a = saved(plainComp, "plain"), b = saved(markedComp, "marked"), c = saved(nearComp, "near")
        compare(golden.offShare(a, a), 0)
        fuzzyCompare(golden.offShare(a, b), 0.01, 0.0001)
        compare(golden.offShare(a, c), 0, "a shade within 40 is not off")
        verify(golden.offShare(a, b) > golden.tolerance)
    }
    // A size change is not a hard failure: the part outside the overlap counts as off (10 of 100 rows here).
    function test_aSizeChangeCountsAsOffPixels() {
        const a = saved(plainComp, "plain"), d = saved(shorterComp, "shorter")
        fuzzyCompare(golden.offShare(a, d), 0.10, 0.0001)
    }
    // A faint change over a large area (a fill a few steps lighter) stays under the per-pixel threshold but moves the
    // average: that is caught too.
    function test_aFaintWideChangeIsCaught() {
        const a = saved(plainComp, "plain"), c = saved(nearComp, "near")
        compare(golden.meanDiff(a, a), 0)
        verify(golden.meanDiff(a, c) > golden.meanTolerance, golden.meanDiff(a, c) + " > " + golden.meanTolerance)
    }
}
