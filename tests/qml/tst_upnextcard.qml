import QtQuick
import QtTest
import AppUnderTest

// Up next, over the end of an episode: reachable and focused for a controller, without taking a press meant for the controls.
TestCase {
    id: test
    name: "UpNextCard"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    MpvItem { id: mpv }
    FocusScope {
        id: player
        anchors.fill: parent
        property bool started: true
        property bool hasNext: true
        property bool nextDismissed: false
        property string panel: ""
        property bool nobodyThere: false
        property bool askAtEnd: false
        property int exits: 0
        function exit() { ++exits }
        property real creditsStart: 100
        property var info: ({ season: 1 })
        property var nextInfo: ({ season: 1, episode: 2, episodeTitle: "Two" })
        property int played: 0
        property string zone: ""
        function playNext() { ++played }
        function autoNext() { ++played }
        function showOsd(z) { osd.shown = true; zone = z; osd.forceActiveFocus() }
        Item {
            id: osd
            property bool shown: false
            property bool volumePopupShown: false
            property bool chaptersOpen: false
            function focusLastButton() { player.zone = "last" }
        }
        UpNextCard { id: card; playback: player; video: mpv; controls: osd }
    }

    function init() {
        mpv.position = 0
        osd.shown = false
        osd.focus = false
        player.nextDismissed = false
        player.panel = ""
        player.nobodyThere = false
        player.askAtEnd = false
        player.exits = 0
        settings.autoplayNext = false
        player.played = 0
        player.zone = ""
        player.forceActiveFocus()
        verify(!card.visible)
    }

    function test_focusedWhenItComesUp() {
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        keyClick(Qt.Key_Return)
        compare(player.played, 1)
    }
    function test_theSecondButton() {
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        verify(player.nextDismissed)
        verify(!card.visible)
        // Back to watching: the controls don't come up over the credits.
        verify(!osd.shown)
        verify(player.activeFocus)
        // Seen again (sought back): on Next episode, not where it was left.
        mpv.position = 0
        player.nextDismissed = false
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        keyClick(Qt.Key_Return)
        compare(player.played, 1)
    }
    // Nobody there for a few episodes: it asks and waits, also when the first input says somebody is.
    function test_stillWatching() {
        settings.autoplayNext = true
        player.nobodyThere = true
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        verify(card.asking)
        verify(!card.counting)
        player.nobodyThere = false
        keyClick(Qt.Key_Right)
        verify(card.asking)
        keyClick(Qt.Key_Return)
        compare(player.exits, 1)
        compare(player.played, 0)
        verify(!player.nextDismissed)
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Return)
        compare(player.played, 1)
        // The next time it is the plain card again.
        mpv.position = 0
        mpv.position = 101
        verify(!card.asking)
        verify(card.counting)
    }
    // No credits to show it over (a short episode): at the end.
    function test_stillWatchingAtTheEnd() {
        player.nobodyThere = true
        player.askAtEnd = true
        tryVerify(function() { return card.hasFocus })
        verify(card.asking)
    }
    // A meant for Pause must not start the next episode.
    function test_notFromTheControls() {
        player.showOsd("controls")
        mpv.position = 101
        wait(50)
        verify(!card.hasFocus)
        verify(osd.activeFocus)
        // They go by themselves: now it is the card's.
        osd.shown = false
        osd.focus = false
        player.forceActiveFocus()
        tryVerify(function() { return card.hasFocus })
    }
    function test_backToTheControls_data() {
        return [{ tag: "seek bar", key: Qt.Key_Down, zone: "bar" }, { tag: "top", key: Qt.Key_Up, zone: "top" },
                { tag: "last button", key: Qt.Key_Left, zone: "last" }]
    }
    function test_backToTheControls(row) {
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        keyClick(row.key)
        compare(player.zone, row.zone)
        verify(osd.shown)
        verify(!card.hasFocus)
    }
    function test_afterAPanel() {
        player.panel = "subs"
        mpv.position = 101
        wait(50)
        verify(!card.visible)
        player.panel = ""
        tryVerify(function() { return card.hasFocus })
    }
}
