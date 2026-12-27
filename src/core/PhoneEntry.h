#pragma once

#include <QHostAddress>
#include <QObject>
#include <QTcpServer>
#include <QTimer>

class PhoneEntry : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString url READ url NOTIFY urlChanged)
    Q_PROPERTY(bool listening READ listening NOTIFY urlChanged)
    Q_PROPERTY(int port READ port NOTIFY urlChanged)
    Q_PROPERTY(bool opened READ opened NOTIFY openedChanged)
public:
    // Always the same, so a firewall can allow it (README, Usage); the next ones when it is taken.
    static constexpr quint16 kPort = 27480;
    static constexpr int kPorts = 3;

    explicit PhoneEntry(QObject *parent = nullptr);

    QString url() const { return m_url; }
    bool listening() const { return m_server.isListening(); }
    int port() const { return m_server.serverPort(); }
    bool opened() const { return m_opened; }

    Q_INVOKABLE bool start(const QString &wants = QString());
    bool startOn(const QHostAddress &address, int timeoutMs = 5 * 60 * 1000);
    void setWants(const QString &wants) { m_wants = wants; }
    Q_INVOKABLE void stop();
    void setReadTimeoutMs(int ms) { m_readTimeoutMs = ms; }

    static QHostAddress lanAddress();

signals:
    void urlChanged();
    void openedChanged();
    void received(const QString &tmdbKey, const QString &osKey);

private:
    void onConnection();
    void onData(QTcpSocket *socket);
    void setOpened(bool opened);
    void reply(QTcpSocket *socket, int status, const QByteArray &body);

    QTcpServer m_server;
    QTimer m_timeout;
    QString m_token;
    QString m_url;
    int m_readTimeoutMs = 5000;
    QString m_wants;
    bool m_opened = false;
};
