import QtQuick
import QtQuick.Shapes

// Spot illustrations for empty and error states: line drawings in the icons'
// style (round strokes), on a 64×64 grid, with one detail in a second colour
// (the accent, or red for errors), over a soft glow of the same colour.
Item {
    id: root
    property string name
    property color tone: Theme.accent      // the detail and the glow
    property real size: Theme.px(112)
    implicitWidth: size
    implicitHeight: size

    // base: drawn in a light line; detail: the coloured part.
    readonly property var drawings: ({
        // A film reel with its strip running out: an empty library.
        "library": {
            base: "M10 32a22 22 0 1 0 44 0a22 22 0 1 0 -44 0 M29 32a3 3 0 1 0 6 0a3 3 0 1 0 -6 0"
                + " M27 19a5 5 0 1 0 10 0a5 5 0 1 0 -10 0 M39 28a5 5 0 1 0 10 0a5 5 0 1 0 -10 0"
                + " M35 42a5 5 0 1 0 10 0a5 5 0 1 0 -10 0 M19 42a5 5 0 1 0 10 0a5 5 0 1 0 -10 0"
                + " M15 28a5 5 0 1 0 10 0a5 5 0 1 0 -10 0",
            detail: "M50 46c4 6 4 10 -2 12h-22"
        },
        // A blank card with a magnifier: nothing found.
        "search": {
            base: "M12 10h24a4 4 0 0 1 4 4v32a4 4 0 0 1 -4 4h-24a4 4 0 0 1 -4 -4v-32a4 4 0 0 1 4 -4z M15 20h18 M15 27h12",
            detail: "M34 40a9 9 0 1 0 18 0a9 9 0 1 0 -18 0 M49.5 46.5l7 7"
        },
        // A heart outline: no favourites.
        "heart": {
            base: "M10 12l3 3 M54 12l-3 3 M32 6v4",
            detail: "M32 52c-16 -10 -22 -18 -20 -27c2 -8 13 -11 20 -3c7 -8 18 -5 20 3c2 9 -4 17 -20 27z"
        },
        // A folder with nothing in it: an empty category.
        "folder": {
            base: "M8 20a4 4 0 0 1 4 -4h12l5 5h23a4 4 0 0 1 4 4v21a4 4 0 0 1 -4 4h-40a4 4 0 0 1 -4 -4z",
            detail: "M26 34h12"
        },
        // A closed eye: no hidden titles.
        "hidden": {
            base: "M8 30c7 10 15 14 24 14s17 -4 24 -14",
            detail: "M14 38l-4 5 M24 43l-2 6 M40 43l2 6 M50 38l4 5"
        },
        // A drive with its plug pulled: a drive that isn't connected.
        "drive": {
            base: "M14 14h36a4 4 0 0 1 4 4v16a4 4 0 0 1 -4 4h-36a4 4 0 0 1 -4 -4v-16a4 4 0 0 1 4 -4z M18 26h6 M32 38v6",
            detail: "M26 50h12v6h-12z M29 56v4 M35 56v4"
        },
        // A film frame with a crack: playback failed.
        "film": {
            base: "M10 14h44v36h-44z M10 21h44 M10 43h44 M16 14v7 M24 14v7 M32 14v7 M40 14v7 M48 14v7"
                + " M16 43v7 M24 43v7 M32 43v7 M40 43v7 M48 43v7",
            detail: "M34 21l-5 8l6 4l-6 10"
        },
        // A document with a question: the file is gone.
        "file": {
            base: "M16 8h22l10 10v36a2 2 0 0 1 -2 2h-30a2 2 0 0 1 -2 -2v-44a2 2 0 0 1 2 -2z M38 8v10h10",
            detail: "M28 30a4 4 0 1 1 6 3.5c-1.5 1 -2 2 -2 3.5 M32 43v.5"
        },
        // A cloud with a line through it: offline.
        "offline": {
            base: "M20 46h25a10 10 0 0 0 1 -20a14 14 0 0 0 -27 -1a10.5 10.5 0 0 0 1 21z",
            detail: "M12 12l40 40"
        },
        // A disk with a warning: the library couldn't be saved.
        "save": {
            base: "M14 10h30l8 8v32a4 4 0 0 1 -4 4h-34a4 4 0 0 1 -4 -4v-36a4 4 0 0 1 4 -4z M20 10v12h20v-12 M20 54v-16h24v16",
            detail: "M32 41v6 M32 51v.5"
        },
        // A speech bubble: no subtitles.
        "subtitles": {
            base: "M10 14h44a4 4 0 0 1 4 4v24a4 4 0 0 1 -4 4h-26l-10 8v-8h-8a4 4 0 0 1 -4 -4v-24a4 4 0 0 1 4 -4z",
            detail: "M18 27h18 M18 34h28"
        },
        // A picture frame: artwork that couldn't load.
        "image": {
            base: "M10 12h44a4 4 0 0 1 4 4v32a4 4 0 0 1 -4 4h-44a4 4 0 0 1 -4 -4v-32a4 4 0 0 1 4 -4z",
            detail: "M12 46l12 -14l9 10l6 -6l11 10 M40 24a4 4 0 1 0 8 0a4 4 0 1 0 -8 0"
        },
    })
    readonly property var d: drawings[name] || drawings["search"]

    // The glow: the tone, fading out from the middle.
    Shape {
        anchors.centerIn: parent
        width: root.size * 1.5
        height: width
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.size * 0.75; centerY: root.size * 0.75; centerRadius: root.size * 0.75
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.18) }
                GradientStop { position: 0.6; color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.05) }
                GradientStop { position: 1; color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0) }
            }
            PathRectangle { width: root.size * 1.5; height: root.size * 1.5 }
        }
    }

    Shape {
        width: 64
        height: 64
        scale: root.size / 64
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Theme.textDim
            strokeWidth: 2.2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.d.base }
        }
        ShapePath {
            strokeColor: root.tone
            strokeWidth: 2.6
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.d.detail }
        }
    }
}
