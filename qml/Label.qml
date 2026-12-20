import QtQuick

// Text in one of the roles of Theme.type (display, page, title, body, caption, caps): the family, size, weight,
// tracking and colour come from the role. Set `color` or `font.weight` only where a state changes them.
Text {
    property string role: "body"
    readonly property var look: Theme.type[role] ?? Theme.type.body
    color: look.color
    font.family: Theme.font
    font.pixelSize: look.size
    font.weight: look.weight
    font.letterSpacing: look.spacing
}
