#include "DisplayInfo.h"

#include "AppSettings.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QRegularExpression>
#include <QScreen>

namespace {
QString readLine(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    return QString::fromUtf8(f.read(256)).trimmed();
}

bool isInternal(const QString &name)
{
    return name.startsWith(QLatin1String("eDP")) || name.startsWith(QLatin1String("LVDS"))
        || name.startsWith(QLatin1String("DSI"));
}
} // namespace

DisplayInfo::DisplayInfo(AppSettings *settings, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
{
    // A dock or cable changes the connectors without telling the app, and reading a few small files is cheap.
    m_timer.setInterval(5000);
    connect(&m_timer, &QTimer::timeout, this, &DisplayInfo::refresh);
    connect(m_settings, &AppSettings::displayChanged, this, &DisplayInfo::changed);
    refresh();
    m_timer.start();
}

QString DisplayInfo::distance() const
{
    return distanceFor(m_settings->display(), m_verdict.tv);
}

double DisplayInfo::textScaleFor(const QString &distance, const QString &size)
{
    const double base = distance == QLatin1String("couch") ? 1.1 : 1.0;
    double step = 0.0;
    if (size == QLatin1String("smaller"))
        step = -0.1;
    else if (size == QLatin1String("larger"))
        step = 0.1;
    else if (size == QLatin1String("largest"))
        step = 0.2;
    // Rounded to a tenth: the steps are decimal ones and the callers compare them.
    return qBound(0.8, qRound((base + step) * 10) / 10.0, 1.4);
}

QString DisplayInfo::distanceFor(const QString &setting, bool detectedTv)
{
    if (setting == QLatin1String("close") || setting == QLatin1String("desk") || setting == QLatin1String("couch"))
        return setting;
    return detectedTv ? QStringLiteral("couch") : QStringLiteral("close");
}

QStringList DisplayInfo::outputs() const
{
    QStringList out;
    for (const Output &o : m_outputs)
        out << describe(o);
    return out;
}

QString DisplayInfo::describe(const Output &o)
{
    QString s = o.name + QLatin1String(": ");
    s += !o.connected ? QStringLiteral("not connected") : o.enabled ? QStringLiteral("in use") : QStringLiteral("connected, off");
    if (o.connected && o.widthCm > 0 && o.heightCm > 0)
        s += QStringLiteral(", %1 × %2 cm").arg(o.widthCm).arg(o.heightCm);
    return s;
}

QList<DisplayInfo::Output> DisplayInfo::readOutputs(const QString &sysRoot)
{
    QList<Output> list;
    static const QRegularExpression card(QStringLiteral("^card\\d+-(.+)$"));
    const QDir drm(sysRoot + QLatin1String("/class/drm"));
    for (const QString &entry : drm.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        const auto m = card.match(entry);
        if (!m.hasMatch())
            continue;
        Output o;
        o.name = m.captured(1);
        if (o.name.startsWith(QLatin1String("Writeback")) || o.name.startsWith(QLatin1String("Virtual")))
            continue;
        const QString dir = drm.filePath(entry);
        o.connected = readLine(dir + QLatin1String("/status")) == QLatin1String("connected");
        o.enabled = o.connected && readLine(dir + QLatin1String("/enabled")) == QLatin1String("enabled");
        o.internal = isInternal(o.name);
        if (o.connected) {
            // EDID: 8 header bytes, then the size in cm at byte 21 (width) and 22 (height). A 0 means "not said"
            // (a projector, or the byte holds an aspect ratio).
            QFile f(dir + QLatin1String("/edid"));
            if (f.open(QIODevice::ReadOnly)) {
                const QByteArray edid = f.read(128);
                static const char head[] = "\x00\xff\xff\xff\xff\xff\xff\x00";
                if (edid.size() >= 23 && edid.startsWith(QByteArray(head, 8))) {
                    o.widthCm = uchar(edid[21]);
                    o.heightCm = uchar(edid[22]);
                    if (o.widthCm == 0 || o.heightCm == 0)
                        o.widthCm = o.heightCm = 0;
                }
            }
        }
        list.append(o);
    }
    return list;
}

QString DisplayInfo::readDevice(const QString &sysRoot)
{
    const QString dir = sysRoot + QLatin1String("/class/dmi/id/");
    return (readLine(dir + QLatin1String("sys_vendor")) + QLatin1Char(' ') + readLine(dir + QLatin1String("product_name")))
        .trimmed();
}

DisplayInfo::Verdict DisplayInfo::classify(const QList<Output> &outputs, QSize screen)
{
    const Output *external = nullptr;
    const Output *panel = nullptr;
    for (const Output &o : outputs) {
        if (!o.connected)
            continue;
        if (o.internal && !panel)
            panel = &o;
        else if (!o.internal && !external)
            external = &o;
    }
    if (external && !panel)
        return {true, QStringLiteral("%1 is connected and there is no built-in panel.").arg(external->name), true};
    if (panel && !external)
        return {false, QStringLiteral("Only the built-in panel (%1) is connected.").arg(panel->name), true};
    if (panel && external) {
        // A dock leaves the built-in panel "connected" but switched off. Which one shows the picture decides.
        if (external->enabled && !panel->enabled)
            return {true, QStringLiteral("%1 is showing and the built-in panel is off.").arg(external->name), true};
        if (panel->enabled && !external->enabled)
            return {false, QStringLiteral("The built-in panel is showing and %1 is not.").arg(external->name), true};
    }
    // Nothing readable (no sysfs in the sandbox), both showing (mirrored or extended) or both asleep: the screen size
    // is the next best clue.
    const bool deck = screen == QSize(1280, 800);
    const QString why = panel
        ? QStringLiteral("Both the built-in panel and %1 are connected and it is unclear which shows").arg(external->name)
        : QStringLiteral("No display information is readable");
    return {!deck, why + QStringLiteral(", so the screen size decides (%1 × %2).").arg(screen.width()).arg(screen.height()),
            false};
}

void DisplayInfo::refresh()
{
    const QString root = QStringLiteral("/sys");
    const QScreen *s = QGuiApplication::primaryScreen();
    const QSize screen = s ? s->size() : QSize();
    const QList<Output> outputs = readOutputs(root);
    Verdict v = classify(outputs, screen);
    // The panel and the screen sleeping make the connectors unclear for a while: keep what was clear before.
    if (!v.certain && m_verdict.certain)
        v = m_verdict;
    const QString device = readDevice(root);
    if (outputs == m_outputs && device == m_device && v.tv == m_verdict.tv && v.reason == m_verdict.reason && screen == m_screen)
        return;
    m_outputs = outputs;
    m_device = device;
    m_verdict = v;
    m_screen = screen;
    emit changed();
}
