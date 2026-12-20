#include <QDir>
#include <QFile>
#include <QImage>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

#include "ArtImageProvider.h"
#include "core/AppSettings.h"
#include "core/Library.h"

// image://art URLs in QML: the picture is fetched (here from a folder standing in for TMDB) and decoded at the size asked.
class TstArtProvider : public QObject {
    Q_OBJECT
    QTemporaryDir m_images, m_data;

    // An Image for `source`, once it stops loading. Its status: 1 Ready, 3 Error.
    static int load(QQmlEngine &engine, const QString &source, QSize *size = nullptr)
    {
        QQmlComponent c(&engine);
        c.setData(QStringLiteral("import QtQuick\nImage { sourceSize.width: 100; source: \"%1\" }").arg(source).toUtf8(), {});
        std::unique_ptr<QObject> img(c.create());
        if (!img)
            return -1;
        if (!QTest::qWaitFor([&img]() { return img->property("status").toInt() != 2; }, 5000)) // 2: Loading
            return -2;
        if (size)
            *size = QSize(img->property("implicitWidth").toInt(), img->property("implicitHeight").toInt());
        return img->property("status").toInt();
    }

private slots:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        QDir().mkpath(m_images.filePath("w342"));
        QImage poster(400, 600, QImage::Format_RGB32);
        poster.fill(Qt::red);
        QVERIFY(poster.save(m_images.filePath("w342/p.jpg")));
        qputenv("KINAZALA_TMDB_IMAGE_BASE", QUrl::fromLocalFile(m_images.path()).toString().toUtf8());
    }

    void loadsAndScales()
    {
        AppSettings settings;
        settings.setRoots({});
        Library lib(&settings, m_data.filePath("data"), m_data.filePath("cache"));
        QQmlEngine engine;
        engine.addImageProvider("art", new ArtImageProvider(&lib));
        QSize size;
        QCOMPARE(load(engine, "image://art/items/1/poster/w342/p.jpg", &size), 1);
        QCOMPARE(size, QSize(100, 150)); // decoded at the width asked, the shape kept
        QVERIFY(QFile::exists(m_data.filePath("cache/images/w342_p.jpg")));
        // Not on the server, and not a picture spec at all: an error, not a wait.
        QCOMPARE(load(engine, "image://art/items/1/poster/w342/none.jpg"), 3);
        QCOMPARE(load(engine, "image://art/nonsense"), 3);
        // A local picture's address carries its file's time (?v=...): Qt Quick still reads the file.
        QCOMPARE(load(engine, QUrl::fromLocalFile(m_images.filePath("w342/p.jpg")).toString() + "?v=123"), 1);
    }
};

QTEST_MAIN(TstArtProvider)
#include "tst_artprovider.moc"
