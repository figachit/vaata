#include "core/LegacyMigration.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>

#include "core/Database.h"

namespace {

// Where the old app kept things inside its folder (Qt's standard paths for organization "kinazala", application "Kinazala").
constexpr QLatin1StringView kOldId("org.kinazala.Kinazala");
constexpr QLatin1StringView kOldData("/data/kinazala/Kinazala");
constexpr QLatin1StringView kOldCache("/cache/kinazala/Kinazala");
constexpr QLatin1StringView kOldSettings("/config/kinazala/Kinazala.conf");
constexpr QLatin1StringView kLibrary("library.sqlite");

bool copyTree(const QString &from, const QString &to)
{
    if (!QDir().mkpath(to))
        return false;
    bool ok = true;
    const QFileInfoList entries = QDir(from).entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden);
    for (const QFileInfo &e : entries) {
        const QString target = to + '/' + e.fileName();
        if (e.isDir())
            ok = copyTree(e.filePath(), target) && ok;
        else if (!QFile::exists(target))
            ok = QFile::copy(e.filePath(), target) && ok;
    }
    return ok;
}

// The library stores the cached pictures by absolute path, inside the old cache: point them into the new one.
void repoint(Database &db, const QString &oldCache, const QString &newCache)
{
    const QVariantList tables = db.rows("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'");
    for (const QVariant &t : tables) {
        const QString table = t.toMap().value("name").toString();
        const QVariantList columns = db.rows(QStringLiteral("PRAGMA table_info(\"%1\")").arg(table));
        for (const QVariant &c : columns) {
            const QVariantMap col = c.toMap();
            const QString type = col.value("type").toString().toUpper();
            if (!type.isEmpty() && !type.startsWith(QLatin1String("TEXT")))
                continue;
            const QString name = col.value("name").toString();
            db.writeQuiet(
                QStringLiteral("UPDATE \"%1\" SET \"%2\"=REPLACE(\"%2\", ?, ?) WHERE instr(\"%2\", ?)=1").arg(table, name),
                {oldCache, newCache, oldCache});
        }
    }
}

} // namespace

namespace LegacyMigration {

QString oldAppId()
{
    return kOldId;
}

QString oldRoot()
{
    return QDir::homePath() + QStringLiteral("/.var/app/") + kOldId;
}

bool run(const QString &oldRoot, const QString &dataDir, const QString &cacheDir, const QString &settingsFile)
{
    const QString oldData = oldRoot + kOldData;
    if (QFile::exists(dataDir + '/' + kLibrary) || !QFile::exists(oldData + '/' + kLibrary))
        return false;

    // Pictures first (the library names them), then the library in a side folder, so it shows up in dataDir only whole.
    copyTree(oldRoot + kOldCache, cacheDir);
    const QString part = dataDir + QStringLiteral("/.migrating");
    QDir(part).removeRecursively();
    if (!QDir().mkpath(part))
        return false;
    const QStringList files = QDir(oldData).entryList({kLibrary + '*'}, QDir::Files);
    for (const QString &f : files)
        if (!QFile::copy(oldData + '/' + f, part + '/' + f))
            return false;
    {
        Database db;
        if (!db.open(part + '/' + kLibrary))
            return false;
        repoint(db, oldRoot + kOldCache, cacheDir);
    }
    // library.sqlite is the marker, so it moves last.
    QStringList order = QDir(part).entryList(QDir::Files);
    order.removeAll(kLibrary);
    order.append(kLibrary);
    for (const QString &f : order) {
        QFile::remove(dataDir + '/' + f);
        if (!QFile::rename(part + '/' + f, dataDir + '/' + f))
            return false;
    }
    QDir(part).removeRecursively();

    if (QFile::exists(oldRoot + kOldSettings) && !QFile::exists(settingsFile)) {
        QDir().mkpath(QFileInfo(settingsFile).path());
        QFile::copy(oldRoot + kOldSettings, settingsFile);
    }
    return true;
}

} // namespace LegacyMigration
