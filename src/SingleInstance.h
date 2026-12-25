#pragma once

#include <QDBusConnection>
#include <QObject>
#include <QString>

// One running app for each library: two would write the same library, settings and log. Kept by a name on the session bus,
// which goes with the process (also after a crash) and reaches from one Flatpak run to another, where process numbers don't.
class SingleInstance : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.figachit.Vaata")
public:
    explicit SingleInstance(const QString &dataDir, const QDBusConnection &bus = QDBusConnection::sessionBus());

    // True when this is the only one, or when there is no bus to ask. Otherwise the app that is open comes to the front, and
    // this one should end. `token` is the launcher's leave to take the focus ($XDG_ACTIVATION_TOKEN), for that app.
    bool claim(const QString &token = {}, int timeoutMs = 5000);

public slots:
    // Called over the bus by the second one.
    Q_SCRIPTABLE void activate(const QString &token) { emit activated(token); }

signals:
    void activated(const QString &token);

private:
    QDBusConnection m_bus;
    QString m_name;
};
