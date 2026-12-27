#pragma once

#include <QDBusObjectPath>
#include <QNetworkAccessManager>
#include <QObject>
#include <QVariantMap>

class AppSettings;

class Updates : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool supported READ supported CONSTANT)
    // "" (not looked yet), checking, current, available, unreachable, asking, installing, installed
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString version READ version NOTIFY changed)
    Q_PROPERTY(int progress READ progress NOTIFY changed)
public:
    Updates(AppSettings *settings, const QString &url, const QString &current, QNetworkAccessManager *nam,
            QObject *parent = nullptr);

    bool supported() const { return !m_url.isEmpty(); }
    QString state() const { return m_state; }
    QString version() const { return m_version; }
    int progress() const { return m_progress; }

    Q_INVOKABLE void check();
    // Flatpak asks for permission the first time, also when there is nothing to install.
    Q_INVOKABLE void install();

    static bool newer(const QString &a, const QString &b);

signals:
    void changed();
    // installed, nothing, denied, refused, failed
    void finished(const QString &result);

private slots:
    void onProgress(const QVariantMap &info);

private:
    void setState(const QString &state);
    void end(const QString &result);
    void startUpdate();

    AppSettings *m_settings;
    QString m_url, m_current, m_state, m_version, m_before;
    QNetworkAccessManager *m_nam;
    QString m_monitor;
    int m_progress = 0;
};
