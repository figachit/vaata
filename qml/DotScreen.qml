import QtQuick

Item {
    id: root
    // Rests after a while: an endless animation keeps the render loop busy.
    property bool running: visible && !Theme.reduceMotion && !settled
    property bool settled: false
    property string style: "ripple"
    readonly property bool quiet: style === "quiet"
    property real time: 7
    onVisibleChanged: if (visible) settled = false
    Timer { interval: 45000; running: root.visible; onTriggered: root.settled = true }
    clip: true

    // Whole device pixels keep the dots round and even.
    readonly property real ratio: Screen.devicePixelRatio
    // The shader's clock: 1.5 (quiet) or 0.5 (ripple) units a second, to a far end.
    readonly property real msPerUnit: quiet ? 667 : 2000
    readonly property real endTime: 10000
    NumberAnimation on time { running: root.running; from: root.time; to: root.endTime; duration: (root.endTime - root.time) * root.msPerUnit }

    ShaderEffect {
        anchors.fill: parent
        property real t: root.time
        property real size: Math.max(3, Math.round(Theme.px(5) * root.ratio))
        property real mode: root.quiet ? 1 : 0
        property size res: Qt.size(width * root.ratio, height * root.ratio)
        property color c0: root.quiet ? "#0d0f16" : "#0b0b1c"
        property color c1: root.quiet ? "#1c2233" : "#4a1a6e"
        property color c2: root.quiet ? "#4d5b80" : "#1f7fc0"
        property color c3: root.quiet ? "#b9c8ea" : "#bff4ff"
        fragmentShader: "qrc:/shaders/dots.frag.qsb"
    }
}
