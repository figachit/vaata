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

    // Asking libmpv needs a player instance, so it is asked once and only when About shows.
    Q_INVOKABLE QString mpvVersion() const;
    Q_INVOKABLE QString ffmpegVersion() const;
    Q_INVOKABLE QString qtVersion() const;
    // Maps with name, version (empty when there is none to give) and license (SPDX id or plain words).
    Q_INVOKABLE QVariantList credits() const;
};
