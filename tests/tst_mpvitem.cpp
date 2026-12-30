#include <QQuickWindow>
#include <QTest>
#include <clocale>
#include <memory>
#include <mpv/client.h>

#include "player/MpvItem.h"

class TstMpvItem : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { std::setlocale(LC_NUMERIC, "C"); } // libmpv requires it

    void mpvLivesUntilBothAreGone_data()
    {
        QTest::addColumn<bool>("windowFirst");
        QTest::newRow("closed page") << false;
        QTest::newRow("closed window") << true;
    }
    void mpvLivesUntilBothAreGone()
    {
        QFETCH(bool, windowFirst);
        QQuickWindow window;
        auto item = std::make_unique<MpvItem>(window.contentItem());
        std::unique_ptr<MpvRenderer> renderer(static_cast<MpvRenderer *>(item->createRenderer()));
        const std::weak_ptr<MpvCore> core = item->core();
        // Told when mpv ends. Ending also waits for it, so a failure may show as a hang.
        mpv_handle *watcher = mpv_create_client(core.lock()->mpv, "watcher");
        QVERIFY(watcher);

        if (windowFirst) {
            renderer.reset();
            item->setPaused(true);
            QTRY_VERIFY(item->paused());
        } else {
            item.reset();
        }
        for (const mpv_event *e = mpv_wait_event(watcher, 0); e->event_id != MPV_EVENT_NONE; e = mpv_wait_event(watcher, 0))
            QVERIFY(e->event_id != MPV_EVENT_SHUTDOWN);
        mpv_destroy(watcher);

        QVERIFY(!core.expired());
        item.reset();
        renderer.reset();
        QVERIFY(core.expired());
    }
};

QTEST_MAIN(TstMpvItem)
#include "tst_mpvitem.moc"
