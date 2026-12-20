import QtQuick
import QtTest
import KinazalaUnderTest

// What More... offers on a title: Refresh info for a matched title while TMDB works.
TestCase {
    name: "TitleMenu"
    width: 200
    height: 200
    visible: true
    when: windowShown

    TitleActions { id: actions }

    function init() {
        library.calls = []
        library.tmdbKeyStatus = "valid"
    }
    function texts(d) { return actions.moreItems("movie", 7, d).map(function(c) { return c.text }) }

    function test_refreshForMatched() {
        verify(texts({ title: "Heat", matched: true }).indexOf("Refresh info") >= 0)
        verify(texts({ title: "Heat", matched: false }).indexOf("Refresh info") < 0)
    }
    function test_noRefreshWithoutWorkingKey() {
        library.tmdbKeyStatus = "offline"
        verify(texts({ title: "Heat", matched: true }).indexOf("Refresh info") < 0)
    }
    function test_refreshAsks() {
        const items = actions.moreItems("movie", 7, { title: "Heat", matched: true })
        items.find(function(c) { return c.text === "Refresh info" }).action()
        compare(library.calls, ["refreshTitle movie 7"])
    }
}
