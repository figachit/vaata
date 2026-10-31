import QtQuick

// Backdrop art and description of the focused card.
Item {
    id: root
    property var card: null
    property real infoHeight: height

    // Cross-fade between two images so focus moves don't flash.
    property bool flip: false
    onCardChanged: swapTimer.restart()
    Timer {
        id: swapTimer
        interval: 120
        onTriggered: {
            var src = root.card ? (root.card.fanart || root.card.poster || "") : ""
            var front = root.flip ? b : a
            if (front.source.toString() === src) return
            var back = root.flip ? a : b
            back.source = src
            root.flip = !root.flip
        }
    }

    Image {
        id: a
        anchors { top: parent.top; right: parent.right }
        width: parent.width * 0.72
        height: width * 9 / 16
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 1280
        opacity: !root.flip && status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 450 } }
    }
    Image {
        id: b
        anchors.fill: a
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 1280
        opacity: root.flip && status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 450 } }
    }
    // Fade the art into the background on the left and bottom.
    Rectangle {
        anchors.fill: a
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.bg }
            GradientStop { position: 0.45; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.55) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Rectangle {
        anchors { left: a.left; right: a.right; bottom: a.bottom }
        height: a.height * 0.6
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: Theme.bg }
        }
    }

    Column {
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        width: parent.width * 0.48
        spacing: Theme.px(10)
        visible: root.card !== null

        Text {
            width: parent.width
            text: root.card ? root.card.title : ""
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontHero
            font.weight: Font.Bold
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: {
                if (!root.card) return ""
                var parts = []
                if (root.card.subtitle) parts.push(root.card.subtitle)
                if (root.card.rating > 0) parts.push("★ " + root.card.rating.toFixed(1))
                if (root.card.genres) parts.push(root.card.genres)
                return parts.join("   ·   ")
            }
            color: Theme.accent
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: root.card ? (root.card.overview || "") : ""
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            lineHeight: 1.15
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }
}
