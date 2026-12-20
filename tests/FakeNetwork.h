#pragma once

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTimer>
#include <functional>

// A network for tests: every request is answered from a handler, no sockets.
// Answers arrive on the next event loop turn, or only when release() is
// called (hold = true), to test queues and requests in flight.
struct FakeResponse {
    int status = 200;
    QByteArray body;
    QNetworkReply::NetworkError error = QNetworkReply::NoError;
};

class FakeReply : public QNetworkReply {
public:
    FakeReply(const QNetworkRequest &req, const FakeResponse &r, const QByteArray &retryAfter, QObject *parent)
        : QNetworkReply(parent)
        , m_body(r.body)
    {
        setRequest(req);
        setUrl(req.url());
        setOperation(QNetworkAccessManager::GetOperation);
        open(ReadOnly | Unbuffered);
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, r.status);
        if (r.status == 429 && !retryAfter.isEmpty())
            setRawHeader("Retry-After", retryAfter);
        if (r.error != NoError)
            setError(r.error, QStringLiteral("fake error"));
    }
    void finish()
    {
        setFinished(true);
        emit readyRead();
        emit finished();
    }
    void abort() override { }
    qint64 bytesAvailable() const override { return m_body.size() - m_pos + QIODevice::bytesAvailable(); }
    bool isSequential() const override { return true; }

protected:
    qint64 readData(char *data, qint64 max) override
    {
        const qint64 n = qMin<qint64>(max, m_body.size() - m_pos);
        memcpy(data, m_body.constData() + m_pos, size_t(n));
        m_pos += n;
        return n;
    }

private:
    QByteArray m_body;
    qint64 m_pos = 0;
};

class FakeNam : public QNetworkAccessManager {
public:
    std::function<FakeResponse(const QNetworkRequest &)> handler = [](const QNetworkRequest &) { return FakeResponse{}; };
    bool hold = false;
    QByteArray retryAfter; // the Retry-After header of a 429 answer, in seconds; none when empty
    QList<QNetworkRequest> requests; // in the order they were made
    // Replies that haven't been answered yet (hold = true).
    int pending() const { return int(m_held.size()); }
    // Answers every held reply.
    void release()
    {
        const auto held = std::exchange(m_held, {});
        for (FakeReply *r : held)
            r->finish();
    }

protected:
    QNetworkReply *createRequest(Operation, const QNetworkRequest &req, QIODevice *) override
    {
        requests.append(req);
        auto *reply = new FakeReply(req, handler(req), retryAfter, this);
        if (hold)
            m_held.append(reply);
        else
            QTimer::singleShot(0, reply, [reply]() { reply->finish(); });
        return reply;
    }

private:
    QList<FakeReply *> m_held;
};
