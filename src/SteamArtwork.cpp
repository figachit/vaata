#include "SteamArtwork.h"

#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>

namespace SteamArtwork {

void installForShortcut()
{
    bool ok = false;
    const quint64 gameId = qEnvironmentVariable("SteamGameId").toULongLong(&ok);
    if (!ok || gameId == 0)
        return;
    // Shortcut game ids are (appid << 32) | 0x02000000; some Steam versions
    // pass the app id alone.
    const quint32 appId = (gameId >> 32) ? quint32(gameId >> 32) : quint32(gameId);
    if (appId < 0x80000000u)
        return;   // a real Steam app id, not a shortcut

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

} // namespace SteamArtwork
