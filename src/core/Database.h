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
    bool open(const QString &path);
    QSqlDatabase &db() { return m_db; }

    // Run a statement with positional bindings; returns the executed query
    // (for reading a long result row by row).
    QSqlQuery exec(const QString &sql, const QVariantList &binds = {});
    // A change (UPDATE, INSERT, DELETE) on a reused prepared statement;
    // returns the new row's id for an INSERT.
    QVariant write(const QString &sql, const QVariantList &binds = {});
    // The same, for columns no cached card or list reads (file hashes, video
    // stills, track choices, play history, refresh dates): it doesn't move
    // writes(), so those caches stay valid.
    QVariant writeQuiet(const QString &sql, const QVariantList &binds = {});
    QVariantList rows(const QString &sql, const QVariantList &binds = {});
    QVariantMap row(const QString &sql, const QVariantList &binds = {});
    QVariant scalar(const QString &sql, const QVariantList &binds = {});

    // Goes up with every write() that changed a row, so a cache built from the
    // database can tell it is out of date.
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
    // Prepared statements by SQL text: preparing is a large part of a small
    // query's cost, and scans and card lists run the same ones many times.
    // Declared after m_db so they go before the connection does.
    QHash<QString, std::shared_ptr<QSqlQuery>> m_statements;
    quint64 m_writes = 0;
};
