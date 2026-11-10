import QtQuick

// Layout for covers spanning `span` pixels between the gutters. Covers stay between coverMin and coverMax with at least minGap between them: columns are added or dropped to keep that, and the gap grows once covers reach coverMax. Edge columns end exactly at the gutters.
//
// A GridView uses equal cells: each is a cover plus one gap, with half a gap outside each edge column. Place the view at `x` with `width`.
QtObject {
    id: layout
    property real span: 0
    property real left: Theme.gutter            // where the first cover starts, without spare pixels
    property bool labels: settings.coverTitles  // Settings, Titles under covers
    readonly property int coverMin: Theme.px(140)
    readonly property int coverMax: Theme.px(180)
    readonly property int minGap: Theme.px(24)
    // Matches PosterCard's two label lines under the cover.
    readonly property int labelHeight: Theme.px(48)

    readonly property int columns: Math.max(1, Math.floor((span + minGap) / (coverMin + minGap)))
    readonly property int coverWidth: Math.max(1, Math.floor(Math.min(coverMax, (span - minGap * (columns - 1)) / columns)))
    readonly property int coverHeight: Math.round(coverWidth * 1.5)
    // Whole pixels: with fractional cells GridView's own column count
    // (floor(width / cellWidth)) can round down and wrap a column early.
    readonly property int gap: columns > 1 ? Math.max(minGap, Math.floor((span - columns * coverWidth) / (columns - 1))) : minGap
    readonly property int cellWidth: coverWidth + gap
    readonly property int cellHeight: coverHeight + (labels ? labelHeight : 0) + gap
    readonly property real width: cellWidth * columns
    // The few spare pixels left by whole-pixel gaps are split on both sides.
    readonly property real x: layout.left - gap / 2 + Math.floor((span + gap - width) / 2)
    readonly property real cardY: gap / 2   // the cover's top inside its cell
}
