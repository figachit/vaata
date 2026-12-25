#include "Backup.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSettings>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QUuid>
#include <QtConcurrent>

#include <filesystem>

#include "AppSettings.h"
#include "Database.h"

namespace {

constexpr QLatin1StringView kLibrary("/library.sqlite");
constexpr QLatin1StringView kStaged("/restore.sqlite"); // checked and wanted: the next start takes it
constexpr QLatin1StringView kCopy("/restore.part"); // a copy that is not (yet)
constexpr QLatin1StringView kBefore("/before-restore.vaata");
constexpr QLatin1StringView kSuffix(".vaata");
constexpr QLatin1StringView kArtwork("/artwork"); // the user's own covers, in the data folder (Library)

// A connection of its own to one file, for any thread.
class Connection {
public:
    explicit Connection(const QString &file, bool readOnly = false)
        : m_name(QUuid::createUuid().toString())
        , m_db(QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), m_name))
    {
        m_db.setDatabaseName(file);
        if (readOnly)
            m_db.setConnectOptions(QStringLiteral("QSQLITE_OPEN_READONLY"));
        m_open = m_db.open();
    }
    ~Connection()
    {
        m_db.close();
        m_db = {};
        QSqlDatabase::removeDatabase(m_name);
    }
    Q_DISABLE_COPY_MOVE(Connection)

    bool run(const QString &sql, const QVariantList &binds = {})
    {
        QSqlQuery q(m_db);
        if (!m_open || !q.prepare(sql))
            return false;
        for (const QVariant &b : binds)
            q.addBindValue(b);
        if (q.exec())
            return true;
        qWarning() << "Backup:" << q.lastError().text();
        return false;
    }
    // One query, each row to f(QSqlQuery &).
    template <typename F> void each(const QString &sql, F f)
    {
        QSqlQuery q(m_db);
        if (m_open && q.exec(sql))
            while (q.next())
                f(q);
    }
    QVariant value(const QString &sql)
    {
        QSqlQuery q(m_db);
        return m_open && q.exec(sql) && q.next() ? q.value(0) : QVariant();
    }

private:
    QString m_name;
    QSqlDatabase m_db;
    bool m_open = false;
};

// Whole or not at all, and on the drive when it returns: the user may pull it out next.
bool copyFile(const QString &from, const QString &to)
{
    QFile in(from);
    QSaveFile out(to);
    if (!in.open(QIODevice::ReadOnly) || !out.open(QIODevice::WriteOnly))
        return false;
    while (!in.atEnd()) {
        const QByteArray part = in.read(1 << 20);
        if (part.isEmpty() || out.write(part) != part.size())
            return false;
    }
    return out.commit();
}

} // namespace

Backup::Backup(const QString &dataDir, const QString &cacheDir, const QString &settingsFile, QObject *parent)
    : QObject(parent)
    , m_dataDir(dataDir)
    , m_cacheDir(cacheDir)
    , m_settingsFile(settingsFile)
{
}

void Backup::setBusy(bool busy)
{
    if (m_busy == busy)
        return;
    m_busy = busy;
    emit busyChanged();
}

QVariantMap Backup::settingsToKeep() const
{
    const QSettings s(m_settingsFile, QSettings::IniFormat);
    const QStringList secret = AppSettings::secretKeys();
    QVariantMap out;
    const QStringList keys = s.allKeys();
    for (const QString &key : keys)
        if (!secret.contains(key))
            out.insert(key, s.value(key));
    return out;
}

QString Backup::write(const QString &library, const QVariantMap &settings, const QString &cacheDir, const QString &file)
{
    QString failed = tr("Couldn't save the backup. The drive may be full or read-only.");
    // Made on this device's own disk first: SQLite may not work on every drive.
    const QString work = cacheDir + QStringLiteral("/backup.part");
    QDir().mkpath(cacheDir);
    QFile::remove(work);
    const auto clean = qScopeGuard([&work]() { QFile::remove(work); });
    {
        // VACUUM INTO copies one moment of the library, also while a scan writes to it.
        Connection from(library, true);
        if (!from.run(QStringLiteral("VACUUM INTO ?"), {work}))
            return failed;
    }
    {
        Connection to(work);
        const QByteArray json = QJsonDocument(QJsonObject::fromVariantMap(settings)).toJson(QJsonDocument::Compact);
        const QString artDir = QFileInfo(library).absolutePath() + kArtwork;
        if (!to.run(QStringLiteral("CREATE TABLE vaata_backup(made_at INT, cache_dir TEXT, settings TEXT, art_dir TEXT)"))
            || !to.run(QStringLiteral("INSERT INTO vaata_backup VALUES(?, ?, ?, ?)"),
                       {QDateTime::currentSecsSinceEpoch(), cacheDir, QString::fromUtf8(json), artDir})
            || !to.run(QStringLiteral("CREATE TABLE vaata_art(name TEXT, data BLOB)")))
            return failed;
        // The user's own covers are not in the cache: nothing downloads them again.
        const QStringList covers = QDir(artDir).entryList({QStringLiteral("*.jpg")}, QDir::Files);
        for (const QString &name : covers) {
            QFile f(artDir + u'/' + name);
            if (f.open(QIODevice::ReadOnly) && !to.run(QStringLiteral("INSERT INTO vaata_art VALUES(?, ?)"), {name, f.readAll()}))
                return failed;
        }
    }
    return copyFile(work, file) ? QString() : failed;
}

Backup::Info Backup::check(const QString &file)
{
    Connection db(file, true);
    const QVariant madeAt = db.value(QStringLiteral("SELECT made_at FROM vaata_backup"));
    if (!madeAt.isValid())
        return {tr("This isn't a backup, or it is damaged.")};
    if (db.value(QStringLiteral("PRAGMA user_version")).toInt() > Database::kVersion)
        return {tr("This backup is from a newer version. Update the app, then try again.")};
    // Ours has tables and indexes only. A trigger or a view would run what somebody else wrote.
    if (db.value(QStringLiteral("PRAGMA quick_check")).toString() != QLatin1String("ok")
        || db.value(QStringLiteral("SELECT COUNT(*) FROM sqlite_master WHERE type NOT IN ('table', 'index')")).toInt() > 0
        || !db.value(QStringLiteral("SELECT COUNT(path) FROM items")).isValid()
        || !db.value(QStringLiteral("SELECT COUNT(key) FROM shows")).isValid())
        return {tr("This isn't a backup, or it is damaged.")};
    const int titles
        = db.value(QStringLiteral("SELECT (SELECT COUNT(*) FROM items WHERE show_id=0) + (SELECT COUNT(*) FROM shows)")).toInt();
    return {{}, madeAt.toLongLong(), titles};
}

bool Backup::applyStaged(const QString &dataDir, const QString &cacheDir, const QString &settingsFile)
{
    QFile::remove(dataDir + kCopy); // open() found something nobody restored
    const QString staged = dataDir + kStaged;
    if (!QFile::exists(staged))
        return false;
    // Cut off anywhere below, the next start does it all again: the staged file goes last, in one move.
    {
        Connection db(staged);
        const QByteArray json = db.value(QStringLiteral("SELECT settings FROM vaata_backup")).toString().toUtf8();
        const QVariantMap kept = QJsonDocument::fromJson(json).object().toVariantMap();
        if (!kept.isEmpty()) {
            QSettings s(settingsFile, QSettings::IniFormat);
            const QStringList secret = AppSettings::secretKeys();
            const QStringList keys = s.allKeys();
            for (const QString &key : keys)
                if (!secret.contains(key))
                    s.remove(key);
            for (auto it = kept.cbegin(); it != kept.cend(); ++it)
                if (!secret.contains(it.key()))
                    s.setValue(it.key(), it.value());
        }
        // The user's own covers come back first. An old backup has none: the covers here stay.
        const QString artDir = dataDir + kArtwork;
        if (db.value(QStringLiteral("SELECT COUNT(*) FROM sqlite_master WHERE name='vaata_art'")).toInt() > 0) {
            QDir(artDir).removeRecursively(); // the library is replaced, so are its covers (before-restore.vaata has them)
            QDir().mkpath(artDir);
            db.each(QStringLiteral("SELECT name, data FROM vaata_art"), [&artDir](QSqlQuery &q) {
                QSaveFile out(artDir + u'/' + QFileInfo(q.value(0).toString()).fileName());
                if (out.open(QIODevice::WriteOnly)) {
                    out.write(q.value(1).toByteArray());
                    out.commit();
                }
            });
        }
        // Another user's folder: the pictures are looked for (and downloaded again) in this one's.
        const std::initializer_list<std::pair<const char *, QStringList>> pictures
            = {{"items", {"poster", "fanart", "logo", "still", "frame"}},
               {"shows", {"poster", "fanart", "logo"}},
               {"seasons", {"poster"}}};
        const QString oldCache = db.value(QStringLiteral("SELECT cache_dir FROM vaata_backup")).toString();
        const QString oldArt = db.value(QStringLiteral("SELECT art_dir FROM vaata_backup")).toString();
        for (const auto &[from, to] : {std::pair{oldCache, cacheDir}, std::pair{oldArt, artDir}}) {
            if (from.isEmpty() || from == to)
                continue;
            for (const auto &[table, columns] : pictures)
                for (const QString &c : columns)
                    db.run(QStringLiteral("UPDATE %1 SET %2 = ? || substr(%2, ?) WHERE substr(%2, 1, ?) = ?")
                               .arg(QLatin1String(table), c),
                           {to, from.size() + 1, from.size() + 1, from + u'/'});
        }
        db.run(QStringLiteral("DROP TABLE IF EXISTS vaata_backup"));
        db.run(QStringLiteral("DROP TABLE IF EXISTS vaata_art")); // the covers are files again; VACUUM keeps the library small
        db.run(QStringLiteral("VACUUM"));
    }
    // What the old library had not written into its file yet must not be read into the new one.
    for (const char *rest : {"-wal", "-shm"})
        QFile::remove(dataDir + kLibrary + QLatin1String(rest));
    std::error_code error;
    std::filesystem::rename(staged.toStdString(), (dataDir + kLibrary).toStdString(), error);
    if (error)
        qWarning() << "Cannot put the backup in place:" << error.message();
    return !error;
}

void Backup::create(const QString &folder)
{
    if (m_busy)
        return;
    setBusy(true);
    const QString file = QDir(folder).filePath(
        QStringLiteral("vaata-backup-") + QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd-HHmmss")) + kSuffix);
    QtConcurrent::run(&Backup::write, m_dataDir + kLibrary, settingsToKeep(), m_cacheDir, file)
        .then(this, [this, file](const QString &error) {
            setBusy(false);
            emit created(file, error);
        });
}

QVariantList Backup::filesIn(const QString &folder) const
{
    QVariantList out;
    const QFileInfoList files = QDir(folder).entryInfoList({u'*' + kSuffix}, QDir::Files | QDir::Readable, QDir::Time);
    for (const QFileInfo &f : files)
        out.append(QVariantMap{{"name", f.fileName()}, {"path", f.absoluteFilePath()}});
    return out;
}

void Backup::open(const QString &file)
{
    if (m_busy)
        return;
    setBusy(true);
    // What is checked is our copy, so what is restored is what was checked.
    QtConcurrent::run([file, copy = m_dataDir + kCopy]() {
        if (!copyFile(file, copy))
            return Info{tr("Couldn't read this file. The drive may be gone, or this device is full.")};
        const Info info = check(copy);
        if (!info.error.isEmpty())
            QFile::remove(copy);
        return info;
    }).then(this, [this](const Info &info) {
        setBusy(false);
        emit opened({{"error", info.error}, {"madeAt", info.madeAt}, {"titles", info.titles}});
    });
}

void Backup::restore()
{
    if (m_busy)
        return;
    setBusy(true);
    QtConcurrent::run([dir = m_dataDir, cache = m_cacheDir, settings = settingsToKeep()]() {
        if (const QString error = write(dir + kLibrary, settings, cache, dir + kBefore); !error.isEmpty())
            return error;
        QFile::remove(dir + kStaged);
        return QFile::rename(dir + kCopy, dir + kStaged) ? QString() : tr("Couldn't restore the backup. Nothing was changed.");
    }).then(this, [this](const QString &error) {
        setBusy(false);
        emit staged(error);
    });
}
