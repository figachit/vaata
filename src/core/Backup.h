#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

// The running app holds the library open, so a restore waits for the next start.
class Backup : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    struct Info {
        QString error;
        qint64 madeAt = 0;
        int titles = 0;
    };

    Backup(const QString &dataDir, const QString &cacheDir, const QString &settingsFile, QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    Q_INVOKABLE void create(const QString &folder);
    Q_INVOKABLE QVariantList filesIn(const QString &folder) const;
    Q_INVOKABLE void open(const QString &file);
    Q_INVOKABLE void restore();

    static QString write(const QString &library, const QVariantMap &settings, const QString &cacheDir, const QString &file);
    static Info check(const QString &file);
    static bool applyStaged(const QString &dataDir, const QString &cacheDir, const QString &settingsFile);

signals:
    void busyChanged();
    void created(const QString &path, const QString &error);
    void opened(const QVariantMap &info);
    void staged(const QString &error);

private:
    void setBusy(bool busy);
    QVariantMap settingsToKeep() const;

    QString m_dataDir;
    QString m_cacheDir;
    QString m_settingsFile;
    bool m_busy = false;
};
