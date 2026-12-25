#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>

class AppSettings;

// What the app is built from, for Settings → About: the versions of the engines it runs on, and every library, font,
// icon and sound set with its license. `about` in QML.
class About : public QObject {
    Q_OBJECT
public:
    // The settings name what a report must hide (keys, the account, the library folders).
    explicit About(const AppSettings *settings = nullptr, QObject *parent = nullptr)
        : QObject(parent)
        , m_settings(settings)
    {
    }

    // The log file: every message of this run is written to `dir`/vaata.log (the run before it is kept as
    // vaata.previous.log), and a crash adds its signal and a backtrace. Call first thing in main().
    static void installLog(const QString &dir);
    // For Settings → About → Logs, where there is no file manager (Gaming Mode).
    Q_INVOKABLE QString logPath() const;
    // The end of this run's log, or of the run before it.
    Q_INVOKABLE QString logTail(bool previous, int maxBytes = 6000) const;
    // The last run ended without a clean exit (a crash, a kill, a power loss).
    Q_INVOKABLE bool lastRunEndedBadly() const;

    // Settings → About → Problem report: the versions, the system and the end of the log (of the run before too, when it
    // ended badly), with everything personal hidden. It goes nowhere by itself: the user reads it, then saves or copies it.
    Q_INVOKABLE QString report() const;
    // Writes `text` to a new file in Documents. Its path, or "" when that failed.
    Q_INVOKABLE QString saveReport(const QString &text) const;
    Q_INVOKABLE void copyReport(const QString &text) const;
    // `text` without the `secrets`, email addresses, what follows the host in a link, anything in the library folders `roots`
    // (which would tell what is watched), the user's name in a drive's path and the home folder.
    static QString redacted(QString text, const QString &home, QStringList roots, const QStringList &secrets);

    // Asking libmpv needs a player instance, so it is asked once and only when About shows.
    Q_INVOKABLE QString mpvVersion() const;
    Q_INVOKABLE QString ffmpegVersion() const;
    Q_INVOKABLE QString qtVersion() const;
    // Maps with name, version (empty when there is none to give) and license (SPDX id or plain words).
    Q_INVOKABLE QVariantList credits() const;

private:
    const AppSettings *m_settings;
};
