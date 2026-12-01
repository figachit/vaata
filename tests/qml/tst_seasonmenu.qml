import QtQuick
import QtTest
import KinazalaUnderTest

// What holding a season tab offers: marking that season watched or unwatched.
TestCase {
    id: tc
    name: "SeasonMenu"
    width: 200
    height: 200
    visible: true
    when: windowShown

    TitleActions { id: actions }

    function init() {
        app.confirmTitle = ""
        app.confirmMessage = ""
        library.calls = []
    }
    function texts() { return app.confirmChoices.map(function(c) { return c.text }) }

    function test_menuListsTheAction() {
        actions.seasonMenu(7, "Dark", { season: 1, title: "Season 1", watched: false })
        compare(app.confirmTitle, "Season 1")
        compare(app.confirmMessage, "Dark")
        compare(texts(), ["Mark season watched", "Cancel"])
        compare(app.confirmChoices[1].action, null)
    }
    function test_watchedSeasonOffersUnwatched() {
        actions.seasonMenu(7, "Dark", { season: 2, title: "Season 2", watched: true })
        compare(texts(), ["Mark season unwatched", "Cancel"])
    }
    function test_actionMarks() {
        actions.seasonMenu(7, "Dark", { season: 1, title: "Season 1", watched: false })
        app.confirmChoices[0].action()
        compare(library.calls, ["setSeasonWatched 7 1 true"])
    }
    function test_favoritesHasNoMenu() {
        actions.seasonMenu(7, "Dark", { season: -1, title: "Favorites", watched: false })
        compare(app.confirmTitle, "")
    }
}
