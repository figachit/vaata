import QtQuick
import QtTest
import AppUnderTest

// Every control in the gallery, at each interface size: no text is cut, squeezed, or drawn over another (LayoutAudit).
TestCase {
    id: tc
    name: "Layout"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    Component { id: galleryComp; Gallery { width: tc.width; height: tc.height } }
    function cleanup() { Theme.textScale = 1 }

    // The scales DisplayInfo::textScaleFor gives.
    function test_gallery_data() { return [0.9, 1, 1.1, 1.2, 1.3].map(s => ({ tag: "text " + s, scale: s })) }
    function test_gallery(data) {
        Theme.textScale = data.scale
        const g = createTemporaryObject(galleryComp, tc)
        verify(g)
        wait(500)   // the fades and springs of the first layout
        compare(audit.run(g), [])
    }

    // A long value leaves the description a sliver, as the audio panel's single track once did: the audit has to see it.
    Component { id: rowComp; SettingRow { width: 420; label: "Audio track"; detail: "EAC3 5.1, external, default"
            value: "English, Some.Movie.2020.1080p.BluRay.x264-RELEASEGROUP" } }
    function test_seesASqueezedDescription() {
        const row = createTemporaryObject(rowComp, tc)
        wait(50)
        const found = audit.run(row)
        compare(found.length, 1, found.join("; "))
        verify(found[0].indexOf("squeezed") >= 0, found[0])
    }
}
