import QtQuick

// Skip intro, over the start of an episode: while the chapter playing is an intro ("Intro", "Opening", "Recap"), or, in a
// file without one, while playback is in the intro found by comparing the episode's sound with its neighbours (`found`,
// from library.segmentsFound). A named chapter always wins over a found intro.
// Only the focused button skips: it takes the focus when it comes up, but not from the controls, so A meant for Pause
// never skips. Focused with the controls hidden, ◀▶ seek and ▲▼ bring the controls up, as without it; with them up, ◀
// goes to the controls and ▲▼ to the top row and the seek bar (▲ from the bar and ▶ past the last button come back).
// With "Skip intros automatically" there is no button: the intro is skipped as playback enters it. Not a found intro that
// only one compared episode backs: that one could be chance, so the button asks instead.
Button {
    id: skip
    property var playback      // the Player: started, failure, panel, seekKey(), seekRelease(), showOsd(), nextChapter()
    property MpvItem video     // its MpvItem
    property var controls      // its Osd
    property var found: ({})   // {introStart, introEnd} in seconds, -1 when none; introVotes: episodes that agree

    readonly property var chapters: skip.video.chapters || []
    readonly property var chapterNow: skip.video.chapter >= 0 && skip.video.chapter < chapters.length ? chapters[skip.video.chapter] : null
    // Skipped by its chapter: the opening, and a recap before it.
    function isIntro(c) { return /^(intro|opening|op\b|recap|previously)/i.test(c.title || "") }
    // The opening itself (as namedParts in src/core/IntroFinder.cpp): then the found intro isn't needed. A recap chapter
    // alone leaves the opening after it to the found one.
    function namesIntro(c) { return /^(intro|opening|op\b)/i.test(c.title || "") }
    readonly property bool inChapter: chapterNow !== null && isIntro(chapterNow) && skip.video.chapter + 1 < chapters.length
    readonly property bool hasIntroChapter: chapters.some(namesIntro)
    // The found intro is used: the setting is on, the file names none, and the range lies inside the video.
    readonly property bool usesFound: settings.findIntros && !hasIntroChapter && (skip.found.introStart ?? -1) >= 0
                                      && skip.found.introEnd > skip.found.introStart
                                      && (!(skip.video.duration > 0) || skip.found.introEnd < skip.video.duration)
    // The last second is left alone: skipping it saves nothing.
    readonly property bool inFound: usesFound && skip.video.position >= skip.found.introStart && skip.video.position < skip.found.introEnd - 1
    readonly property bool inIntro: inChapter || inFound
    readonly property bool skipsByItself: settings.skipIntro && (inChapter || (skip.found.introVotes ?? 0) >= 2)

    function skipNow() {
        if (inChapter) skip.playback.nextChapter()
        else if (inFound) skip.video.seek(skip.found.introEnd, true)
    }
    // What is skipped by itself now: each intro chapter, or the found intro. A change is skipped as it comes, also when
    // playback never leaves an intro (Recap, then Opening; a recap, then the found opening) or two episodes now agree.
    readonly property string skipping: !(inIntro && skipsByItself) ? "" : inChapter ? "chapter " + skip.video.chapter : "found"
    onSkippingChanged: if (skipping !== "") Qt.callLater(skip.skipNow)   // not inside the binding that changed

    // Not over a failed playback: its card has the focus and the keys.
    visible: skip.playback.started && skip.playback.failure === "" && inIntro && !skipsByItself && skip.playback.panel === ""
             && !skip.controls.chaptersOpen
    // Above the controls while they show, near the bottom otherwise.
    anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: (skip.controls.shown ? Theme.space(200) : Theme.space(48)) + Theme.safeY }
    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.move(Theme.dur.change) } }
    text: qsTr("Skip intro")
    // As Home's Search and Settings: dark over any picture at rest, white when focused.
    restFill: Theme.panel(0.45)
    onActivated: skipNow()

    function takeFocus() {
        if (visible && skip.playback.activeFocus && !skip.controls.activeFocus && !activeFocus) forceActiveFocus()
    }
    // The controls went, or a panel over the video closed: the focus is the button's again.
    Connections {
        target: skip.controls
        function onShownChanged() { if (!skip.controls.shown) Qt.callLater(skip.takeFocus) }
    }
    onVisibleChanged: {
        if (visible) { Qt.callLater(skip.takeFocus); return }
        const had = activeFocus
        focus = false
        if (!had) return
        if (skip.controls.shown) skip.playback.showOsd("bar")
        else skip.playback.forceActiveFocus()
    }

    Keys.onLeftPressed: (e) => {
        if (skip.controls.shown) { skip.playback.showOsd("controls"); skip.controls.focusLastButton() }
        else skip.playback.seekKey(-1, e.isAutoRepeat)
    }
    Keys.onRightPressed: (e) => { if (!skip.controls.shown) skip.playback.seekKey(1, e.isAutoRepeat) }
    Keys.onUpPressed: skip.playback.showOsd(skip.controls.shown ? "top" : "controls")
    Keys.onDownPressed: skip.playback.showOsd(skip.controls.shown ? "bar" : "controls")
    Keys.onReleased: (e) => {
        if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && !e.isAutoRepeat) {
            skip.playback.seekRelease()
            e.accepted = true
        }
    }
}
