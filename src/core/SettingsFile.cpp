#include "SettingsFile.h"

#include <QSettings>
#include <utility>

SettingsFile::SettingsFile()
{
    m_writer.setMaxThreadCount(1);
    const QSettings s;
    const QStringList keys = s.allKeys();
    for (const QString &key : keys)
        m_values.insert(key, s.value(key));
}

QVariant SettingsFile::value(const QString &key, const QVariant &fallback) const
{
    const QMutexLocker lock(&m_mutex);
    return m_values.value(key, fallback);
}

bool SettingsFile::contains(const QString &key) const
{
    const QMutexLocker lock(&m_mutex);
    return m_values.contains(key);
}

void SettingsFile::setValue(const QString &key, const QVariant &value)
{
    change({{key, value}});
}

void SettingsFile::remove(const QString &key)
{
    QVariantMap gone;
    {
        const QMutexLocker lock(&m_mutex);
        for (auto it = m_values.cbegin(); it != m_values.cend(); ++it)
            if (it.key() == key || it.key().startsWith(key + '/'))
                gone.insert(it.key(), {});
    }
    change(gone);
}

void SettingsFile::waitForWrites()
{
    m_writer.waitForDone();
}

void SettingsFile::change(const QVariantMap &changes)
{
    if (changes.isEmpty())
        return;
    const QMutexLocker lock(&m_mutex);
    for (auto it = changes.cbegin(); it != changes.cend(); ++it) {
        if (it->isValid())
            m_values.insert(it.key(), *it);
        else
            m_values.remove(it.key());
    }
    const bool queued = !m_unsaved.isEmpty();
    m_unsaved.insert(changes);
    if (!queued)
        m_writer.start([this]() { write(); });
}

void SettingsFile::write()
{
    QVariantMap changes;
    {
        const QMutexLocker lock(&m_mutex);
        changes = std::exchange(m_unsaved, {});
    }
    QSettings s;
    for (auto it = changes.cbegin(); it != changes.cend(); ++it) {
        if (it->isValid())
            s.setValue(it.key(), *it);
        else
            s.remove(it.key());
    }
}
