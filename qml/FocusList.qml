import QtQuick

ListView {
    property int travel: Theme.dur.cursor
    property bool jumping: false
    highlightRangeMode: ListView.ApplyRange
    highlightMoveDuration: jumping ? 0 : Theme.move(travel)
}
