import QtQuick

Item {
    id: root
    property string title
    property string logo
    property real maxLogoHeight: Theme.px(120)
    property real maxLogoWidth: Theme.px(480)
    property bool raised: false
    property bool centered: false

    // Text ends below its last baseline: a logo leaves the same room, so the two read alike.
    property bool matchTextGap: false
    readonly property real belowBaseline: label.lineCount > 0 ? label.implicitHeight / label.lineCount - label.baselineOffset : 0

    readonly property bool showingLogo: logo !== "" && img.shown
    implicitHeight: showingLogo ? img.paintedHeight + (matchTextGap ? Math.round(belowBaseline) : 0) : label.implicitHeight
    height: implicitHeight

    Picture {
        id: img
        failedLook: false
        width: Math.min(root.width, root.maxLogoWidth)
        height: root.maxLogoHeight
        source: root.logo
        // Logos come up to 2000 px wide.
        decodeWidth: root.maxLogoWidth
        decodeHeight: root.maxLogoHeight
        fillMode: Image.PreserveAspectFit
        x: root.centered ? Math.round((root.width - width) / 2) : 0
        horizontalAlignment: root.centered ? Image.AlignHCenter : Image.AlignLeft
        verticalAlignment: Image.AlignTop
        smooth: true
        mipmap: true
        visible: root.showingLogo
    }
    Label {
        id: label
        role: "display"
        width: root.width
        visible: !root.showingLogo
        text: root.title
        horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
        // Inter's own 1.21 is loose for large text.
        lineHeight: 0.87
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        style: root.raised ? Text.Raised : Text.Normal
        styleColor: Theme.textShadow
    }
}
