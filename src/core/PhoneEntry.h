#pragma once

#include <QHostAddress>
#include <QObject>
#include <QTcpServer>
#include <QTimer>

// A page for the phone, so a long key need not be typed with a controller. While it runs, the app listens on the local
// network on a random port; the address carries a random token (shown as a QR code) and only that path answers.
// The first form sent ends it, and so do stop(), the timeout and destruction.
class PhoneEntry : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString url READ url NOTIFY urlChanged) // empty when not listening
    Q_PROPERTY(bool listening READ listening NOTIFY urlChanged)
public:
    explicit PhoneEntry(QObject *parent = nullptr);

    QString url() const { return m_url; }
    bool listening() const { return m_server.isListening(); }

    // On the local network; false when there is no address to give out (no network, or only a public one).
    // `wants` is "tmdb" or "os" to ask for that key alone; empty asks for both.
    Q_INVOKABLE bool start(const QString &wants = QString());
    // For tests: any address, and how long it runs.
    bool startOn(const QHostAddress &address, int timeoutMs = 5 * 60 * 1000);
    void setWants(const QString &wants) { m_wants = wants; }
    Q_INVOKABLE void stop();
    void setReadTimeoutMs(int ms) { m_readTimeoutMs = ms; }

    // The first private IPv4 address (10/8, 172.16/12, 192.168/16) of an interface that is up and not loopback.
    static QHostAddress lanAddress();

signals:
    void urlChanged();
    // What the phone sent, trimmed. Either may be empty: the receiver keeps what it has instead of overwriting.
    void received(const QString &tmdbKey, const QString &osKey);

private:
    void onConnection();
    void onData(QTcpSocket *socket);
    void reply(QTcpSocket *socket, int status, const QByteArray &body);

    QTcpServer m_server;
    QTimer m_timeout;
    QString m_token;
    QString m_url;
    int m_readTimeoutMs = 5000;
    QString m_wants;
};
