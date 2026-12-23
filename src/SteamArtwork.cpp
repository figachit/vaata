#include "SteamArtwork.h"

#include "core/LegacyMigration.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QSettings>

#include <algorithm>

namespace SteamArtwork {

namespace {

// Steam's shortcuts.vdf is "binary VDF": 0x00 = nested map, 0x01 = string,
// 0x02 = int32, 0x08 = end of map. Collects the app id of every shortcut
// whose command line runs the app.
void readShortcuts(const QByteArray &b, int &i, QList<quint32> &ids, int depth)
{
    QString exe, options;
    quint32 appId = 0;
    while (i < b.size()) {
        const char type = b[i++];
        if (type == 0x08)
            break;
        const int keyEnd = b.indexOf('\0', i);
        if (keyEnd < 0) {
            i = b.size();
            return;
        }
        const QString key = QString::fromUtf8(b.mid(i, keyEnd - i)).toLower();
        i = keyEnd + 1;
        if (type == 0x00) {
            if (depth >= 8) { // real files nest 3 deep: stop on a corrupt one
                i = b.size();
                return;
            }
            readShortcuts(b, i, ids, depth + 1);
        } else if (type == 0x01) {
            const int end = b.indexOf('\0', i);
            if (end < 0) {
                i = b.size();
                return;
            }
            const QString value = QString::fromUtf8(b.mid(i, end - i));
            i = end + 1;
            if (key == "exe")
                exe = value;
            else if (key == "launchoptions")
                options = value;
        } else if (type == 0x02) {
            if (i + 4 > b.size()) {
                i = b.size();
                return;
            }
            const quint32 v = quint32(uchar(b[i])) | quint32(uchar(b[i + 1])) << 8 | quint32(uchar(b[i + 2])) << 16
                | quint32(uchar(b[i + 3])) << 24;
            i += 4;
            if (key == "appid")
                appId = v;
        } else {
            i = b.size(); // unknown type: stop rather than misread
            return;
        }
    }
    const QString command = exe + ' ' + options;
    if (depth >= 2 && appId != 0
        && (command.contains(QLatin1String("io.github.figachit.Vaata")) || command.contains(LegacyMigration::oldAppId()))
        && !ids.contains(appId))
        ids << appId;
}

void installFor(quint32 appId);

QString buildStamp()
{
    // Flatpak sets every file time to the epoch, so use the deployed commit.
    QFile info("/.flatpak-info");
    if (info.open(QIODevice::ReadOnly)) {
        for (const QByteArray &line : info.readAll().split('\n'))
            if (line.startsWith("app-commit="))
                return QString::fromLatin1(line.mid(11).trimmed());
    }
    const QFileInfo exe(QCoreApplication::applicationFilePath());
    return QCoreApplication::applicationVersion() + '-' + QString::number(exe.lastModified().toSecsSinceEpoch());
}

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
        if (appId >= 0x80000000u) // shortcut ids have the top bit set
            ids << appId;
    }
    // Also checked once per installed build, so a shortcut added before an update gets artwork without a launch.
    QSettings settings;
    const QString stamp = buildStamp();
    const bool newBuild = settings.value("steam/artworkBuild").toString() != stamp;
    for (const QString &root : {QDir::homePath() + "/.local/share/Steam/userdata", QDir::homePath() + "/.steam/steam/userdata"}) {
        for (const QFileInfo &u : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (!newBuild)
                break;
            QFile f(u.absoluteFilePath() + "/config/shortcuts.vdf");
            if (f.size() > 4 * 1024 * 1024 || !f.open(QIODevice::ReadOnly))
                continue;
            const QByteArray data = f.readAll();
            int i = 0;
            readShortcuts(data, i, ids, 0);
        }
    }
    for (quint32 id : ids)
        installFor(id);
    if (newBuild)
        settings.setValue("steam/artworkBuild", stamp);
}

namespace {

QByteArray digest(const QByteArray &bytes)
{
    return QCryptographicHash::hash(bytes, QCryptographicHash::Sha1).toHex();
}

// Logo placement on the hero, in the format Steam's own "adjust logo" dialog writes. steam/preview.html shows the same values.
constexpr char kLayout[] = R"({"nVersion":1,"logoPosition":{"pinnedPosition":"CenterCenter","nWidthPct":42,"nHeightPct":36}})";
// What older builds wrote, before they kept a record: still ours, so replaced. Add the old kLayout here when changing it.
constexpr const char *kLegacyLayouts[] = {
    R"({"nVersion":1,"logoPosition":{"pinnedPosition":"BottomLeft","nWidthPct":42,"nHeightPct":36}})",
};

void installFor(quint32 appId)
{
    const QString src = QCoreApplication::applicationDirPath() + "/../share/vaata/steam/";
    if (!QFileInfo::exists(src + "hero.png"))
        return;
    const QString id = QString::number(appId);
    // source file -> Steam's name for it
    const QList<QPair<QString, QString>> files = {
        {"grid-portrait.png", id + "p"}, // library capsule
        {"header.png", id}, // wide capsule
        {"hero.png", id + "_hero"},
        {"logo.png", id + "_logo"},
    };

    QStringList userDirs;
    for (const QString &root : {QDir::homePath() + "/.local/share/Steam/userdata", QDir::homePath() + "/.steam/steam/userdata"}) {
        for (const QFileInfo &u : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString canon = u.canonicalFilePath();
            if (QFileInfo::exists(canon + "/config") && !userDirs.contains(canon))
                userDirs << canon;
        }
    }
    QSettings settings;
    for (const QString &user : userDirs) {
        const QString grid = user + "/config/grid/";
        QDir().mkpath(grid);
        int written = 0;
        for (const auto &[from, to] : files) {
            // A picture the user set in another format is theirs.
            if (QFileInfo::exists(grid + to + ".jpg"))
                continue;
            QFile in(src + from);
            if (in.open(QIODevice::ReadOnly))
                written += syncFile(grid + to + ".png", in.readAll(), settings);
        }
        written += syncFile(grid + id + ".json", kLayout, settings);
        if (written > 0)
            qInfo() << "Installed" << written << "Steam artwork files for shortcut" << id << "in" << grid;
    }
}

} // namespace

bool syncFile(const QString &dest, const QByteArray &bytes, QSettings &settings)
{
    const QByteArray want = digest(bytes);
    const QString key = "steam/written/" + QString::fromLatin1(digest(dest.toUtf8()));
    QFile f(dest);
    if (f.exists()) {
        if (!f.open(QIODevice::ReadOnly))
            return false;
        const QByteArray have = digest(f.readAll());
        f.close();
        if (have == want) {
            settings.setValue(key, want);
            return false;
        }
        // Replace only what this app wrote before (or an older build's layout); a file the user changed stays.
        if (settings.value(key).toByteArray() != have
            && !std::any_of(std::begin(kLegacyLayouts), std::end(kLegacyLayouts),
                            [&](const char *l) { return digest(l) == have; }))
            return false;
    }
    QSaveFile out(dest);
    if (!out.open(QIODevice::WriteOnly) || out.write(bytes) != bytes.size() || !out.commit())
        return false;
    settings.setValue(key, want);
    return true;
}

} // namespace SteamArtwork
