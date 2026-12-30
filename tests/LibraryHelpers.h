#pragma once

#include <QDataStream>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QTest>

#include "core/Database.h"
#include "core/Library.h"

inline void write(const QString &root, const QString &rel, char fill)
{
    const QString path = QDir(root).filePath(rel);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(QByteArray(300 * 1024, fill));
}

inline void move(const QString &root, const QString &from, const QString &to)
{
    const QString dst = QDir(root).filePath(to);
    QDir().mkpath(QFileInfo(dst).absolutePath());
    QVERIFY(QDir().rename(QDir(root).filePath(from), dst));
}

// Through the library's own connection: a second Database would close it.
inline void namePoster(int id, const QString &path)
{
    QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
    q.prepare(QStringLiteral("UPDATE items SET poster_path=? WHERE id=?"));
    q.addBindValue(path);
    q.addBindValue(id);
    QVERIFY(q.exec());
}

inline void scan(Library &lib)
{
    QSignalSpy spy(&lib, &Library::scanningChanged);
    lib.rescan();
    QVERIFY(spy.wait(10000));
    if (lib.scanning())
        QVERIFY(spy.wait(10000));
}

// Waits for the worker. True when all files went.
inline bool deleteTitle(Library &lib, const QString &type, int id, const QStringList &confirmed)
{
    QSignalSpy spy(&lib, &Library::titleDeleted);
    lib.deleteTitle(type, id, confirmed);
    return (!spy.isEmpty() || spy.wait(10000)) && spy.first().at(2).toBool();
}

inline void writeText(const QString &root, const QString &rel, const QByteArray &text)
{
    const QString path = QDir(root).filePath(rel);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(text);
}

inline QVariantMap card(Library &lib, const QString &title)
{
    for (const QVariant &v : lib.browse("all", "title"))
        if (v.toMap().value("title").toString() == title)
            return v.toMap();
    return {};
}

// FFmpeg looks at the content, not the name.
inline void writeFilm(const QString &root, const QString &rel, int minutes)
{
    const quint32 rate = 8, bytes = rate * 60 * quint32(minutes);
    auto le = [](quint32 v, int size) {
        QByteArray b;
        for (int i = 0; i < size; ++i)
            b.append(char(v >> (8 * i)));
        return b;
    };
    writeText(root, rel,
              "RIFF" + le(36 + bytes, 4) + "WAVEfmt " + le(16, 4) + le(1, 2) + le(1, 2) + le(rate, 4) + le(rate, 4) + le(1, 2)
                  + le(8, 2) + "data" + le(bytes, 4) + QByteArray(bytes, char(0x80)));
}

// A sound file passes for a video by its name, and has a length.
inline void writeSound(const QString &root, const QString &rel, int seconds)
{
    const quint32 rate = 8000, size = rate * quint32(seconds);
    QByteArray wav;
    QDataStream s(&wav, QIODevice::WriteOnly);
    s.setByteOrder(QDataStream::LittleEndian);
    s.writeRawData("RIFF", 4);
    s << quint32(36 + size);
    s.writeRawData("WAVEfmt ", 8);
    s << quint32(16) << quint16(1) << quint16(1) << rate << rate << quint16(1) << quint16(8);
    s.writeRawData("data", 4);
    s << size;
    wav.append(qsizetype(size), char(-128));
    QVERIFY(QDir(root).mkpath(QFileInfo(rel).path()));
    QFile f(QDir(root).filePath(rel));
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(wav);
}
