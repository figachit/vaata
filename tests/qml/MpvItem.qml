import QtQuick

Item {
    property real position: 0
    property bool paused: false
    property real duration: 0
    property bool buffering: false
    property bool seeking: false
    property bool eof: false
    property var tracks: []
    property var fileTracks: []
    property int fileIndex: 0
    property var chapters: []
    property int chapter: -1
    property string sid: "no"
    property string aid: "no"
    property real subDelay: 0
    property real speed: 1
    property int seeks: 0
    property var props: ({})
    property var loads: []
    property var commands: []
    signal fileLoaded()
    signal endFile(string reason)

    function loadFile(path, start) {
        loads = loads.concat([path + " " + start])
        position = duration = 0
        eof = paused = false
    }
    function stop() { position = duration = 0 }
    function seek(t, absolute) { position = absolute ? t : position + t; ++seeks }
    function togglePause() { paused = !paused }
    function command(args) { commands = commands.concat([args.join(" ")]) }
    function setProp(name, value) {
        props[name] = value
        if (name === "sid" || name === "aid") this[name] = String(value)
        else if (name === "sub-delay") subDelay = value
        else if (name === "speed" || name === "chapter") this[name] = value
    }
    function languageName(code) { return code }
    function trackName(lang, title) { return title || lang }
}
