import QtQuick
import QtTest
import AppUnderTest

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
            property bool pictureShown: false
            function focusLastButton() { player.zone = "last" }
        }
        UpNextCard { id: card; playback: player; video: mpv; controls: osd }
    }

    function init() {
        mpv.position = 0
        osd.shown = false
        osd.pictureShown = false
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
    function test_givesWayToTheSeekPicture() {
        settings.autoplayNext = true
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        osd.pictureShown = true
        tryCompare(card, "opacity", 0)
        verify(card.hasFocus, "it still gets the held key")
        const left = card.countdown
        const strip = Array.from(card.children).find((c) => c.remaining !== undefined)
        const remaining = strip.remaining
        wait(1300)
        compare(card.countdown, left)
        compare(strip.remaining, remaining)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Left)
        compare([player.played, player.nextDismissed], [0, false])
        osd.pictureShown = false
        tryCompare(card, "opacity", 1)
        tryCompare(card, "countdown", left - 1)
    }
    function test_theSecondButton() {
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        verify(player.nextDismissed)
        verify(!card.visible)
        verify(!osd.shown)
        verify(player.activeFocus)
        mpv.position = 0
        player.nextDismissed = false
        mpv.position = 101
        tryVerify(function() { return card.hasFocus })
        keyClick(Qt.Key_Return)
        compare(player.played, 1)
    }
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
        mpv.position = 0
        mpv.position = 101
        verify(!card.asking)
        verify(card.counting)
    }
    function test_stillWatchingAtTheEnd() {
        player.nobodyThere = true
        player.askAtEnd = true
        tryVerify(function() { return card.hasFocus })
        verify(card.asking)
    }
    function test_notFromTheControls() {
        player.showOsd("controls")
        mpv.position = 101
        wait(50)
        verify(!card.hasFocus)
        verify(osd.activeFocus)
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
