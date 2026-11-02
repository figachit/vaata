#pragma once

#include <QSqlDatabase>
#include <QSqlQuery>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Thin wrapper around the SQLite connection used on the main thread.
class Database {
public:
    bool open(const QString &path);
    QSqlDatabase &db() { return m_db; }

    // Run a statement with positional bindings; returns the executed query.
    QSqlQuery exec(const QString &sql, const QVariantList &binds = {});
    QVariantList rows(const QString &sql, const QVariantList &binds = {});
    QVariantMap row(const QString &sql, const QVariantList &binds = {});
    QVariant scalar(const QString &sql, const QVariantList &binds = {});

    bool transaction() { return m_db.transaction(); }
    // Commits; on failure rolls back and returns false.
    bool commit();

private:
    bool run(const QString &sql);
    bool step(int version, const QStringList &statements);
    bool migrate();
    QSqlDatabase m_db;
};
