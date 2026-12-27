#pragma once

#include <QHash>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

#include <memory>

class Database {
public:
    static constexpr int kVersion = 17;

    bool open(const QString &path);

    QSqlQuery exec(const QString &sql, const QVariantList &binds = {});
    QVariant write(const QString &sql, const QVariantList &binds = {});
    // For columns no cached card reads: does not bump writes().
    QVariant writeQuiet(const QString &sql, const QVariantList &binds = {});
    QVariantList rows(const QString &sql, const QVariantList &binds = {});
    QVariantMap row(const QString &sql, const QVariantList &binds = {});
    QVariant scalar(const QString &sql, const QVariantList &binds = {});

    quint64 writes() const { return m_writes; }

    bool transaction() { return m_db.transaction(); }
    bool commit();

private:
    QSqlQuery *cached(const QString &sql, const QVariantList &binds);
    QVariant change(const QString &sql, const QVariantList &binds, bool counted);
    bool run(const QString &sql);
    bool step(int version, const QStringList &statements);
    bool migrate();
    QSqlDatabase m_db;
    // After m_db, so they are destroyed before the connection.
    QHash<QString, std::shared_ptr<QSqlQuery>> m_statements;
    quint64 m_writes = 0;
};
