#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

// The library, the watch history and the settings in one file, to keep elsewhere or move to another device. `backup` in QML.
//
// The file is a copy of the library's database with the settings in a table of their own. Keys and the OpenSubtitles account
// stay out of it (AppSettings::secretKeys), and pictures too: they download again.
//
// Restoring is in two steps, as the running app holds the library open: the file is copied next to the library and checked,
// and the next start puts it in place (applyStaged).
class Backup : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    // What a file holds, or why it can't be used.
    struct Info {
        QString error;
        qint64 madeAt = 0;
        int titles = 0;
    };

    Backup(const QString &dataDir, const QString &cacheDir, const QString &settingsFile, QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    // Writes a new file in `folder`, in a worker thread. Answers with created().
    Q_INVOKABLE void create(const QString &folder);
    // The backups in `folder`, newest first: {name, path}.
    Q_INVOKABLE QVariantList filesIn(const QString &folder) const;
    // Takes a copy of `file` and checks it, in a worker thread. Answers with opened(). Not followed by
    // restore(), the copy goes at the next start.
    Q_INVOKABLE void open(const QString &file);
    // Takes what open() found at the next start, and keeps a backup of the library as it is now. Answers with staged().
    Q_INVOKABLE void restore();

    // The parts, without threads or signals. Each gives "" or what went wrong, in words for the user.
    static QString write(const QString &library, const QVariantMap &settings, const QString &cacheDir, const QString &file);
    static Info check(const QString &file);
    // At start, before the settings and the library are opened. True when a backup was put in place.
    static bool applyStaged(const QString &dataDir, const QString &cacheDir, const QString &settingsFile);

signals:
    void busyChanged();
    void created(const QString &path, const QString &error);
    void opened(const QVariantMap &info); // {error, madeAt (seconds), titles}
    void staged(const QString &error);

private:
    void setBusy(bool busy);
    QVariantMap settingsToKeep() const;

    QString m_dataDir;
    QString m_cacheDir;
    QString m_settingsFile;
    bool m_busy = false;
};
