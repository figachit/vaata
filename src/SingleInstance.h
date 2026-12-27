#pragma once

#include <QDBusConnection>
#include <QObject>
#include <QString>

// A bus name, not a lock file: it goes with a crash and other Flatpak runs see it.
class SingleInstance : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.figachit.Vaata")
public:
    explicit SingleInstance(const QString &dataDir, const QDBusConnection &bus = QDBusConnection::sessionBus());

    bool claim(const QString &token = {}, int timeoutMs = 5000);

public slots:
    Q_SCRIPTABLE void activate(const QString &token) { emit activated(token); }

signals:
    void activated(const QString &token);

private:
    QDBusConnection m_bus;
    QString m_name;
};
