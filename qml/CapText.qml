import QtQuick

// A Text that centres on its capitals and digits, not on its line box. The line box has room for descenders below the baseline, so text with none (caps, numbers) sits a pixel or two high when centred plainly. Qt draws the baseline on the whole pixel nearest `baselineOffset`, and a capital is a whole number of pixels tall, so both are exact here. The height is even, so a centred Text lands on whole pixels in an even parent. Anchor it with `anchors.verticalCenter` (the offset is ignored by `anchors.centerIn`).
Label {
    id: root
    textFormat: Text.PlainText
    // The drawn height of a capital H, above the baseline (the rectangle's y is negative there).
    TextMetrics { id: cap; font: root.font; text: "H" }
    height: 2 * Math.ceil(implicitHeight / 2)
    // When the capital's height is odd in an even parent, the centre falls between two pixels: take the upper one.
    anchors.verticalCenterOffset: -Math.round(Math.round(root.baselineOffset) + cap.tightBoundingRect.y + cap.tightBoundingRect.height / 2 - root.height / 2)
}
