#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>

// What the app is built from, for Settings → About: the versions of the engines it runs on, and every library, font,
// icon and sound set with its license. `about` in QML.
class About : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;

    // The log file: every message of this run is written to `dir`/kinazala.log (the run before it is kept as
    // kinazala.previous.log), and a crash adds its signal and a backtrace. Call first thing in main().
    static void installLog(const QString &dir);
    // For Settings → About → Logs, where there is no file manager (Gaming Mode).
    Q_INVOKABLE QString logPath() const;
    // The end of this run's log, or of the run before it.
    Q_INVOKABLE QString logTail(bool previous, int maxBytes = 6000) const;
    // The last run ended without a clean exit (a crash, a kill, a power loss).
    Q_INVOKABLE bool lastRunEndedBadly() const;

    // Asking libmpv needs a player instance, so it is asked once and only when About shows.
    Q_INVOKABLE QString mpvVersion() const;
    Q_INVOKABLE QString ffmpegVersion() const;
    Q_INVOKABLE QString qtVersion() const;
    // Maps with name, version (empty when there is none to give) and license (SPDX id or plain words).
    Q_INVOKABLE QVariantList credits() const;
};
