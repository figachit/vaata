#include "SteamArtwork.h"

#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>

namespace SteamArtwork {

namespace {

// Steam's shortcuts.vdf is "binary VDF": 0x00 = nested map, 0x01 = string,
// 0x02 = int32, 0x08 = end of map. Collects the app id of every shortcut
// whose command line runs Kinazala.
void readShortcuts(const QByteArray &b, int &i, QList<quint32> &ids, int depth)
{
    QString exe, options;
    quint32 appId = 0;
    while (i < b.size()) {
        const char type = b[i++];
        if (type == 0x08)
            break;
        const int keyEnd = b.indexOf('\0', i);
        if (keyEnd < 0) { i = b.size(); return; }
        const QString key = QString::fromUtf8(b.mid(i, keyEnd - i)).toLower();
        i = keyEnd + 1;
        if (type == 0x00) {
            readShortcuts(b, i, ids, depth + 1);
        } else if (type == 0x01) {
            const int end = b.indexOf('\0', i);
            if (end < 0) { i = b.size(); return; }
            const QString value = QString::fromUtf8(b.mid(i, end - i));
            i = end + 1;
            if (key == "exe") exe = value;
            else if (key == "launchoptions") options = value;
        } else if (type == 0x02) {
            if (i + 4 > b.size()) { i = b.size(); return; }
            const quint32 v = quint32(uchar(b[i])) | quint32(uchar(b[i + 1])) << 8
                            | quint32(uchar(b[i + 2])) << 16 | quint32(uchar(b[i + 3])) << 24;
            i += 4;
            if (key == "appid") appId = v;
        } else {
            i = b.size();   // unknown type: stop rather than misread
            return;
        }
    }
    if (depth >= 2 && appId != 0
        && (exe + ' ' + options).contains(QLatin1String("org.kinazala.Kinazala")) && !ids.contains(appId))
        ids << appId;
}

void installFor(quint32 appId);

} // namespace

void installForShortcut()
{
    QList<quint32> ids;
    // Launched from Steam: SteamGameId is (appid << 32) | 0x02000000 for
    // shortcuts (some Steam versions pass the app id alone).
    bool ok = false;
    const quint64 gameId = qEnvironmentVariable("SteamGameId").toULongLong(&ok);
    if (ok && gameId != 0) {
        const quint32 appId = (gameId >> 32) ? quint32(gameId >> 32) : quint32(gameId);
        if (appId >= 0x80000000u)   // shortcut ids have the top bit set
            ids << appId;
    }
    // Also any Steam shortcut that runs Kinazala, so updating and opening the
    // app from anywhere is enough.
    for (const QString &root : {QDir::homePath() + "/.local/share/Steam/userdata",
                                QDir::homePath() + "/.steam/steam/userdata"}) {
        for (const QFileInfo &u : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            QFile f(u.absoluteFilePath() + "/config/shortcuts.vdf");
            if (!f.open(QIODevice::ReadOnly))
                continue;
            const QByteArray data = f.readAll();
            int i = 0;
            readShortcuts(data, i, ids, 0);
        }
    }
    for (quint32 id : ids)
        installFor(id);
}

namespace {

void installFor(quint32 appId)
{
    const QString src = QCoreApplication::applicationDirPath() + "/../share/kinazala/steam/";
    if (!QFileInfo::exists(src + "hero.png"))
        return;
    const QString id = QString::number(appId);
    // source file -> Steam's name for it
    const QList<QPair<QString, QString>> files = {
        {"grid-portrait.png", id + "p"},   // library capsule
        {"header.png", id},                // wide capsule
        {"hero.png", id + "_hero"},
        {"logo.png", id + "_logo"},
    };

    QStringList userDirs;
    for (const QString &root : {QDir::homePath() + "/.local/share/Steam/userdata",
                                QDir::homePath() + "/.steam/steam/userdata"}) {
        for (const QFileInfo &u : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString canon = u.canonicalFilePath();
            if (QFileInfo::exists(canon + "/config") && !userDirs.contains(canon))
                userDirs << canon;
        }
    }
    for (const QString &user : userDirs) {
        const QString grid = user + "/config/grid/";
        QDir().mkpath(grid);
        int copied = 0;
        for (const auto &[from, to] : files) {
            // Respect artwork the user set (any format).
            if (QFileInfo::exists(grid + to + ".png") || QFileInfo::exists(grid + to + ".jpg"))
                continue;
            copied += QFile::copy(src + from, grid + to + ".png");
        }
        // Logo placement on the hero: bottom left, like Steam's own games.
        const QString layout = grid + id + ".json";
        if (!QFileInfo::exists(layout)) {
            QFile f(layout);
            if (f.open(QIODevice::WriteOnly))
                f.write(R"({"nVersion":1,"logoPosition":{"pinnedPosition":"BottomLeft","nWidthPct":42,"nHeightPct":36}})");
        }
        if (copied > 0)
            qInfo() << "Installed" << copied << "Steam artwork images for shortcut" << id << "in" << grid;
    }
}

} // namespace

} // namespace SteamArtwork
