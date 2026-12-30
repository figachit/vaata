import QtQuick

// Never takes the focus from the controls: A meant for Pause must not skip. An intro only one episode backs could be
// chance, so it is never skipped by itself.
Button {
    id: skip
    property var playback
    property MpvItem video
    property var controls
    property var found: ({})

    readonly property var chapters: skip.video.chapters || []
    readonly property var chapterNow: skip.video.chapter >= 0 && skip.video.chapter < chapters.length ? chapters[skip.video.chapter] : null
    function isIntro(c) { return /^(intro|opening|op\b|recap|previously)/i.test(c.title || "") }
    // As namedParts in src/core/IntroFinder.cpp. A recap alone leaves the opening to the found one.
    function namesIntro(c) { return /^(intro|opening|op\b)/i.test(c.title || "") }
    readonly property bool inChapter: chapterNow !== null && isIntro(chapterNow) && skip.video.chapter + 1 < chapters.length
    readonly property bool hasIntroChapter: chapters.some(namesIntro)
    readonly property bool usesFound: settings.findIntros && !hasIntroChapter && (skip.found.introStart ?? -1) >= 0
                                      && skip.found.introEnd > skip.found.introStart
                                      && (!(skip.video.duration > 0) || skip.found.introEnd < skip.video.duration)
    // The last second is left alone: skipping it saves nothing.
    readonly property bool inFound: usesFound && skip.video.position >= skip.found.introStart && skip.video.position < skip.found.introEnd - 1
    readonly property bool inIntro: inChapter || inFound
    readonly property bool skipsByItself: settings.skipIntro && (inChapter || (skip.found.introVotes ?? 0) >= 2)

    function skipNow() {
        if (inChapter) skip.playback.nextChapter()
        else if (inFound) skip.playback.jumpTo(skip.found.introEnd)
    }
    // One intro may follow another (Recap, then Opening): each change skips.
    readonly property string skipping: !(inIntro && skipsByItself) ? "" : inChapter ? "chapter " + skip.video.chapter : "found"
    onSkippingChanged: if (skipping !== "") Qt.callLater(skip.skipNow)   // not inside the binding that changed

    // Its card has the focus and the keys.
    visible: skip.playback.started && skip.playback.failure === "" && inIntro && !skipsByItself && skip.playback.panel === ""
             && !skip.controls.chaptersOpen
    anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: (skip.controls.shown ? Theme.space(200) : Theme.space(48)) + Theme.safeY }
    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.move(Theme.dur.change) } }
    opacity: skip.controls.pictureShown ? 0 : 1
    Fade on opacity { duration: Theme.dur.fade }
    text: qsTr("Skip intro")
    restFill: Theme.panel(0.45)
    onActivated: if (!skip.controls.pictureShown) skipNow()

    function takeFocus() {
        if (visible && skip.playback.activeFocus && !skip.controls.activeFocus && !activeFocus) forceActiveFocus()
    }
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
            skip.playback.seekRelease(e.key === Qt.Key_Left ? -1 : 1)
            e.accepted = true
        }
    }
}
