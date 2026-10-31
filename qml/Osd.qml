import QtQuick

// Bottom overlay: title, seek bar with chapter ticks, time and a row of
// quick actions reachable with Up/Down (so a basic remote can do everything).
Item {
    id: osd
    property var mpv
    property string title
    property string subtitle
    property bool shown: false
    property bool hasNext: false
    property real seekPreview: -1      // position shown while scrubbing
    readonly property bool controlsFocused: controls.activeFocus
    signal action(string key)

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 180 } }

    function focusControls() { controls.currentIndex = 0; controls.forceActiveFocus() }
    function releaseControls() { controls.focus = false }

    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.px(120)
        gradient: Gradient {
            GradientStop { position: 0; color: "#B3000000" }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    Column {
        anchors { left: parent.left; leftMargin: Theme.gutter; top: parent.top; topMargin: Theme.px(28) }
        Text {
            text: osd.title
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            font.weight: Font.Bold
        }
        Text {
            text: osd.subtitle
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
        }
    }
    Column {
        anchors { right: parent.right; rightMargin: Theme.gutter; top: parent.top; topMargin: Theme.px(28) }
        Text {
            anchors.right: parent.right
            text: Qt.formatTime(clock.now, "hh:mm")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            Timer { id: clock; property date now: new Date(); interval: 10000; running: osd.visible; repeat: true; triggeredOnStart: true; onTriggered: now = new Date() }
        }
        Text {
            anchors.right: parent.right
            visible: osd.mpv && osd.mpv.duration > 0
            text: osd.mpv ? qsTr("Ends at %1").arg(Qt.formatTime(new Date(clock.now.getTime() + (osd.mpv.duration - osd.mpv.position) * 1000 / Math.max(0.1, osd.mpv.speed)), "hh:mm")) : ""
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
        }
    }

    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.px(200)
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: "#D9000000" }
        }
    }

    Item {
        id: bar
        anchors { left: parent.left; right: parent.right; bottom: controls.top; leftMargin: Theme.gutter; rightMargin: Theme.gutter; bottomMargin: Theme.px(22) }
        height: Theme.px(30)
        readonly property real dur: osd.mpv ? osd.mpv.duration : 0
        readonly property real pos: osd.seekPreview >= 0 ? osd.seekPreview : (osd.mpv ? osd.mpv.position : 0)

        Text {
            id: posText
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: Theme.formatTime(bar.pos)
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.features: { "tnum": 1 }
        }
        Text {
            id: durText
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: "-" + Theme.formatTime(bar.dur - bar.pos)
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.features: { "tnum": 1 }
        }
        Rectangle {
            id: track
            anchors { left: posText.right; right: durText.left; leftMargin: Theme.px(16); rightMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
            height: Theme.px(5)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.25)
            Rectangle {
                width: bar.dur > 0 ? parent.width * Math.min(1, bar.pos / bar.dur) : 0
                height: parent.height
                radius: height / 2
                color: Theme.accent
            }
            Repeater {
                model: osd.mpv ? osd.mpv.chapters : []
                Rectangle {
                    visible: bar.dur > 0 && modelData.time > 1
                    x: parent.width * modelData.time / Math.max(1, bar.dur) - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.px(3); height: Theme.px(11)
                    color: "#CCFFFFFF"
                }
            }
            Rectangle {
                x: (bar.dur > 0 ? parent.width * Math.min(1, bar.pos / bar.dur) : 0) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.px(16); height: width; radius: width / 2
                color: Theme.text
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -Theme.px(10)
                onClicked: (m) => osd.mpv.seek(bar.dur * Math.max(0, Math.min(1, (m.x - Theme.px(10)) / track.width)), true)
            }
        }
    }

    ListView {
        id: controls
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(28) }
        width: parent.width - Theme.gutter * 2
        height: Theme.px(44)
        orientation: ListView.Horizontal
        spacing: Theme.px(10)
        interactive: false
        model: {
            var m = [
                { key: "pause", text: osd.mpv && osd.mpv.paused ? qsTr("Play") : qsTr("Pause"), icon: osd.mpv && osd.mpv.paused ? "▶" : "❚❚" },
                { key: "subs", text: qsTr("Subtitles"), icon: "CC" },
                { key: "audio", text: qsTr("Audio"), icon: "♪" },
            ]
            if (osd.mpv && osd.mpv.chapters.length > 1)
                m.push({ key: "chapter", text: qsTr("Next chapter"), icon: "»" })
            if (osd.hasNext)
                m.push({ key: "next", text: qsTr("Next episode"), icon: "▶▶" })
            m.push({ key: "exit", text: qsTr("Exit"), icon: "✕" })
            return m
        }
        delegate: Button {
            text: modelData.text
            icon: modelData.icon
            focus: ListView.isCurrentItem
            opacity: controls.activeFocus ? 1 : 0.7
            onActivated: osd.action(modelData.key)
        }
    }
}
