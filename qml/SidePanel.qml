import QtQuick

// The video is not dimmed, so changes show as they are made.
FocusScope {
    id: root
    property bool open: false
    property bool inline: false
    property string title
    property real bodyHeight: -1
    // A row reaches pad(14) past its text.
    readonly property int textEdge: Theme.gap(28)
    signal dismissRequested()
    default property alias content: body.data

    readonly property real maxHeight: inline ? Math.round(Window.height * 0.9) : Math.min(Math.round(parent.height * 0.72), Theme.px(600))
    width: inline ? parent.width : Math.min(Theme.px(440), Math.round(parent.width * 0.36))
    height: bodyHeight < 0 ? maxHeight : Math.min(maxHeight, body.y + bodyHeight + Theme.px(20))
    Behavior on height { enabled: root.open && root.opacity === 1; NumberAnimation { duration: Theme.move(Theme.dur.change); easing.type: Easing.OutCubic } }
    x: inline ? 0 : parent.width - width - Theme.gutter
    y: inline ? 0 : parent.height - height - Theme.px(32)
    transformOrigin: Item.BottomRight
    opacity: open || inline ? 1 : 0
    scale: open || inline || Theme.reduceMotion ? 1 : 0.96
    visible: opacity > 0
    Fade on opacity { duration: root.open ? Theme.dur.enter : Theme.dur.exit }
    Behavior on scale { NumberAnimation { duration: root.open ? Theme.dur.change : Theme.dur.exit; easing.type: Theme.enterEasing } }
    // Or the parent FocusScope hands it straight back.
    onOpenChanged: {
        if (!open) focus = false
        if (!inline) sounds.play(open ? "menu-open" : "menu-close")
    }

    MouseArea {
        parent: root.parent
        anchors.fill: parent
        z: root.z - 0.5
        visible: root.open && !root.inline
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: root.dismissRequested()
        onWheel: (w) => w.accepted = true
    }

    // A click on the video pauses, the wheel changes volume.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        hoverEnabled: true
        onWheel: (w) => w.accepted = true
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.shape.lg
        visible: !root.inline
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.96)
    }

    property string page: "root"
    property string pageTitle: title
    property var pageStack: []
    readonly property int depth: pageStack.length
    property int direction: 1
    property real hintRoom: 0
    property real pageHeight: 0
    function push(name, pageTitleText) {
        pageStack = pageStack.concat([{ name: page, title: pageTitle }])
        pageTitle = pageTitleText
        direction = 1
        page = name
    }
    function pop() {
        if (depth === 0) return false
        const e = pageStack[depth - 1]
        pageStack = pageStack.slice(0, depth - 1)
        pageTitle = e.title
        direction = -1
        page = e.name
        return true
    }
    signal focusPageRequested()
    function resetPages() {
        pageStack = []
        pageTitle = title
        direction = 0
        page = "root"
    }

    property string shownPage: ""
    onPageTitleChanged: if (depth > 0) shownPage = pageTitle
    function focusCrumb() { if (depth > 0) crumbFocus.forceActiveFocus() }
    Item {
        id: heading
        anchors { left: parent.left; leftMargin: root.textEdge; top: parent.top; topMargin: Theme.gap(28) }
        height: rootText.implicitHeight
        readonly property bool deep: root.depth > 0
        property real t: deep ? 1 : 0
        Behavior on t { NumberAnimation { duration: Theme.move(Theme.dur.travel); easing.type: Theme.enterEasing } }

        Rectangle {
            x: -Theme.pad(10)
            y: -Theme.pad(2)
            width: rootText.width + 2 * Theme.pad(10)
            height: rootText.height + 2 * Theme.pad(2)
            radius: Theme.radius
            opacity: heading.t
            visible: opacity > 0
            color: crumbFocus.activeFocus ? Theme.text : crumbMouse.containsMouse ? Theme.fillControl : "transparent"
            MouseArea {
                id: crumbMouse
                anchors.fill: parent
                enabled: heading.deep
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.pop()
            }
        }
        Item {
            id: crumbFocus
            Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) root.pop() }
            Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) root.pop() }
            Keys.onDownPressed: root.focusPageRequested()
        }
        Label {
            id: rootText
            role: "title"
            text: root.title
            color: crumbFocus.activeFocus ? Theme.bg : Qt.tint(Theme.text, Qt.rgba(Theme.textFaint.r, Theme.textFaint.g, Theme.textFaint.b, heading.t))
        }
        Icon {
            x: Math.round(rootText.width + Theme.pad(14) + (1 - heading.t) * Theme.px(16))
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron"
            size: Theme.px(18)
            color: Theme.textFaint
            opacity: heading.t
            visible: opacity > 0
        }
        Label {
            role: "title"
            x: Math.round(rootText.width + Theme.pad(14) + Theme.px(18) + Theme.pad(10) + (1 - heading.t) * Theme.px(24))
            text: root.shownPage
            opacity: heading.t
            visible: opacity > 0
        }
    }

    Item {
        anchors.fill: parent
        clip: true
        Item {
            id: body
            x: root.textEdge - Theme.pad(14)
            y: heading.y + heading.height + Theme.gap(16)
            width: parent.width - 2 * x
            height: parent.height - y - Theme.gap(20)
        }
    }
}
