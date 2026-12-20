pragma Singleton
import QtQuick

// Pictures the app has shown stay decoded, as a browser keeps its images: shown again (a narrower search, back from a title
// page, scrolling back), they are there in the same frame, with no placeholder. Qt keeps a decoded picture while an Image
// holds it, and only about 2 MB of pictures nothing holds; so this holds the recent ones, newest last, up to `budget`.
// A picture is found by its address, the size asked for and how it fills its box: keep() takes the same width and height
// (-1: not set) and fillMode as the Image that showed it; another fillMode is another picture to Qt. Main sets `holder`, an item in the window for the held Images to live in.
QtObject {
    id: keeper
    property Item holder: null
    property real budget: 256 * 1024 * 1024   // bytes of decoded pictures
    readonly property int count: order.length
    property real used: 0

    property var held: ({})      // key -> { item, cost }
    property var order: []       // keys, oldest first

    // Two forms, as a picture is found by the exact size asked for: a width only (covers, stills, backdrops) is not the
    // same request as a width with height -1.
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

    // w and h exactly as the Image was given them, whole pixels (see Theme.coverDecodeWidth).
    function keyFor(url, w, h, fill) { return url + "|" + w + "x" + h + "|" + (fill || Image.Stretch) }
    function has(url, w, h, fill) { return held[keyFor(url, w, h, fill)] !== undefined }
    // A picture was shown: hold it, or make it the newest if held already.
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
    // The title page's cover (Details) is decoded at this width. It loads in the background, so it is decoded ahead while
    // focus rests on a title (Home, Search): the page then shows it in its first frame.
    readonly property int pageCoverWidth: 342
    function keepPageCover(card) {
        if (card && card.type === "movie" && card.poster) keep(card.poster, pageCoverWidth, -1, Image.PreserveAspectCrop)
    }
    // Pictures on screen still loading (covers, backdrops, logos; not the ones decoded ahead). At start the window waits
    // for none (Main), so it opens on finished pictures instead of placeholders.
    property int pending: 0
    // An on-screen Image's status changed (it declares `property bool counted`): counted while loading, held once shown.
    function shown(img, w, h) {
        const loading = img.status === Image.Loading
        if (loading !== img.counted) { img.counted = loading; pending += loading ? 1 : -1 }
        if (img.status === Image.Ready) keep(img.source, w, h, img.fillMode)
    }
    function costed(key, cost) {
        const e = held[key]
        if (!e || e.cost > 0) return
        e.cost = cost
        used += cost
        // The oldest go first; the newest stays even when it alone is over the budget.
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
