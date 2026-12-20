import QtQuick

// The player's Audio and Subtitles card: floats at the right, inset from the edges, as tall as its content (at most about 70% of the screen), growing from the buttons at the bottom right. The video is not dimmed, so changes show as they are made.
FocusScope {
    id: root
    property bool open: false
    // Inside a dialog's card (Sort and filter): the card is its background, it fills it and gives its own sounds, and its height is the card's, up to 72% of the window.
    property bool inline: false
    property string title
    // The body's natural height, if the panel knows it (Audio: its rows);
    // -1 keeps the card at its full height.
    property real bodyHeight: -1
    // A click anywhere outside the open panel; each panel closes itself on it.
    signal dismissRequested()
    default property alias content: body.data

    readonly property real maxHeight: Math.min(Math.round((inline ? Window.height : parent.height) * 0.72), Theme.px(600))
    width: inline ? parent.width : Math.min(Theme.px(440), Math.round(parent.width * 0.36))
    height: bodyHeight < 0 ? maxHeight : Math.min(maxHeight, body.y + bodyHeight + Theme.px(20))
    // Content changes (another tab, results arriving) resize it smoothly;
    // it opens at its size, without growing into it.
    Behavior on height { enabled: root.open && root.opacity === 1; NumberAnimation { duration: Theme.move(Theme.dur.change); easing.type: Easing.OutCubic } }
    x: inline ? 0 : parent.width - width - Theme.gutter
    y: inline ? 0 : parent.height - height - Theme.px(32)
    // Grows from its bottom-right corner, towards the buttons it came from;
    // closing is a quicker fade.
    transformOrigin: Item.BottomRight
    opacity: open || inline ? 1 : 0
    scale: open || inline || Theme.reduceMotion ? 1 : 0.96
    visible: opacity > 0
    Fade on opacity { duration: root.open ? Theme.dur.enter : Theme.dur.exit }
    Behavior on scale { NumberAnimation { duration: root.open ? Theme.dur.change : Theme.dur.exit; easing.type: Theme.enterEasing } }
    // Drop focus when closing, otherwise the parent FocusScope would hand
    // focus straight back to us.
    onOpenChanged: {
        if (!open) focus = false
        if (!inline) sounds.play(open ? "menu-open" : "menu-close")
    }

    // Clicks outside the open panel close it (the catcher covers the rest of
    // the screen just below the panel).
    MouseArea {
        parent: root.parent
        anchors.fill: parent
        z: root.z - 0.5
        visible: root.open && !root.inline
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: root.dismissRequested()
        onWheel: (w) => w.accepted = true
    }

    // Swallow every click, scroll and hover on the panel so nothing reaches
    // the video underneath (a click there pauses, the wheel changes volume).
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

    // Pages: the panel starts on "root"; push() opens a page that slides in from the right, pop() goes back. The title shows where you are: a back chip, the page before, then this page.
    property string page: "root"
    property string pageTitle: title
    property var pageStack: []          // the pages below this one: [{ name, title }]
    readonly property int depth: pageStack.length
    property int direction: 1           // which way the last page change went: 1 deeper, -1 back, 0 none
    property real hintRoom: 0           // the bottom of the card the hint bar takes, while it shows
    property real pageHeight: 0         // what the page on show needs (its PanelPage `wanted`)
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
    // The panel gives the page on show its focus (its list); the breadcrumb asks for it back with ▼.
    signal focusPageRequested()
    function resetPages() {
        pageStack = []
        pageTitle = title
        direction = 0
        page = "root"
    }

    // The title follows the pages: on a page below the root, the root title turns faint, becomes the breadcrumb that goes back (click it, or ▲ from the first row and A), and "› Track" slides in after it. Going back plays it in reverse. Two levels at most.
    property string shownPage: ""       // the page title while it is on show, kept while it fades out
    onPageTitleChanged: if (depth > 0) shownPage = pageTitle
    function focusCrumb() { if (depth > 0) crumbFocus.forceActiveFocus() }
    Item {
        id: heading
        anchors { left: parent.left; leftMargin: Theme.gap(28); top: parent.top; topMargin: Theme.gap(28) }
        height: rootText.implicitHeight
        readonly property bool deep: root.depth > 0
        // 0 on the root page, 1 on a page below it; everything else follows this one value.
        property real t: deep ? 1 : 0
        Behavior on t { NumberAnimation { duration: Theme.move(Theme.dur.travel); easing.type: Theme.enterEasing } }

        // The breadcrumb's highlight: lit while it has focus, light under the mouse. It reaches past the text so the letters keep their place.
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

    // Pages slide inside this clip, so one that leaves stays within the card.
    Item {
        anchors.fill: parent
        clip: true
        Item {
            id: body
            x: Theme.gap(20)
            y: heading.y + heading.height + Theme.gap(16)
            width: parent.width - 2 * Theme.gap(20)
            height: parent.height - y - Theme.gap(20)
        }
    }
}
