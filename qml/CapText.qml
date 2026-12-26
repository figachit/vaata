import QtQuick

// Text centred on its capitals, not its line box: the room for descenders makes caps sit a pixel or two high.
Label {
    id: root
    textFormat: Text.PlainText
    // The drawn height of a capital H; y is negative above the baseline.
    TextMetrics { id: cap; font: root.font; text: "H" }
    height: 2 * Math.ceil(implicitHeight / 2)
    // An odd height falls between two pixels: take the upper one.
    anchors.verticalCenterOffset: -Math.round(Math.round(root.baselineOffset) + cap.tightBoundingRect.y + cap.tightBoundingRect.height / 2 - root.height / 2)
}
