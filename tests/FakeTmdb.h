#pragma once

#include <QHash>
#include <QStringList>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTest>

// A TMDB on this machine: any key is good; everything else is "not found" (as TMDB says it: status code 34), or no answer
// at all (dropped).
class FakeTmdb {
public:
    bool drop = false;
    QStringList asked; // paths, as asked
    QHash<QByteArray, QByteArray> found; // path -> the JSON it answers with 200; any other path is not found
    QByteArray dropPath; // this one path gets no answer
    QByteArray hold; // a path left unanswered until release()
    FakeTmdb()
    {
        QVERIFY(m_server.listen(QHostAddress::LocalHost));
        QObject::connect(&m_server, &QTcpServer::newConnection, &m_server, [this]() {
            QTcpSocket *s = m_server.nextPendingConnection();
            QObject::connect(s, &QTcpSocket::readyRead, s, [this, s]() {
                const QByteArray path = s->readAll().split(' ').value(1).split('?').value(0);
                const bool key = path.endsWith("/authentication");
                if (!key)
                    asked << QString::fromUtf8(path);
                if ((drop && !key) || path == dropPath) {
                    s->abort();
                    return;
                }
                if (path == hold) {
                    m_held << qMakePair(s, path);
                    return;
                }
                answer(s, key ? QByteArray(R"({"success":true})") : found.value(path));
            });
        });
    }
    QByteArray base() const { return "http://127.0.0.1:" + QByteArray::number(m_server.serverPort()) + "/3"; }
    int asks(const QString &path) const { return int(asked.count(path)); }
    void release()
    {
        for (const auto &[s, path] : std::as_const(m_held))
            answer(s, found.value(path));
        m_held.clear();
    }

private:
    static void answer(QTcpSocket *s, const QByteArray &json)
    {
        const QByteArray body = json.isEmpty() ? QByteArray(R"({"status_code":34,"success":false})") : json;
        s->write((json.isEmpty() ? "HTTP/1.1 404 Not Found" : "HTTP/1.1 200 OK")
                 + QByteArray("\r\nContent-Type: application/json\r\nConnection: close\r\nContent-Length: ")
                 + QByteArray::number(body.size()) + "\r\n\r\n" + body);
        s->disconnectFromHost();
    }
    QTcpServer m_server;
    QList<QPair<QTcpSocket *, QByteArray>> m_held;
};
