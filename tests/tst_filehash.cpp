#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include "core/FileHash.h"

// Expected values are worked out by hand.
class TstFileHash : public QObject {
    Q_OBJECT
    QTemporaryDir m_dir;

    QString file(const QString &name, const QByteArray &data)
    {
        const QString path = m_dir.filePath(name);
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly) || f.write(data) != data.size())
            qFatal("can't write %s", qPrintable(path));
        return path;
    }

private slots:
    void zeros() { QCOMPARE(FileHash::of(file("zeros", QByteArray(128 * 1024, '\0'))), QStringLiteral("0000000000020000")); }

    void overlappingChunks()
    {
        QCOMPARE(FileHash::of(file("ones", QByteArray(64 * 1024, '\1'))), QStringLiteral("4040404040414000"));
    }

    void lastChunkOffset()
    {
        QCOMPARE(FileHash::of(file("tail", QByteArray(64 * 1024, '\1') + QByteArray(8, '\2'))),
                 QStringLiteral("4141414141424109"));
    }

    void tooSmallOrMissing()
    {
        QVERIFY(FileHash::of(file("small", QByteArray(64 * 1024 - 1, 'x'))).isEmpty());
        QVERIFY(FileHash::of(m_dir.filePath("nothing")).isEmpty());
        QVERIFY(FileHash::of(m_dir.path()).isEmpty());
    }
};

QTEST_GUILESS_MAIN(TstFileHash)
#include "tst_filehash.moc"
