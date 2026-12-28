import QtQuick

Item {
    id: info
    property var page
    property ListView featuredRow
    property bool swapping: false
    height: Math.max(browseAll.implicitHeight, titleInfo.implicitHeight)

    Column {
        id: browseAll
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: Theme.pad(8)
        opacity: info.featuredRow.activeFocus && info.page.onBrowseAll ? info.page.rowIn : 0
        Fade on opacity { duration: Theme.anim; easing: Easing.OutCubic }
        TitleLogo {
            width: parent.width
            title: qsTr("Browse all titles")
            raised: true
        }
        Label {
            role: "body"
            width: parent.width
            text: Theme.countText(info.page.section, info.page.sectionTotal)
            elide: Text.ElideRight
        }
    }

    Column {
        id: titleInfo
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: Theme.pad(8)
        opacity: info.featuredRow.activeFocus && info.page.focusedCard && info.page.infoCard ? info.page.infoIn * info.page.rowIn : 0
        Fade on opacity { enabled: !info.swapping; duration: Theme.anim; easing: Easing.OutCubic }
        transform: Translate { y: (1 - info.page.infoIn) * (Theme.reduceMotion ? 0 : Theme.px(8)) }
        readonly property var c: info.page.infoCard
        TitleLogo {
            width: parent.width
            title: parent.c ? parent.c.title : ""
            logo: parent.c && parent.c.logo ? parent.c.logo : ""
            raised: true
            matchTextGap: true
        }
        Label {
            role: "body"
            width: parent.width
            text: {
                let c = parent.c
                if (!c) return ""
                const first = c.type === "episode" ? c.code + " · " + c.episodeTitle : (c.runtimeText || "")
                return Theme.metaLine(first, c.rating, c.genres)
            }
            textFormat: Text.StyledText
            elide: Text.ElideRight
        }
    }
}
