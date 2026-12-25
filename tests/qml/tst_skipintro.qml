import QtQuick
import QtTest
import AppUnderTest

// Skip intro: from a named chapter or a found intro, skipped only by the focused button, and the player's keys still work.
TestCase {
    id: test
    name: "SkipIntro"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    MpvItem { id: mpv }
    FocusScope {
        id: player
        anchors.fill: parent
        property bool started: true
        property string panel: ""
        property string failure: ""
        property string zone: ""
        property int nextChapters: 0
        property var seekKeys: []
        property int releases: 0
        function nextChapter() { ++nextChapters }
        function seekKey(dir, autoRepeat) { seekKeys.push(dir) }
        function seekRelease() { ++releases }
        function showOsd(z) { osd.shown = true; zone = z; osd.forceActiveFocus() }
        Item {
            id: osd
            property bool shown: false
            property bool chaptersOpen: false
            function focusLastButton() { player.zone = "last" }
        }
        SkipIntroButton { id: skip; playback: player; video: mpv; controls: osd }
    }

    function init() {
        settings.skipIntro = false
        settings.findIntros = true
        mpv.chapters = []
        mpv.chapter = -1
        mpv.duration = 600
        mpv.position = 0
        mpv.seeks = 0
        skip.found = ({})
        osd.shown = false
        osd.focus = false
        player.zone = ""
        player.nextChapters = 0
        player.seekKeys = []
        player.releases = 0
        player.failure = ""
        player.forceActiveFocus()
        verify(!skip.visible)
    }

    function test_chapterIntro() {
        mpv.chapters = [{ title: "Intro", time: 0 }, { title: "Episode", time: 60 }]
        mpv.chapter = 0
        tryVerify(function() { return skip.visible && skip.activeFocus })
        keyClick(Qt.Key_Return)
        compare(player.nextChapters, 1)
    }
    function test_foundIntro() {
        skip.found = { introStart: 10, introEnd: 50 }
        mpv.position = 20
        tryVerify(function() { return skip.visible && skip.activeFocus })
        keyClick(Qt.Key_Return)
        compare(mpv.position, 50)
        verify(!skip.visible)
        verify(player.activeFocus)   // back to the player, the controls stay down
        verify(!osd.shown)
    }
    function test_chapterWins() {
        mpv.chapters = [{ title: "Intro", time: 0 }, { title: "Episode", time: 90 }]
        mpv.chapter = 1
        skip.found = { introStart: 10, introEnd: 50 }
        mpv.position = 20
        verify(!skip.inIntro)   // the file names its intro: the found one is not used
    }
    function test_foundOutsideTheVideo() {
        skip.found = { introStart: 10, introEnd: 700 }
        mpv.position = 20
        verify(!skip.inIntro)
        skip.found = { introStart: 50, introEnd: 10 }
        verify(!skip.inIntro)
    }
    function test_onlyFocusedSkips() {
        osd.shown = true
        osd.forceActiveFocus()   // on the controls: A is Pause's
        skip.found = { introStart: 10, introEnd: 50 }
        mpv.position = 20
        verify(skip.visible)
        wait(50)
        verify(!skip.activeFocus)
        keyClick(Qt.Key_Return)
        compare(mpv.seeks, 0)
    }
    function test_focusWhenControlsHide() {
        osd.shown = true
        osd.forceActiveFocus()
        skip.found = { introStart: 10, introEnd: 50 }
        mpv.position = 20
        osd.shown = false   // as hideOsd() does
        osd.focus = false
        player.forceActiveFocus()
        tryVerify(function() { return skip.activeFocus })
    }
    function test_arrowsSeekWhileFocused() {
        skip.found = { introStart: 10, introEnd: 50 }
        mpv.position = 20
        tryVerify(function() { return skip.activeFocus })
        keyClick(Qt.Key_Left)
        compare(player.seekKeys, [-1])
        compare(player.releases, 1)
        verify(skip.activeFocus)
        keyClick(Qt.Key_Up)
        compare(player.zone, "controls")
    }
    function test_settingOff() {
        settings.findIntros = false
        skip.found = { introStart: 10, introEnd: 50 }
        mpv.position = 20
        verify(!skip.inIntro)
    }
    function test_skipsByItself() {
        settings.skipIntro = true
        skip.found = { introStart: 10, introEnd: 50, introVotes: 2 }
        mpv.position = 20
        tryCompare(mpv, "position", 50)
        verify(!skip.visible)
    }
    function test_recapThenOpeningSkippedByThemselves() {
        // Two intro chapters in a row: each is skipped as playback enters it.
        settings.skipIntro = true
        mpv.chapters = [{ title: "Recap", time: 0 }, { title: "Opening", time: 45 }, { title: "Episode", time: 135 }]
        mpv.chapter = 0
        tryCompare(player, "nextChapters", 1)
        mpv.chapter = 1
        tryCompare(player, "nextChapters", 2)
        mpv.chapter = 2
        wait(50)
        compare(player.nextChapters, 2)
    }
    function test_recapLeavesTheFoundOpening() {
        // A recap chapter is skipped by its chapter; the opening after it, which no chapter names, is the found one.
        mpv.chapters = [{ title: "Previously on", time: 0 }, { title: "Chapter 2", time: 40 }, { title: "Chapter 3", time: 130 }]
        skip.found = { introStart: 40, introEnd: 130, introVotes: 2 }
        mpv.chapter = 1
        mpv.position = 60
        verify(skip.usesFound)
        verify(skip.inIntro)
    }
    function test_wordsStartingWithOpAreNoIntro() {
        mpv.chapters = [{ title: "Operation Overlord", time: 0 }, { title: "Aftermath", time: 60 }]
        mpv.chapter = 0
        verify(!skip.inIntro)
    }
    function test_recapThenFoundOpeningSkippedByThemselves() {
        // The recap is skipped by its chapter; the found opening right after it is skipped too, though playback never left
        // an intro.
        settings.skipIntro = true
        mpv.chapters = [{ title: "Recap", time: 0 }, { title: "Chapter 2", time: 40 }, { title: "Chapter 3", time: 130 }]
        skip.found = { introStart: 40, introEnd: 130, introVotes: 2 }
        mpv.chapter = 0
        mpv.position = 5
        tryCompare(player, "nextChapters", 1)
        mpv.position = 40   // the position first, then the chapter: the intro never ends in between
        mpv.chapter = 1
        tryCompare(mpv, "position", 130)
    }
    function test_skipsWhenMoreEpisodesAgree() {
        // Shown while one episode backs it; skipped as soon as an answer with two arrives.
        settings.skipIntro = true
        skip.found = { introStart: 10, introEnd: 50, introVotes: 1 }
        mpv.position = 20
        tryVerify(function() { return skip.visible })
        skip.found = { introStart: 10, introEnd: 50, introVotes: 2 }
        tryCompare(mpv, "position", 50)
    }
    function test_noButtonOverAFailure() {
        // Playback failed (a drive unplugged): its card has the focus and the keys.
        skip.found = { introStart: 10, introEnd: 50 }
        mpv.position = 20
        tryVerify(function() { return skip.visible })
        player.failure = "drive"
        verify(!skip.visible)
    }
    function test_oneEpisodeIsNotEnoughToSkipByItself() {
        // Found by one compared episode only: the button asks, and nothing is skipped without it.
        settings.skipIntro = true
        skip.found = { introStart: 10, introEnd: 50, introVotes: 1 }
        mpv.position = 20
        wait(50)
        compare(mpv.position, 20)
        verify(skip.visible)
    }
}
