import QtQuick

// Equal GridView cells: a cover plus one gap, so half a gap lies outside each edge column.
QtObject {
    id: layout
    property real span: 0
    property real left: Theme.gutter
    property bool labels: settings.coverTitles
    readonly property int coverMin: Theme.px(140)
    readonly property int coverMax: Theme.px(180)
    readonly property int minGap: Theme.px(24)
    readonly property int labelHeight: Theme.px(48)

    // A chosen count may go over coverMax, never under coverFloor.
    readonly property int wanted: settings.coverColumns
    readonly property int coverFloor: Theme.px(110)
    readonly property int columns: wanted > 0 ? Math.max(1, Math.min(wanted, Math.floor((span + minGap) / (coverFloor + minGap))))
                                              : Math.max(1, Math.floor((span + minGap) / (coverMin + minGap)))
    readonly property int coverWidth: Math.max(1, Math.floor(Math.min(wanted > 0 ? span : coverMax, (span - minGap * (columns - 1)) / columns)))
    readonly property int coverHeight: Math.round(coverWidth * 1.5)
    // Whole pixels: with a fraction GridView can round down and wrap a column early.
    readonly property int gap: columns > 1 ? Math.max(minGap, Math.floor((span - columns * coverWidth) / (columns - 1))) : minGap
    readonly property int cellWidth: coverWidth + gap
    readonly property int cellHeight: coverHeight + (labels ? labelHeight : 0) + gap
    readonly property real width: cellWidth * columns
    readonly property real x: layout.left - gap / 2 + Math.floor((span + gap - width) / 2)
    readonly property real cardY: gap / 2
}
