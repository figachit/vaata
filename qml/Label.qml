import QtQuick

// Text in one of the roles of Theme.type (display, page, title, body, caption, caps): the family, size, weight,
// tracking and colour come from the role. Set `color` or `font.weight` only where a state changes them. A text with a
// font of its own (a code, a glyph sized to its shape) stays a plain Text marked `// own font: <why>` (tests/repo/test_text.py).
// Its text is shown as it is: names from outside may hold "<b>". A line styled on purpose sets Text.StyledText.
Text {
    property string role: "body"
    // Uppercase, spaced a little apart (section headers, caps buttons, small headings).
    property bool upper: false
    readonly property var look: Theme.type[role] ?? Theme.type.body
    textFormat: Text.PlainText
    color: look.color
    font.family: Theme.font
    font.pixelSize: look.size
    font.weight: look.weight
    font.letterSpacing: upper ? Theme.capsSpacing : look.spacing
    font.capitalization: upper ? Font.AllUppercase : Font.MixedCase
}
