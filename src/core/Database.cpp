#include "Database.h"

#include <QDebug>
#include <QSqlError>
#include <QSqlRecord>

namespace {

const char *kSchema[] = {
    R"(CREATE TABLE IF NOT EXISTS shows(
        id INTEGER PRIMARY KEY,
        key TEXT UNIQUE NOT NULL,
        dir TEXT,
        guess_title TEXT, guess_year INT,
        title TEXT, sort_title TEXT, year INT,
        overview TEXT, poster TEXT, fanart TEXT,
        tmdb_id INT DEFAULT 0, rating REAL DEFAULT 0, genres TEXT,
        meta_state INT DEFAULT 0, locked INT DEFAULT 0,
        favorite INT DEFAULT 0, added_at INT DEFAULT 0))",
    R"(CREATE TABLE IF NOT EXISTS seasons(
        show_id INT NOT NULL, season INT NOT NULL,
        title TEXT, poster TEXT, overview TEXT,
        PRIMARY KEY(show_id, season)))",
    R"(CREATE TABLE IF NOT EXISTS items(
        id INTEGER PRIMARY KEY,
        path TEXT UNIQUE NOT NULL,
        kind TEXT NOT NULL,
        show_id INT DEFAULT 0, season INT DEFAULT 0, episode INT DEFAULT 0, episode_end INT DEFAULT -1,
        guess_title TEXT, guess_year INT,
        title TEXT, sort_title TEXT, year INT,
        overview TEXT, poster TEXT, fanart TEXT, still TEXT,
        tmdb_id INT DEFAULT 0, runtime INT DEFAULT 0, rating REAL DEFAULT 0, genres TEXT, air_date TEXT,
        size INT DEFAULT 0, mtime INT DEFAULT 0, added_at INT DEFAULT 0,
        meta_state INT DEFAULT 0, locked INT DEFAULT 0, missing INT DEFAULT 0,
        favorite INT DEFAULT 0, watched INT DEFAULT 0,
        position REAL DEFAULT 0, duration REAL DEFAULT 0,
        last_played INT DEFAULT 0, play_count INT DEFAULT 0,
        sub_delay REAL DEFAULT 0, sid TEXT, aid TEXT, sub_file TEXT))",
    "CREATE INDEX IF NOT EXISTS items_show ON items(show_id, season, episode)",
    "CREATE INDEX IF NOT EXISTS items_kind ON items(kind, missing)",
};

void bindAll(QSqlQuery &q, const QVariantList &binds)
{
    for (int i = 0; i < binds.size(); ++i)
        q.bindValue(i, binds[i]);
}

QVariantMap toMap(const QSqlQuery &q)
{
    QVariantMap m;
    const QSqlRecord r = q.record();
    for (int i = 0; i < r.count(); ++i)
        m.insert(r.fieldName(i), q.value(i));
    return m;
}

} // namespace

bool Database::open(const QString &path)
{
    m_db = QSqlDatabase::addDatabase("QSQLITE", "kinazala");
    m_db.setDatabaseName(path);
    if (!m_db.open()) {
        qWarning() << "Cannot open database" << path << m_db.lastError().text();
        return false;
    }
    exec("PRAGMA journal_mode = WAL");
    exec("PRAGMA synchronous = NORMAL");
    exec("PRAGMA foreign_keys = OFF");
    migrate();
    return true;
}

void Database::migrate()
{
    const int version = scalar("PRAGMA user_version").toInt();
    for (const char *stmt : kSchema)
        exec(QString::fromUtf8(stmt));
    // v2: per-title category override ("", "movies", "shows", "other") and hiding.
    if (version < 2) {
        for (const char *table : {"items", "shows"}) {
            exec(QStringLiteral("ALTER TABLE %1 ADD COLUMN category TEXT DEFAULT ''").arg(QLatin1String(table)));
            exec(QStringLiteral("ALTER TABLE %1 ADD COLUMN hidden INT DEFAULT 0").arg(QLatin1String(table)));
        }
        exec("PRAGMA user_version = 2");
    }
    // v3: artwork picked by hand survives re-identifying (bit 1 poster, 2 backdrop).
    if (version < 3) {
        for (const char *table : {"items", "shows"})
            exec(QStringLiteral("ALTER TABLE %1 ADD COLUMN art_locked INT DEFAULT 0").arg(QLatin1String(table)));
        exec("PRAGMA user_version = 3");
    }
    // v4: still picked from the video for episodes without one ("-" = failed).
    if (version < 4) {
        exec("ALTER TABLE items ADD COLUMN frame TEXT");
        exec("PRAGMA user_version = 4");
    }
    // v5: TMDB extras (logo, trailer, the backdrop's TMDB path so it can be
    // fetched at another size) and a content hash that follows moved files.
    if (version < 5) {
        for (const char *table : {"items", "shows"}) {
            for (const char *col : {"fanart_path TEXT", "logo TEXT", "trailer TEXT", "extras INT DEFAULT 0"})
                exec(QStringLiteral("ALTER TABLE %1 ADD COLUMN %2").arg(QLatin1String(table), QLatin1String(col)));
        }
        exec("ALTER TABLE items ADD COLUMN fhash TEXT");
        exec("PRAGMA user_version = 5");
    }
}

QSqlQuery Database::exec(const QString &sql, const QVariantList &binds)
{
    QSqlQuery q(m_db);
    q.setForwardOnly(true);
    if (!q.prepare(sql)) {
        qWarning() << "SQL prepare failed:" << q.lastError().text() << sql;
        return q;
    }
    bindAll(q, binds);
    if (!q.exec())
        qWarning() << "SQL exec failed:" << q.lastError().text() << sql;
    return q;
}

QVariantList Database::rows(const QString &sql, const QVariantList &binds)
{
    QSqlQuery q = exec(sql, binds);
    QVariantList out;
    while (q.next())
        out.append(toMap(q));
    return out;
}

QVariantMap Database::row(const QString &sql, const QVariantList &binds)
{
    QSqlQuery q = exec(sql, binds);
    return q.next() ? toMap(q) : QVariantMap();
}

QVariant Database::scalar(const QString &sql, const QVariantList &binds)
{
    QSqlQuery q = exec(sql, binds);
    return q.next() ? q.value(0) : QVariant();
}
