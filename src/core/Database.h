#pragma once

#include <QHash>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

#include <memory>

// Thin wrapper around the SQLite connection used on the main thread.
class Database {
public:
    // The schema's version: the number of the last step in migrate().
    static constexpr int kVersion = 13;

    bool open(const QString &path);

    // Runs a statement with positional bindings. Returns the query, to read a long result row by row.
    QSqlQuery exec(const QString &sql, const QVariantList &binds = {});
    // Runs a change on a reused prepared statement. Returns the new row id for an INSERT.
    QVariant write(const QString &sql, const QVariantList &binds = {});
    // Same, for columns no cached card or list reads (hashes, stills, track choices, play history, refresh dates). Does not bump writes(), so those caches stay valid.
    QVariant writeQuiet(const QString &sql, const QVariantList &binds = {});
    QVariantList rows(const QString &sql, const QVariantList &binds = {});
    QVariantMap row(const QString &sql, const QVariantList &binds = {});
    QVariant scalar(const QString &sql, const QVariantList &binds = {});

    // Bumped by each write() that changed a row, so caches can tell they are stale.
    quint64 writes() const { return m_writes; }

    bool transaction() { return m_db.transaction(); }
    // Commits; on failure rolls back and returns false.
    bool commit();

private:
    // The prepared statement for sql, bound and executed; null if it failed.
    QSqlQuery *cached(const QString &sql, const QVariantList &binds);
    QVariant change(const QString &sql, const QVariantList &binds, bool counted);
    bool run(const QString &sql);
    bool step(int version, const QStringList &statements);
    bool migrate();
    QSqlDatabase m_db;
    // Prepared statements by SQL text: preparing is much of a small query's cost. Declared after m_db, so they are destroyed before the connection.
    QHash<QString, std::shared_ptr<QSqlQuery>> m_statements;
    quint64 m_writes = 0;
};
