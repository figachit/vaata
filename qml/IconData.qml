pragma Singleton
import QtQuick

// The vector data behind Icon and Illustration, in one place: as a property
// of each Icon it was built again for every instance (one per button, badge
// and keyboard key).
QtObject {
    // Tabler Icons (MIT, licenses/tabler-icons.txt; https://tabler.io/icons,
    // v3.50.0): their outline set
    // is drawn on this same 24×24 grid with a 2 px round stroke, so the
    // paths go in as they are; `f` ones are from the filled set.
    readonly property var icons: ({
        "search":      { s: "M3 10a7 7 0 1 0 14 0a7 7 0 1 0 -14 0 M21 21l-6 -6" },  // search
        "settings":    { s: "M10.325 4.317c.426 -1.756 2.924 -1.756 3.35 0a1.724 1.724 0 0 0 2.573 1.066c1.543 -.94 3.31 .826 2.37 2.37a1.724 1.724 0 0 0 1.065 2.572c1.756 .426 1.756 2.924 0 3.35a1.724 1.724 0 0 0 -1.066 2.573c.94 1.543 -.826 3.31 -2.37 2.37a1.724 1.724 0 0 0 -2.572 1.065c-.426 1.756 -2.924 1.756 -3.35 0a1.724 1.724 0 0 0 -2.573 -1.066c-1.543 .94 -3.31 -.826 -2.37 -2.37a1.724 1.724 0 0 0 -1.065 -2.572c-1.756 -.426 -1.756 -2.924 0 -3.35a1.724 1.724 0 0 0 1.066 -2.573c-.94 -1.543 .826 -3.31 2.37 -2.37c1 .608 2.296 .07 2.572 -1.065 M9 12a3 3 0 1 0 6 0a3 3 0 0 0 -6 0" },  // settings
        "back":        { s: "M5 12l14 0 M5 12l6 6 M5 12l6 -6" },  // arrow-left
        // The keyboard's keys: Tabler's own, on its grid. The shift arrow is filled while shift is on.
        "shift":       { s: "M9 20v-8h-3.586a1 1 0 0 1 -.707 -1.707l6.586 -6.586a1 1 0 0 1 1.414 0l6.586 6.586a1 1 0 0 1 -.707 1.707h-3.586v8a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1z" },  // arrow-big-up
        "shiftOn":     { s: "M9 20v-8h-3.586a1 1 0 0 1 -.707 -1.707l6.586 -6.586a1 1 0 0 1 1.414 0l6.586 6.586a1 1 0 0 1 -.707 1.707h-3.586v8a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1z", f: "M9 20v-8h-3.586a1 1 0 0 1 -.707 -1.707l6.586 -6.586a1 1 0 0 1 1.414 0l6.586 6.586a1 1 0 0 1 -.707 1.707h-3.586v8a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1z" },
        "arrowLeft":   { s: "M5 12l14 0 M5 12l6 6 M5 12l6 -6" },  // arrow-left
        "arrowRight":  { s: "M5 12l14 0 M13 18l6 -6 M13 6l6 6" },  // arrow-right
        "backspace":   { s: "M20 6a1 1 0 0 1 1 1v10a1 1 0 0 1 -1 1h-11l-5 -6l5 -6h11 M12 10l4 4 M16 10l-4 4" },  // backspace
        "space":       { s: "M4 11v3a1 1 0 0 0 1 1h16a1 1 0 0 0 1 -1v-3" },  // space
        "close":       { s: "M18 6l-12 12 M6 6l12 12" },  // x
        "play":        { f: "M6 4v16a1 1 0 0 0 1.524 .852l13 -8a1 1 0 0 0 0 -1.704l-13 -8a1 1 0 0 0 -1.524 .852z" },  // player-play
        "pause":       { f: "M9 4h-2a2 2 0 0 0 -2 2v12a2 2 0 0 0 2 2h2a2 2 0 0 0 2 -2v-12a2 2 0 0 0 -2 -2z M17 4h-2a2 2 0 0 0 -2 2v12a2 2 0 0 0 2 2h2a2 2 0 0 0 2 -2v-12a2 2 0 0 0 -2 -2z" },  // player-pause
        "fit":         { s: "M3 7a2 2 0 0 1 2 -2h14a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-10 M7 12v-3h3 M17 12v3h-3" },  // aspect-ratio
        "fill":        { s: "M16 4l4 0l0 4 M14 10l6 -6 M8 20l-4 0l0 -4 M4 20l6 -6 M16 20l4 0l0 -4 M14 14l6 6 M8 4l-4 0l0 4 M4 4l6 6" },  // arrows-maximize
        "stepLeft":    { s: "M15 6l-6 6l6 6" },  // chevron-left
        "stepRight":   { s: "M9 6l6 6l-6 6" },  // chevron-right
        "trash":       { s: "M4 7l16 0 M10 11l0 6 M14 11l0 6 M5 7l1 12a2 2 0 0 0 2 2h8a2 2 0 0 0 2 -2l1 -12 M9 7v-3a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v3" },  // trash
        "back30":      { s: "M7 9l-3 -3l3 -3 M15.997 17.918a6.002 6.002 0 0 0 -.997 -11.918h-11 M6 14h2a1.5 1.5 0 0 1 0 3h-1h1a1.5 1.5 0 0 1 0 3h-2 M11 15.5v3a1.5 1.5 0 0 0 3 0v-3a1.5 1.5 0 0 0 -3 0" },  // rewind-backward-30
        "fwd30":       { s: "M17 9l3 -3l-3 -3 M8 17.918a5.997 5.997 0 0 1 -5 -5.918a6 6 0 0 1 6 -6h11 M10 14h2a1.5 1.5 0 0 1 0 3h-1h1a1.5 1.5 0 0 1 0 3h-2 M15 15.5v3a1.5 1.5 0 0 0 3 0v-3a1.5 1.5 0 0 0 -3 0" },  // rewind-forward-30
        "restart":     { s: "M4.05 11a8 8 0 1 1 .5 4m-.5 5v-5h5" },  // rotate-clockwise
        "chapterPrev": { s: "M18 6l-6 6l6 6 M6 5v14" },  // chevron-left-pipe
        "chapterNext": { s: "M6 6l6 6l-6 6 M18 5v14" },  // chevron-right-pipe
        "prevEpisode": { f: "M21 5v14a1 1 0 0 1 -1.504 .864l-12 -7a1 1 0 0 1 0 -1.728l12 -7a1 1 0 0 1 1.504 .864z M4 4a1 1 0 0 0 -.993 .883l-.007 .117v14a1 1 0 0 0 1.993 .117l.007 -.117v-14a1 1 0 0 0 -1 -1z" },  // player-skip-back
        "nextEpisode": { f: "M3 5v14a1 1 0 0 0 1.504 .864l12 -7a1 1 0 0 0 0 -1.728l-12 -7a1 1 0 0 0 -1.504 .864z M20 4a1 1 0 0 1 .993 .883l.007 .117v14a1 1 0 0 1 -1.993 .117l-.007 -.117v-14a1 1 0 0 1 1 -1z" },  // player-skip-forward
        "subtitles":   { s: "M18 5a3 3 0 0 1 3 3v8a3 3 0 0 1 -3 3h-12a3 3 0 0 1 -3 -3v-8a3 3 0 0 1 3 -3l12 0 M7 15h5 M15 15h2 M17 12h-3 M11 12h-1" },  // subtitles
        "audio":       { s: "M4 10.5v3 M8 7v10 M12 8v8 M16 4v16 M20 10v4" },  // waveform
        "volume":      { s: "M15 8a5 5 0 0 1 0 8 M17.7 5a9 9 0 0 1 0 14 M6 15h-2a1 1 0 0 1 -1 -1v-4a1 1 0 0 1 1 -1h2l3.5 -4.5a.8 .8 0 0 1 1.5 .5v14a.8 .8 0 0 1 -1.5 .5l-3.5 -4.5" },  // volume
        "volumeLow":   { s: "M15 8a5 5 0 0 1 0 8 M6 15h-2a1 1 0 0 1 -1 -1v-4a1 1 0 0 1 1 -1h2l3.5 -4.5a.8 .8 0 0 1 1.5 .5v14a.8 .8 0 0 1 -1.5 .5l-3.5 -4.5" },  // volume-2
        "mute":        { s: "M6 15h-2a1 1 0 0 1 -1 -1v-4a1 1 0 0 1 1 -1h2l3.5 -4.5a.8 .8 0 0 1 1.5 .5v14a.8 .8 0 0 1 -1.5 .5l-3.5 -4.5 M16 10l4 4m0 -4l-4 4" },  // volume-3
        "chevronDown": { s: "M6 9l6 6l6 -6" },  // chevron-down
        "chevron":     { s: "M9 6l6 6l-6 6" },  // chevron-right
        "check":       { s: "M5 12l5 5l10 -10" },  // check
        "heart":       { f: "M6.979 3.074a6 6 0 0 1 4.988 1.425l.037 .033l.034 -.03a6 6 0 0 1 4.733 -1.44l.246 .036a6 6 0 0 1 3.364 10.008l-.18 .185l-.048 .041l-7.45 7.379a1 1 0 0 1 -1.313 .082l-.094 -.082l-7.493 -7.422a6 6 0 0 1 3.176 -10.215z" },  // heart
        "edit":        { s: "M4 20h4l10.5 -10.5a2.828 2.828 0 1 0 -4 -4l-10.5 10.5v4 M13.5 6.5l4 4" },  // pencil
        "paste":       { s: "M9 5h-2a2 2 0 0 0 -2 2v12a2 2 0 0 0 2 2h10a2 2 0 0 0 2 -2v-12a2 2 0 0 0 -2 -2h-2 M9 5a2 2 0 0 1 2 -2h2a2 2 0 0 1 2 2a2 2 0 0 1 -2 2h-2a2 2 0 0 1 -2 -2" },  // clipboard
        "folder":      { s: "M5 4h4l3 3h7a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-11a2 2 0 0 1 2 -2" },  // folder
        "home":        { s: "M5 12l-2 0l9 -9l9 9l-2 0 M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2 -2v-7 M9 21v-6a2 2 0 0 1 2 -2h2a2 2 0 0 1 2 2v6" },  // home
        "arrowUp":     { s: "M12 5l0 14 M18 11l-6 -6l-6 6" },  // arrow-up
        // Ours, drawn on the same grid: a drive (SD card, USB disk).
        "drive":       { s: "M3 7a2 2 0 0 1 2 -2h14a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2l0 -10 M7 15l.01 0 M11 15l2 0" },
        // Tabler server: a network share.
        "network":     { s: "M3 7a3 3 0 0 1 3 -3h12a3 3 0 0 1 3 3v2a3 3 0 0 1 -3 3h-12a3 3 0 0 1 -3 -3l0 -2 M3 15a3 3 0 0 1 3 -3h12a3 3 0 0 1 3 3v2a3 3 0 0 1 -3 3h-12a3 3 0 0 1 -3 -3l0 -2 M7 8l0 .01 M7 16l0 .01" },  // server
        "gamepad":     { s: "M2 8a2 2 0 0 1 2 -2h16a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2l0 -8 M6 12h4 M8 10v4 M15 11l.01 0 M18 13l.01 0" },  // device-gamepad
        "phone":       { s: "M6 5a2 2 0 0 1 2 -2h8a2 2 0 0 1 2 2v14a2 2 0 0 1 -2 2h-8a2 2 0 0 1 -2 -2v-14z M11 4h2 M12 17v.01" },  // device-mobile
        "tv":          { s: "M3 9a2 2 0 0 1 2 -2h14a2 2 0 0 1 2 2v9a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2l0 -9 M16 3l-4 4l-4 -4" },  // device-tv
        "desktop":     { s: "M3 5a1 1 0 0 1 1 -1h16a1 1 0 0 1 1 1v10a1 1 0 0 1 -1 1h-16a1 1 0 0 1 -1 -1l0 -10 M7 20h10 M9 16l-1 4 M15 16l1 4" },  // device-desktop
        "keyboard":    { s: "M2 8a2 2 0 0 1 2 -2h16a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2l0 -8 M6 10l0 .01 M10 10l0 .01 M14 10l0 .01 M18 10l0 .01 M6 14l0 .01 M18 14l0 .01 M10 14l4 .01" },  // keyboard
        "image":       { s: "M15 8h.01 M3 6a3 3 0 0 1 3 -3h12a3 3 0 0 1 3 3v12a3 3 0 0 1 -3 3h-12a3 3 0 0 1 -3 -3v-12 M3 16l5 -5c.928 -.893 2.072 -.893 3 0l5 5 M14 14l1 -1c.928 -.893 2.072 -.893 3 0l3 3" },  // photo
        "film":        { s: "M4 6a2 2 0 0 1 2 -2h12a2 2 0 0 1 2 2v12a2 2 0 0 1 -2 2h-12a2 2 0 0 1 -2 -2l0 -12 M8 4l0 16 M16 4l0 16 M4 8l4 0 M4 16l4 0 M4 12l16 0 M16 8l4 0 M16 16l4 0" },  // movie
        "flask":       { s: "M9 3l6 0 M10 9l4 0 M10 3v6l-4 11a.7 .7 0 0 0 .5 1h11a.7 .7 0 0 0 .5 -1l-4 -11v-6" },  // flask
        "more":        { s: "M4 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0 M11 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0 M18 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0" },  // dots
        "sliders":     { s: "M12 6a2 2 0 1 0 4 0a2 2 0 1 0 -4 0 M4 6l8 0 M16 6l4 0 M6 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0 M4 12l2 0 M10 12l10 0 M15 18a2 2 0 1 0 4 0a2 2 0 1 0 -4 0 M4 18l11 0 M19 18l1 0" },  // adjustments-horizontal
        "grid":        { s: "M4 5a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v4a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1l0 -4 M14 5a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v4a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1l0 -4 M4 15a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v4a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1l0 -4 M14 15a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v4a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1l0 -4" },  // layout-grid
        // Ours, drawn on the same grid: Tabler has no "carry on playing" arrow.
        "autoplay":   { s: "M20 12 A8 8 0 1 1 15.5 4.8 M15.5 1.5 L15.5 4.8 L12.2 4.8", f: "M10 8.5 L15.5 12 L10 15.5 Z" },
        "stopAfter":  { s: "M20 12 A8 8 0 1 1 15.5 4.8 M15.5 1.5 L15.5 4.8 L12.2 4.8", f: "M9.5 9.5 L14.5 9.5 L14.5 14.5 L9.5 14.5 Z" },
    })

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
}
