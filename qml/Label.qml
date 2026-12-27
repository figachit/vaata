import QtQuick

// Plain text by default: names from outside may hold "<b>".
Text {
    property string role: "body"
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
