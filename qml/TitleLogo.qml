import QtQuick

// A title's logo (from TMDB) in place of its name. The name shows when
// logos are off, there is none, or it hasn't loaded.
Item {
    id: root
    property string title
    property string logo
    property real maxLogoHeight: Theme.px(120)
    property real maxLogoWidth: Theme.px(480)
    property bool raised: false
    property bool centered: false   // centre the logo/name in the width

    // The text ends below its last baseline (descenders, line spacing), so the words above something look further from it than a logo's cut edge does. With this on, a logo leaves the same room below it, and the two read alike.
    property bool matchTextGap: false
    readonly property real belowBaseline: label.lineCount > 0 ? label.implicitHeight / label.lineCount - label.baselineOffset : 0

    readonly property bool showingLogo: logo !== "" && img.status === Image.Ready
    implicitHeight: showingLogo ? img.paintedHeight + (matchTextGap ? Math.round(belowBaseline) : 0) : label.implicitHeight
    height: implicitHeight

    Image {
        id: img
        width: Math.min(root.width, root.maxLogoWidth)
        height: root.maxLogoHeight
        source: root.logo
        // Decoded at most the size of the box it fits in, not the file's full size (logos come up to 2000 px wide).
        sourceSize: Qt.size(Math.ceil(root.maxLogoWidth), Math.ceil(root.maxLogoHeight))
        fillMode: Image.PreserveAspectFit
        x: root.centered ? Math.round((root.width - width) / 2) : 0
        horizontalAlignment: root.centered ? Image.AlignHCenter : Image.AlignLeft
        verticalAlignment: Image.AlignTop
        smooth: true
        mipmap: true
        visible: root.showingLogo
    }
    Text {
        id: label
        width: root.width
        visible: !root.showingLogo
        text: root.title
        horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontDisplay
        font.letterSpacing: Theme.displaySpacing(Theme.fontDisplay)
        // Two-line titles: about 1.05 × the size (Inter's own spacing is 1.21,
        // loose for large text).
        lineHeight: 0.87
        font.weight: Font.Bold
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        style: root.raised ? Text.Raised : Text.Normal
        styleColor: Theme.textShadow
    }
}
