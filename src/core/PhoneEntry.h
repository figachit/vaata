#pragma once

#include <QHostAddress>
#include <QObject>
#include <QTcpServer>
#include <QTimer>

class PhoneEntry : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString url READ url NOTIFY urlChanged)
    Q_PROPERTY(bool listening READ listening NOTIFY urlChanged)
public:
    explicit PhoneEntry(QObject *parent = nullptr);

    QString url() const { return m_url; }
    bool listening() const { return m_server.isListening(); }

    Q_INVOKABLE bool start(const QString &wants = QString());
    bool startOn(const QHostAddress &address, int timeoutMs = 5 * 60 * 1000);
    void setWants(const QString &wants) { m_wants = wants; }
    Q_INVOKABLE void stop();
    void setReadTimeoutMs(int ms) { m_readTimeoutMs = ms; }

    static QHostAddress lanAddress();

signals:
    void urlChanged();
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
