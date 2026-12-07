import QtQuick

// The immersive list's text above its row: the focused tile's title (or
// logo) and facts, or on the Browse all tile what it opens.
Item {
    id: info
    property var page            // Home: counts, focusedCard, infoCard, infoIn, onBrowseAll
    property ListView featuredRow
    property bool swapping: false   // the words are being swapped for a new tile's
    height: Math.max(browseAll.implicitHeight, titleInfo.implicitHeight)

    // Browse all: what the tile opens.
    Column {
        id: browseAll
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: Theme.pad(8)
        opacity: info.featuredRow.activeFocus && info.page.onBrowseAll ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        TitleLogo {
            width: parent.width
            title: qsTr("Browse all titles")
            raised: true
        }
        Text {
            width: parent.width
            text: {
                let c = info.page.counts, p = []
                if (c.movies > 0) p.push(c.movies === 1 ? qsTr("1 movie") : qsTr("%1 movies").arg(c.movies))
                if (c.shows > 0) p.push(c.shows === 1 ? qsTr("1 series") : qsTr("%1 series").arg(c.shows))
                if (c.other > 0) p.push(c.other === 1 ? qsTr("1 other video") : qsTr("%1 other videos").arg(c.other))
                return p.join("   ·   ")
            }
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            elide: Text.ElideRight
        }
    }

    // Title info for the focused tile. It changes when the new
    // backdrop arrives, not when focus moves: the old words fade out
    // quickly, the new ones rise in with the picture.
    Column {
        id: titleInfo
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: Theme.pad(8)
        opacity: info.featuredRow.activeFocus && info.page.focusedCard && info.page.infoCard ? info.page.infoIn : 0
        Behavior on opacity { enabled: !info.swapping; NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        transform: Translate { y: (1 - info.page.infoIn) * (Theme.reduceMotion ? 0 : Theme.px(8)) }
        readonly property var c: info.page.infoCard
        TitleLogo {
            width: parent.width
            title: parent.c ? parent.c.title : ""
            logo: parent.c && parent.c.logo ? parent.c.logo : ""
            raised: true
            matchTextGap: true
        }
        Text {
            width: parent.width
            text: {
                let c = parent.c
                if (!c) return ""
                const first = c.type === "episode" ? c.code + " · " + c.episodeTitle : (c.runtimeText || "")
                return Theme.metaLine(first, c.rating, c.genres)
            }
            // Plain text colour; the accent is kept for the rating
            // (and for actions and progress elsewhere).
            textFormat: Text.StyledText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            elide: Text.ElideRight
        }
    }
}
