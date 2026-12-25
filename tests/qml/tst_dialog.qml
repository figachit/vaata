import QtQuick
import QtTest
import AppUnderTest

// How every dialog lays out its actions (option C): one centered button, two equal buttons with the main one on the
// right, a stack for more; focus starts on the first safe action; ◀▶ or ▲▼ move; a choice reports its action.
TestCase {
    id: tc
    name: "Dialog"
    width: 800
    height: 600
    visible: true
    when: windowShown

    property var picked: []
    Component { id: actionsComp; DialogActions { width: 360 } }
    Component { id: spyComp; SignalSpy {} }
    function init() { picked = []; keyInjector.mouseActive = false }
    function make(actions, props) {
        const l = createTemporaryObject(actionsComp, tc, Object.assign({ actions: actions }, props || {}))
        l.picked.connect(function(a) { tc.picked.push(a ? a() : null) })
        return l
    }
    function item(l, i) { l.currentIndex = i; return l.currentItem }
    function act(t, extra) { return Object.assign({ text: t, action: function() { return t } }, extra || {}) }

    function test_oneActionIsASingleCenteredButton() {
        const l = make([act("Close")])
        compare(l.mode, "single")
        tryVerify(function() { return item(l, 0) !== null })
        const b = item(l, 0)
        verify(b.width >= Theme.px(200))
        compare(Math.round(b.mapToItem(l, 0, 0).x + b.width / 2), Math.round(l.width / 2), "centered")
    }
    function test_twoActionsAreEqualWithTheMainOneOnTheRight() {
        const l = make([act("Remove"), act("Cancel")])
        compare(l.mode, "row")
        tryVerify(function() { return item(l, 1) !== null })
        const main = item(l, 0), cancel = item(l, 1)
        compare(main.width, cancel.width)
        verify(main.mapToItem(l, 0, 0).x > cancel.mapToItem(l, 0, 0).x, "main on the right")
    }
    function test_threeActionsStackWithTheMainOnTop() {
        const l = make([act("Resume"), act("Start over"), act("Cancel")])
        compare(l.mode, "stack")
        tryVerify(function() { return item(l, 2) !== null })
        verify(item(l, 0).mapToItem(l, 0, 0).y < item(l, 2).mapToItem(l, 0, 0).y)
        compare(item(l, 0).width, l.width)
    }
    function test_twoLongLabelsStackToo() {
        const l = make([act("Update the whole library now"), act("Do not update, keep what I have")])
        compare(l.mode, "stack")
    }
    // More choices than fit (a movie with a dozen versions): the list stays inside, and follows the focus to its end.
    function test_aLongListScrollsWithTheFocus() {
        const many = []
        for (let i = 0; i < 14; ++i) many.push(act("Version " + i))
        const l = make(many, { maxHeight: 300 })
        compare(l.height, 300)
        l.focusFirst()
        for (let i = 0; i < 13; ++i) keyClick(Qt.Key_Down)
        compare(l.currentIndex, 13)
        tryVerify(function() {
            const y = l.currentItem ? l.currentItem.mapToItem(l, 0, 0).y : -1
            return y >= 0 && y + l.currentItem.height <= l.height + 1
        })
        const few = make([act("a"), act("b"), act("c")], { maxHeight: 300 })
        verify(few.height < 300)
        verify(!few.interactive)
    }
    function test_aLongLabelStaysInItsButton() {
        const l = make([act("One"), act("Two"), act("1080p " + "very long name ".repeat(20))])
        tryVerify(function() { return item(l, 2) !== null })
        verify(item(l, 2).labelWidth <= item(l, 2).width - 2 * item(l, 2).sidePadding)
        verify(Math.abs(item(l, 0).labelWidth - (item(l, 0).implicitWidth - 2 * item(l, 0).sidePadding)) < 1, "a short one is whole")
    }
    function test_focusStartsOnTheFirstSafeAction() {
        const l = make([act("Remove", { danger: true }), act("Cancel")])
        compare(l.firstFocus, 1)
        l.focusFirst()
        compare(l.currentIndex, 1)
        verify(l.activeFocus)
        const h = make([act("Hold to remove", { hold: true }), act("Cancel")])
        compare(h.firstFocus, 1)
        const plain = make([act("Resume"), act("Start over")])
        compare(plain.firstFocus, 0)
    }
    function test_arrowsMoveAndAReportsTheAction() {
        const l = make([act("Remove"), act("Cancel")])
        l.focusFirst()
        compare(l.currentIndex, 0)
        keyClick(Qt.Key_Left)    // the main action is on the right, so ◀ reaches Cancel
        compare(l.currentIndex, 1)
        keyClick(Qt.Key_Return)
        compare(picked, ["Cancel"])
    }
    function test_stackUsesUpDown() {
        const l = make([act("One"), act("Two"), act("Three")])
        l.focusFirst()
        keyClick(Qt.Key_Down)
        compare(l.currentIndex, 1)
        keyClick(Qt.Key_Up)
        compare(l.currentIndex, 0)
    }
    function test_onlyTheMainActionTurnsAmberAndOnlyWhenFocused() {
        const l = make([act("Remove"), act("Cancel")])
        tryVerify(function() { return item(l, 1) !== null })
        compare(item(l, 0).tone, "neutral")
        l.focusFirst()
        compare(item(l, 0).tone, "accent")
        compare(item(l, 1).tone, "neutral")
    }
    function test_cancelCarriesTheBGlyph() {
        const l = make([act("Remove"), { text: "Cancel", action: null }])
        tryVerify(function() { return item(l, 1) !== null })
        compare(item(l, 1).hint, "B")
        compare(item(l, 0).hint, "")
    }
    function test_highlightedMarksAButtonWithoutTakingTheFocus() {
        const l = make([act("Go"), act("Cancel")], { highlighted: 1 })
        tryVerify(function() { return item(l, 1) !== null })
        verify(item(l, 1).selected)
        verify(!item(l, 0).selected)
        verify(!l.activeFocus)
    }

    // Opened the way ConfirmDialog does it: the actions are set and the focus asked for in the same breath, before the
    // buttons exist. The first safe one must end up with the focus, lit.
    Dialog {
        id: dlg
        title: "Quit?"
        onPicked: (a) => { dlg.shown = false }
    }
    function test_openingFocusesTheFirstSafeActionAndLightsIt() {
        dlg.actions = [{ text: "Quit", action: function() {} }, { text: "Cancel", action: null }]
        dlg.shown = true
        dlg.actionList.focusFirst()
        tryVerify(function() { return dlg.actionList.currentItem && dlg.actionList.currentItem.activeFocus })
        compare(dlg.actionList.currentItem.text, "Quit")
        compare(dlg.actionList.currentItem.look, "focus")
        dlg.shown = false
    }
    function test_cancelKeyCancels() {
        dlg.actions = [{ text: "Quit", action: function() {} }, { text: "Cancel", action: null }]
        const spy = createTemporaryObject(spyComp, tc, { target: dlg, signalName: "cancelled" })
        dlg.shown = true
        dlg.actionList.focusFirst()
        tryVerify(function() { return dlg.actionList.currentItem && dlg.actionList.currentItem.activeFocus })
        keyClick(Qt.Key_Escape)
        compare(spy.count, 1)
        dlg.shown = false
    }

    // A choice that shows another set of choices closes and opens the dialog in one breath: it must not close.
    function test_reopenedInTheSameBreathNeverCloses() {
        dlg.actions = [{ text: "More", action: function() {} }, { text: "Cancel", action: null }]
        dlg.shown = true
        tryVerify(function() { return dlg.visible })
        let hid = false
        dlg.visibleChanged.connect(function() { if (!dlg.visible) hid = true })
        dlg.shown = false
        dlg.title = "More"
        dlg.shown = true
        wait(300)
        verify(dlg.visible)
        verify(!hid)
        dlg.shown = false
    }

    // The same list given other actions (a menu whose More… shows more) must lay every button out afresh: none left
    // behind at the corner from the earlier layout.
    function test_changingActionsLaysOutEveryButtonOnce() {
        const l = createTemporaryObject(actionsComp, tc, { actions: [{ text: "Quit", action: function() {} }, { text: "Cancel", action: null }] })
        waitForRendering(l)
        l.actions = [1, 2, 3, 4, 5, 6].map(function(i) { return { text: "Item " + i, action: function() {} } })
        wait(100)
        const ys = []
        for (let i = 0; i < l.contentItem.children.length; ++i) {
            const c = l.contentItem.children[i]
            if (c.text !== undefined && c.visible) ys.push(Math.round(c.y) + ":" + Math.round(c.x) + ":" + Math.round(c.width))
        }
        compare(ys.length, 6, ys.join(" "))
        compare(new Set(ys).size, 6, ys.join(" "))
        for (let k = 0; k < ys.length; ++k) compare(Number(ys[k].split(":")[2]), 360)
    }

    // The button that measures the labels must not be drawn.
    function test_measuringButtonIsNotShown() {
        const l = createTemporaryObject(actionsComp, tc, { actions: [{ text: "A long main action", action: function() {} }, { text: "Cancel", action: null }] })
        waitForRendering(l)
        const all = []
        function walk(it) { for (let i = 0; i < it.children.length; ++i) { const c = it.children[i]; if (c.text === "A long main action" && c.hint !== undefined && c.visible) all.push(c); walk(c) } }
        walk(l)
        compare(all.length, 1, "one visible copy of the longest label")
    }

    Component { id: fileInfoComp; FileInfoDialog {} }
    // File info opens at once, waits with a spinner, and is filled in when the probe answers; one closed meanwhile stays closed.
    function test_fileInfoWaitsThenFills() {
        const f = createTemporaryObject(fileInfoComp, tc)
        f.openLoading("Alien")
        verify(f.shown); verify(f.loading)
        f.open("Alien", { path: "/a/b/Alien.mkv", container: "Matroska", size: 10, duration: 60, bitrate: 1000000, video: [], audio: [], subtitles: [] })
        verify(f.shown); verify(!f.loading)
        compare(f.fileName, "Alien.mkv")
        f.shown = false
    }

    // The box is as wide as its content needs; a long track name asks for more.
    function test_fileInfoWidthFollowsContent() {
        const f = createTemporaryObject(fileInfoComp, tc)
        const base = { path: "/a/Rear Window (1954).mkv", container: "Matroska", size: 226000, duration: 5, bitrate: 400000,
                       video: [{ codec: "H.264", width: 480, height: 360, fps: 24 }], audio: [{ languageName: "English", codec: "AAC", channels: "Mono" }], subtitles: [] }
        f.open("Rear Window", base)
        const narrow = f.factsWidth
        verify(narrow < 500, "fits a short file: " + narrow)
        base.audio = [{ languageName: "English", title: "Commentary with the director and a very long name indeed to widen it", codec: "AAC", channels: "5.1" }]
        f.open("Rear Window", Object.assign({}, base))
        verify(f.factsWidth > narrow + 100, "a long track widens it: " + narrow + " -> " + f.factsWidth)
        f.shown = false
    }
}
