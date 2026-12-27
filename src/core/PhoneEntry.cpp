#include "PhoneEntry.h"

#include <algorithm>

#include <QNetworkInterface>
#include <QRandomGenerator>
#include <QTcpSocket>
#include <QUrlQuery>

namespace {
constexpr int kMaxBody = 4096;
constexpr int kMaxHead = 8192;
// Making an account for a key takes a while.
constexpr int kKeyTimeMs = 30 * 60 * 1000;

const char kHead[] = R"(<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Vaata</title>
<style>body{margin:0;padding:24px;background:#0B0D11;color:#F2F4F7;font:20px system-ui,sans-serif}
label{display:block;margin:20px 0 8px;color:#BEC5CF}
input{width:100%;box-sizing:border-box;height:56px;padding:0 16px;border-radius:12px;border:1px solid #555;background:#161A21;color:#F2F4F7;font:inherit}
button{margin-top:28px;width:100%;height:56px;border:0;border-radius:28px;background:#F5A524;color:#1A1205;font:inherit;font-weight:700}
small{display:block;color:#A3ACB9;font-size:16px}
a{display:inline-block;padding:12px 0;color:#F5A524}
.error{color:#FF8A80}</style>)";
// noreferrer: the site must not learn this page's address.
const char kTmdb[]
    = R"(<label for="t">TMDB key</label><input id="t" name="tmdb" autocomplete="off" autocapitalize="off" spellcheck="false">
<a href="https://www.themoviedb.org/settings/api" target="_blank" rel="noreferrer">Get a free key at themoviedb.org</a>
<small>Sign in there first, then tap this link again.</small>)";
const char kOs[]
    = R"(<label for="o">OpenSubtitles key</label><input id="o" name="os" autocomplete="off" autocapitalize="off" spellcheck="false">
<a href="https://www.opensubtitles.com/consumers" target="_blank" rel="noreferrer">Get a free key at opensubtitles.com</a>)";
const char kTail[] = R"(<button type="submit">Send</button></form></html>)";

QByteArray formFor(const QString &wants, bool empty = false)
{
    const bool t = wants != QLatin1String("os"), o = wants != QLatin1String("tmdb");
    QByteArray f = kHead;
    f += t && o ? "<h1>Send your keys to Vaata</h1>"
        : t     ? "<h1>Send your TMDB key to Vaata</h1>"
                : "<h1>Send your OpenSubtitles key to Vaata</h1>";
    f += "<form method=\"post\">";
    if (empty)
        f += "<p class=\"error\" role=\"alert\">Paste the key first.</p>";
    if (t)
        f += kTmdb;
    if (o)
        f += kOs;
    if (t && o)
        f += "<small>Leave a field empty to keep what the app has.</small>";
    return f + kTail;
}

const char kSent[] = "<h1>Sent</h1><p>Check the screen to see if the key works. You can close this page.</p></html>";

QString field(const QUrlQuery &q, const QString &name)
{
    return q.queryItemValue(name, QUrl::FullyDecoded).trimmed();
}
} // namespace

PhoneEntry::PhoneEntry(QObject *parent)
    : QObject(parent)
{
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, &PhoneEntry::stop);
    connect(&m_server, &QTcpServer::newConnection, this, &PhoneEntry::onConnection);
}

QHostAddress PhoneEntry::lanAddress()
{
    // Containers and VPNs have private addresses too, but a phone can't reach them.
    static const QStringList virtualPrefixes{QStringLiteral("docker"), QStringLiteral("br-"),       QStringLiteral("virbr"),
                                             QStringLiteral("veth"),   QStringLiteral("tun"),       QStringLiteral("tap"),
                                             QStringLiteral("wg"),     QStringLiteral("tailscale"), QStringLiteral("zt")};
    QHostAddress best;
    int bestRank = 0;
    const QList<QNetworkInterface> all = QNetworkInterface::allInterfaces();
    for (const QNetworkInterface &i : all) {
        const auto f = i.flags();
        if (!(f & QNetworkInterface::IsUp) || !(f & QNetworkInterface::IsRunning) || (f & QNetworkInterface::IsLoopBack))
            continue;
        const auto type = i.type();
        if (type == QNetworkInterface::Virtual
            || std::any_of(virtualPrefixes.cbegin(), virtualPrefixes.cend(),
                           [&i](const QString &p) { return i.name().startsWith(p); }))
            continue;
        // The phone is on the Wi-Fi.
        const int rank = type == QNetworkInterface::Wifi ? 3 : type == QNetworkInterface::Ethernet ? 2 : 1;
        if (rank <= bestRank)
            continue;
        const QList<QNetworkAddressEntry> entries = i.addressEntries();
        for (const QNetworkAddressEntry &e : entries) {
            const QHostAddress a = e.ip();
            if (a.protocol() != QAbstractSocket::IPv4Protocol)
                continue;
            const quint32 v = a.toIPv4Address();
            if ((v >> 24) == 10 || (v >> 20) == 0xAC1 || (v >> 16) == 0xC0A8) {
                best = a;
                bestRank = rank;
                break;
            }
        }
    }
    return best;
}

bool PhoneEntry::start(const QString &wants)
{
    setWants(wants);
    const QHostAddress a = lanAddress();
    return !a.isNull() && startOn(a);
}

bool PhoneEntry::startOn(const QHostAddress &address, int timeoutMs)
{
    stop();
    int tried = 0;
    while (tried < kPorts && !m_server.listen(address, quint16(kPort + tried)))
        ++tried;
    if (tried == kPorts && !m_server.listen(address, 0))
        return false;
    QByteArray raw(16, 0);
    QRandomGenerator::system()->fillRange(reinterpret_cast<quint32 *>(raw.data()), raw.size() / int(sizeof(quint32)));
    m_token = QString::fromLatin1(raw.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
    m_url = QStringLiteral("http://%1:%2/%3").arg(address.toString()).arg(m_server.serverPort()).arg(m_token);
    m_timeout.start(timeoutMs);
    // Whoever has the address can fill in the form: keep it out of the log. scripts/setup-shots.sh needs it.
    if (qEnvironmentVariableIsSet("VAATA_PHONE_DEBUG"))
        qInfo().noquote() << "phone entry:" << m_url;
    emit urlChanged();
    return true;
}

void PhoneEntry::stop()
{
    m_timeout.stop();
    setOpened(false);
    if (!m_server.isListening())
        return;
    m_server.close();
    m_token.clear();
    m_url.clear();
    emit urlChanged();
}

void PhoneEntry::setOpened(bool opened)
{
    if (m_opened == opened)
        return;
    m_opened = opened;
    emit openedChanged();
}

void PhoneEntry::onConnection()
{
    while (QTcpSocket *s = m_server.nextPendingConnection()) {
        s->setParent(this);
        connect(s, &QTcpSocket::disconnected, s, &QObject::deleteLater);
        // A stalled client must not hold the page.
        QTimer::singleShot(m_readTimeoutMs, s, [s]() { s->abort(); });
        connect(s, &QTcpSocket::readyRead, this, [this, s]() { onData(s); });
    }
}

void PhoneEntry::reply(QTcpSocket *s, int status, const QByteArray &body)
{
    static const QHash<int, QByteArray> text{{200, "OK"}, {400, "Bad Request"}, {404, "Not Found"}, {413, "Payload Too Large"}};
    s->write("HTTP/1.1 " + QByteArray::number(status) + ' ' + text.value(status)
             + "\r\nContent-Type: text/html; charset=utf-8\r\n"
               "Cache-Control: no-store\r\nConnection: close\r\nContent-Length: "
             + QByteArray::number(body.size()) + "\r\n\r\n" + body);
    s->setProperty("replied", true);
    s->disconnectFromHost();
}

void PhoneEntry::onData(QTcpSocket *s)
{
    if (s->property("replied").toBool()) {
        s->readAll();
        return;
    }
    const QByteArray buf = s->property("buf").toByteArray() + s->readAll();
    s->setProperty("buf", buf);
    const int end = buf.indexOf("\r\n\r\n");
    if (end < 0) {
        if (buf.size() > kMaxHead)
            reply(s, 400, "Bad request");
        return;
    }
    const QList<QByteArray> lines = buf.left(end).split('\n');
    const QList<QByteArray> parts = lines.first().trimmed().split(' ');
    if (parts.size() != 3 || (parts[0] != "GET" && parts[0] != "POST") || !parts[2].startsWith("HTTP/")) {
        reply(s, 400, "Bad request");
        return;
    }
    if (QString::fromLatin1(parts[1]) != QLatin1Char('/') + m_token || m_token.isEmpty()) {
        reply(s, 404, "Not found");
        return;
    }
    if (parts[0] == "GET") {
        reply(s, 200, formFor(m_wants));
        m_timeout.start(kKeyTimeMs);
        setOpened(true);
        return;
    }
    qint64 length = -1;
    bool ok = true;
    for (const QByteArray &l : lines)
        if (l.toLower().startsWith("content-length:"))
            length = l.mid(15).trimmed().toLongLong(&ok);
    if (!ok || length < 0) {
        reply(s, 400, "Bad request");
        return;
    }
    if (length > kMaxBody) {
        reply(s, 413, "Too large");
        return;
    }
    const QByteArray body = buf.mid(end + 4);
    if (body.size() < length)
        return;
    // A form sends a space as "+", which QUrlQuery leaves alone.
    const QUrlQuery q(QString::fromLatin1(body.left(length)).replace(QLatin1Char('+'), QLatin1Char(' ')));
    const QString tmdb = field(q, QStringLiteral("tmdb")), os = field(q, QStringLiteral("os"));
    if (tmdb.isEmpty() && os.isEmpty()) {
        reply(s, 200, formFor(m_wants, true));
        return;
    }
    reply(s, 200, QByteArray(kHead) + kSent);
    stop(); // first: the receiver may start the next check at once
    emit received(tmdb, os);
}
