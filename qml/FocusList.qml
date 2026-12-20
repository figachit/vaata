import QtQuick

// A list whose view follows the focused item: the item glides into the list's range (each list sets its own
// preferredHighlightBegin and End) in `travel` ms, cut with Reduce motion, since it travels. `jumping` puts it there at
// once (Theme.placeAt, Theme.toStart).
ListView {
    property int travel: Theme.dur.cursor
    property bool jumping: false
    highlightRangeMode: ListView.ApplyRange
    highlightMoveDuration: jumping ? 0 : Theme.move(travel)
}
