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

QStringList fieldNames(const QSqlQuery &q)
{
    QStringList names;
    const QSqlRecord r = q.record();
    for (int i = 0; i < r.count(); ++i)
        names.append(r.fieldName(i));
    return names;
}

// Names are read once per query: building a record per row cost more than reading the row.
QVariantMap toMap(const QSqlQuery &q, const QStringList &names)
{
    QVariantMap m;
    for (int i = 0; i < names.size(); ++i)
        m.insert(names[i], q.value(i));
    return m;
}

} // namespace

bool Database::open(const QString &path)
{
    m_db = QSqlDatabase::addDatabase("QSQLITE", "vaata");
    m_db.setDatabaseName(path);
    if (!m_db.open()) {
        qWarning() << "Cannot open database" << path << m_db.lastError().text();
        return false;
    }
    exec("PRAGMA journal_mode = WAL");
    exec("PRAGMA synchronous = NORMAL");
    exec("PRAGMA foreign_keys = OFF");
    if (!migrate()) {
        qWarning() << "Cannot upgrade database" << path;
        m_statements.clear();
        m_db.close();
        return false;
    }
    return true;
}

bool Database::commit()
{
    if (m_db.commit())
        return true;
    qWarning() << "Database commit failed:" << m_db.lastError().text();
    m_db.rollback();
    return false;
}

bool Database::run(const QString &sql)
{
    const QSqlQuery q = exec(sql);
    return !q.lastError().isValid();
}

// A schema step runs in a transaction. user_version moves to `version` only if every statement worked. A column already there (from a step cut short) counts as done.
bool Database::step(int version, const QStringList &statements)
{
    m_db.transaction();
    for (const QString &sql : statements) {
        const QSqlQuery q = exec(sql);
        if (q.lastError().isValid() && !q.lastError().text().contains(QLatin1String("duplicate column"))) {
            m_db.rollback();
            qWarning() << "Database upgrade to version" << version << "failed";
            return false;
        }
    }
    if (!run(QStringLiteral("PRAGMA user_version = %1").arg(version)) || !m_db.commit()) {
        m_db.rollback();
        return false;
    }
    return true;
}

bool Database::migrate()
{
    const int version = scalar("PRAGMA user_version").toInt();
    for (const char *stmt : kSchema)
        if (!run(QString::fromUtf8(stmt)))
            return false;
    auto both = [](const QString &column) {
        return QStringList{QStringLiteral("ALTER TABLE items ADD COLUMN ") + column,
                           QStringLiteral("ALTER TABLE shows ADD COLUMN ") + column};
    };
    // v2: category override and hiding.
    if (version < 2 && !step(2, both("category TEXT DEFAULT ''") + both("hidden INT DEFAULT 0")))
        return false;
    // v3: hand-picked artwork survives re-identifying (bit 1 poster, bit 2 backdrop).
    if (version < 3 && !step(3, both("art_locked INT DEFAULT 0")))
        return false;
    // v4: stills taken from the video for episodes ("-" = failed).
    if (version < 4 && !step(4, {"ALTER TABLE items ADD COLUMN frame TEXT"}))
        return false;
    // v5: TMDB extras (logo, trailer, backdrop path) and a content hash that follows moved files.
    if (version < 5
        && !step(5,
                 both("fanart_path TEXT") + both("logo TEXT") + both("trailer TEXT") + both("extras INT DEFAULT 0")
                     + QStringList{"ALTER TABLE items ADD COLUMN fhash TEXT"}))
        return false;
    // v6: new titles and episodes, until first focused (0 = not new).
    if (version < 6 && !step(6, both("new_since INT DEFAULT 0")))
        return false;
    // v7: watch stats: how a title became watched ("play" or "mark"), viewing sessions, who made it.
    const QString plays = QStringLiteral("CREATE TABLE IF NOT EXISTS plays(id INTEGER PRIMARY KEY, item_id INT NOT NULL, "
                                         "at INT NOT NULL, seconds REAL DEFAULT 0, completed INT DEFAULT 0)");
    if (version < 7
        && !step(7,
                 {"ALTER TABLE items ADD COLUMN watched_via TEXT DEFAULT ''", "ALTER TABLE items ADD COLUMN directors TEXT",
                  "ALTER TABLE shows ADD COLUMN creators TEXT", plays, "CREATE INDEX IF NOT EXISTS plays_item ON plays(item_id)",
                  "UPDATE items SET watched_via=CASE WHEN watched=0 THEN '' WHEN play_count>0 THEN 'play' ELSE 'mark' END"}))
        return false;
    // v8: what the user said a file is, so a rescan keeps it. "" = as the scan finds it.
    // v8 also: part number of a film split over files (0 = whole film).
    if (version < 8
        && !step(8,
                 {"ALTER TABLE items ADD COLUMN kind_lock TEXT DEFAULT ''", "ALTER TABLE items ADD COLUMN part INT DEFAULT 0"}))
        return false;
    // v9: freshness data: each image's TMDB path, when details were fetched, whether a show is still airing.
    if (version < 9
        && !step(9,
                 both("poster_path TEXT") + both("logo_path TEXT") + both("refreshed_at INT DEFAULT 0")
                     + QStringList{"ALTER TABLE items ADD COLUMN still_path TEXT",
                                   "ALTER TABLE shows ADD COLUMN ongoing INT DEFAULT 0",
                                   "ALTER TABLE seasons ADD COLUMN poster_path TEXT"}))
        return false;
    // v10: partial indexes for background queries (files to hash, videos needing a still, the resume row, unplugged files).
    if (version < 10
        && !step(10,
                 {"CREATE INDEX IF NOT EXISTS items_unhashed ON items(id) WHERE fhash IS NULL",
                  "CREATE INDEX IF NOT EXISTS items_no_still ON items(id) WHERE COALESCE(still,'')='' AND COALESCE(frame,'')=''",
                  "CREATE INDEX IF NOT EXISTS items_resume ON items(last_played) WHERE position>30",
                  "CREATE INDEX IF NOT EXISTS items_missing ON items(path) WHERE missing=1"}))
        return false;
    // v11: Fit or Fill in the player.
    if (version < 11 && !step(11, both("fill INT DEFAULT 0")))
        return false;
    // v12: when the title was removed from Home's featured row (seconds); a later play or arrival brings it back.
    if (version < 12 && !step(12, both("featured_off INT DEFAULT 0")))
        return false;
    // v13: whether the file is long enough for the film it was matched to (LengthCheck).
    if (version < 13 && !step(13, {"ALTER TABLE items ADD COLUMN length_check INT DEFAULT 0"}))
        return false;
    // v14: an episode's intro and credits found by sound (IntroFinder), -1 when none; how many episodes its season had
    // when it was looked for (0: not yet).
    if (version < 14
        && !step(14,
                 {"ALTER TABLE items ADD COLUMN intro_start REAL DEFAULT -1",
                  "ALTER TABLE items ADD COLUMN intro_end REAL DEFAULT -1",
                  "ALTER TABLE items ADD COLUMN credits_start REAL DEFAULT -1",
                  "ALTER TABLE items ADD COLUMN credits_end REAL DEFAULT -1",
                  "ALTER TABLE items ADD COLUMN segments_checked INT DEFAULT 0"}))
        return false;
    // v15: for the intro and the credits, how many compared episodes found it (-1: not looked for, 0: nothing found), and
    // the version of the finder that did (IntroFinder::kVersion), so a newer one looks again.
    if (version < 15
        && !step(15,
                 {"ALTER TABLE items ADD COLUMN intro_votes INT DEFAULT -1",
                  "ALTER TABLE items ADD COLUMN credits_votes INT DEFAULT -1",
                  "ALTER TABLE items ADD COLUMN segments_version INT DEFAULT 0"}))
        return false;
    // v16: the quality of a file that is one of a movie's versions. quality_checked: 0 not read yet, 1 read, 2 can't be read.
    if (version < 16
        && !step(16,
                 {"ALTER TABLE items ADD COLUMN video_width INT DEFAULT 0",
                  "ALTER TABLE items ADD COLUMN video_height INT DEFAULT 0", "ALTER TABLE items ADD COLUMN hdr INT DEFAULT 0",
                  "ALTER TABLE items ADD COLUMN bitrate INT DEFAULT 0",
                  "ALTER TABLE items ADD COLUMN quality_checked INT DEFAULT 0"}))
        return false;
    return true;
}

QSqlQuery Database::exec(const QString &sql, const QVariantList &binds)
{
    if (!sql.startsWith(QLatin1String("SELECT")))
        ++m_writes;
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

QSqlQuery *Database::cached(const QString &sql, const QVariantList &binds)
{
    std::shared_ptr<QSqlQuery> &q = m_statements[sql];
    if (!q) {
        q = std::make_shared<QSqlQuery>(m_db);
        q->setForwardOnly(true);
        if (!q->prepare(sql)) {
            qWarning() << "SQL prepare failed:" << q->lastError().text() << sql;
            m_statements.remove(sql);
            return nullptr;
        }
    }
    bindAll(*q, binds);
    if (!q->exec()) {
        qWarning() << "SQL exec failed:" << q->lastError().text() << sql;
        q->finish();
        return nullptr;
    }
    return q.get();
}

QVariant Database::write(const QString &sql, const QVariantList &binds)
{
    return change(sql, binds, true);
}

QVariant Database::writeQuiet(const QString &sql, const QVariantList &binds)
{
    return change(sql, binds, false);
}

QVariant Database::change(const QString &sql, const QVariantList &binds, bool counted)
{
    QSqlQuery *q = cached(sql, binds);
    if (!q)
        return {};
    // Only a statement that changed something makes caches stale. Scans run many updates that change nothing.
    if (counted && q->numRowsAffected() > 0)
        ++m_writes;
    const QVariant id = q->lastInsertId();
    q->finish();
    return id;
}

QVariantList Database::rows(const QString &sql, const QVariantList &binds)
{
    QVariantList out;
    if (QSqlQuery *q = cached(sql, binds)) {
        const QStringList names = fieldNames(*q);
        while (q->next())
            out.append(toMap(*q, names));
        q->finish();
    }
    return out;
}

QVariantMap Database::row(const QString &sql, const QVariantList &binds)
{
    QVariantMap out;
    if (QSqlQuery *q = cached(sql, binds)) {
        if (q->next())
            out = toMap(*q, fieldNames(*q));
        q->finish();
    }
    return out;
}

QVariant Database::scalar(const QString &sql, const QVariantList &binds)
{
    QVariant out;
    if (QSqlQuery *q = cached(sql, binds)) {
        if (q->next())
            out = q->value(0);
        q->finish();
    }
    return out;
}
