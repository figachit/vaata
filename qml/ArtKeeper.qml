pragma Singleton
import QtQuick

// Qt keeps only about 2 MB of pictures that no Image holds, so this holds the recent ones. keep() needs the very same
// size and fillMode, or Qt sees another picture.
QtObject {
    id: keeper
    property Item holder: null
    property real budget: 256 * 1024 * 1024
    readonly property int count: order.length
    property real used: 0

    property var held: ({})
    property var order: []

    // A width alone is not the same request to Qt as a width with height -1.
    component Held: Image {   // never on screen
        property string key
        readonly property real cost: implicitWidth * implicitHeight * 4 * Screen.devicePixelRatio * Screen.devicePixelRatio
        property int fill: Image.Stretch
        fillMode: fill
        asynchronous: true
        visible: false
        onStatusChanged: {
            if (status === Image.Ready) keeper.costed(key, cost)
            else if (status === Image.Error) keeper.drop(key)
        }
    }
    property Component widthComp: Component { Held { property real w; sourceSize.width: w } }
    property Component sizeComp: Component { Held { property real w; property real h; sourceSize.width: w; sourceSize.height: h } }

    function keyFor(url, w, h, fill) { return url + "|" + w + "x" + h + "|" + (fill || Image.Stretch) }
    function has(url, w, h, fill) { return held[keyFor(url, w, h, fill)] !== undefined }
    function keep(url, w, h, fill) {
        const s = String(url)
        if (!holder || s === "") return
        const key = keyFor(s, w, h, fill)
        const f = fill || Image.Stretch
        const i = order.indexOf(key)
        if (i >= 0) {
            order.splice(i, 1)
            order.push(key)
            return
        }
        const item = h < 0 ? widthComp.createObject(holder, { key: key, w: w, fill: f, source: s })
                           : sizeComp.createObject(holder, { key: key, w: w, h: h, fill: f, source: s })
        held[key] = { item: item, cost: 0 }
        order = order.concat([key])
        if (item.status === Image.Ready) costed(key, item.cost) // qmllint disable missing-property
    }
    // Decoded ahead while focus rests on a title, so its page has the cover in the first frame.
    readonly property int pageCoverWidth: 342
    function keepPageCover(card) {
        if (card && card.type === "movie" && card.poster) keep(card.poster, pageCoverWidth, -1, Image.PreserveAspectCrop)
    }
    property int pending: 0
    function shown(img, w, h) {
        const loading = img.status === Image.Loading
        if (loading !== img.counted) { img.counted = loading; pending += loading ? 1 : -1 }
        if (img.status === Image.Ready && img.cache) keep(img.source, w, h, img.fillMode)
    }
    function costed(key, cost) {
        const e = held[key]
        if (!e || e.cost > 0) return
        e.cost = cost
        used += cost
        while (used > budget && order.length > 1) drop(order[0])
    }
    function drop(key) {
        const e = held[key]
        if (!e) return
        used -= e.cost
        e.item.destroy()
        delete held[key]
        const i = order.indexOf(key)
        if (i >= 0) { order.splice(i, 1); order = order.slice() }
    }
    function clear() {
        while (order.length) drop(order[0])
        used = 0
    }
}
