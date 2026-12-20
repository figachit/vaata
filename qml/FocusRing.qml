import QtQuick

// The focus ring of a cover, still or tile: 3 px of the text colour just outside its edge (and one under it), the corners
// following its own (cornerRadius). The owner says when it shows (visible, or opacity for a fade). List rows have theirs in their own
// border (Theme.ringRow), as it blends over the background, not over the row's fill.
Rectangle {
    property real cornerRadius: Theme.coverRadius
    anchors { fill: parent; margins: -Theme.px(3) }
    radius: cornerRadius + Theme.px(3)
    color: "transparent"
    // One pixel more than it shows outside: it reaches under the cover's soft edge (the corner mask is feathered by a
    // pixel), or the backdrop shows through as a thin line between the ring and the cover.
    border.width: Theme.px(3) + Theme.px(1)
    border.color: Theme.text
}
