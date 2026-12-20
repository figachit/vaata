import QtQuick

// How a picture that won't load looks, as a browser shows a broken image: a quiet box with a picture icon. Picture and
// RoundedImage show it unless their owner draws its own (failedLook: false).
Rectangle {
    color: Theme.surface
    Icon {
        anchors.centerIn: parent
        name: "image"
        color: Theme.textFaint
        // A third of the box, at most the size of a button's icon; whole even pixels.
        size: Math.max(2, Math.round(Math.min(Theme.px(32), Math.min(parent.width, parent.height) / 3) / 2) * 2)
    }
}
