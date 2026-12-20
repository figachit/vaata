import QtQuick

// Loading / buffering state for the players: the title's logo (or its name)
// breathes in the middle of the screen.
// - Waits before showing, so short stalls (a seek, a slow read) never flash
//   it: longer while video is playing (`overVideo`), where a stall usually
//   clears by itself, shorter while opening over a black screen. Then fades
//   in, and out a little faster.
// - Over a stalled video frame (`overVideo`) the picture is dimmed so the
//   logo stays readable; over black there is nothing to dim.
Item {
    id: root
    property bool active: false
    property bool overVideo: false
    property string title
    property string logo
    property int openDelay: 600
    property int bufferDelay: 1000

    anchors.fill: parent
    property bool shown: false
    Timer { id: delayTimer; interval: root.overVideo ? root.bufferDelay : root.openDelay; onTriggered: root.shown = true }
    onActiveChanged: {
        if (active) delayTimer.restart()
        else { delayTimer.stop(); shown = false }
    }
    Component.onCompleted: if (active) delayTimer.restart()

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Fade on opacity { duration: root.shown ? Theme.dur.fadeSlow : Theme.dur.exit }

    Rectangle {
        anchors.fill: parent
        visible: root.overVideo
        color: "#8C000000"
    }

    TitleLogo {
        id: mark
        anchors.centerIn: parent
        width: Math.min(Math.round(parent.width * 0.6), Theme.px(640))
        maxLogoWidth: width
        maxLogoHeight: Theme.px(200)
        title: root.title
        logo: root.logo
        centered: true
        // Breathes only while on screen; starts from full each time.
        SequentialAnimation on opacity {
            running: root.visible
            loops: Animation.Infinite
            onRunningChanged: if (!running) mark.opacity = 1
            NumberAnimation { from: 1; to: 0.25; duration: Theme.dur.pulse; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.25; to: 1; duration: Theme.dur.pulse; easing.type: Easing.InOutSine }
        }
    }
}
