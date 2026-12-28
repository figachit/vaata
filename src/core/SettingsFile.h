#pragma once

#include <QMutex>
#include <QThreadPool>
#include <QVariantMap>

// QSettings waits for the disk on each write, so the values live in memory and a worker writes them.
class SettingsFile {
public:
    SettingsFile();

    QVariant value(const QString &key, const QVariant &fallback = {}) const;
    bool contains(const QString &key) const;
    void setValue(const QString &key, const QVariant &value);
    // Also what is below the key.
    void remove(const QString &key);
    void waitForWrites();

private:
    void change(const QVariantMap &changes);
    void write();

    mutable QMutex m_mutex;
    QVariantMap m_values;
    QVariantMap m_unsaved; // an invalid value: the key goes
    QThreadPool m_writer; // last: its end waits for the writes
};
