#include "FrameMeter.h"

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QScreen>

#include <algorithm>

namespace {

// The memory only this process uses plus its share of what is shared (PSS), in MB; -1 when the kernel doesn't say.
double memoryMb()
{
    QFile f(QStringLiteral("/proc/self/smaps_rollup"));
    if (!f.open(QIODevice::ReadOnly))
        return -1;
    const QList<QByteArray> lines = f.readAll().split('\n');
    for (const QByteArray &line : lines)
        if (line.startsWith("Pss:"))
            return line.mid(4).simplified().split(' ').first().toDouble() / 1024;
    return -1;
}

double tenth(double v)
{
    return qRound(v * 10) / 10.0;
}

} // namespace

void FrameMeter::start(QQuickWindow *window)
{
    if (!window)
        return;
    m_window = window;
    m_gaps.clear();
    m_clock.invalidate();
    connect(window, &QQuickWindow::frameSwapped, this, &FrameMeter::frameShown, Qt::DirectConnection);
    connect(window, &QQuickWindow::frameSwapped, window, &QQuickWindow::update);
    window->update();
}

void FrameMeter::frameShown()
{
    const QMutexLocker lock(&m_mutex);
    if (m_clock.isValid())
        m_gaps.append(double(m_clock.nsecsElapsed()) / 1e6);
    m_clock.start();
}

QByteArray FrameMeter::stop(const QString &label)
{
    if (!m_window)
        return {};
    disconnect(m_window, &QQuickWindow::frameSwapped, this, nullptr);
    disconnect(m_window, &QQuickWindow::frameSwapped, m_window, &QQuickWindow::update);
    const QMutexLocker lock(&m_mutex);
    QJsonObject out = summary(m_gaps, 1000 / m_window->screen()->refreshRate());
    out.insert("label", label);
    out.insert("memory", tenth(memoryMb()));
    return QJsonDocument(out).toJson(QJsonDocument::Compact);
}

QJsonObject FrameMeter::summary(QList<double> gaps, double interval)
{
    if (gaps.isEmpty())
        return {{"frames", 0}};
    std::sort(gaps.begin(), gaps.end());
    const auto at = [&gaps](double share) { return tenth(gaps.at(qsizetype(share * double(gaps.size() - 1)))); };
    const auto late = std::count_if(gaps.cbegin(), gaps.cend(), [interval](double gap) { return gap > interval * 1.5; });
    return {{"frames", gaps.size()}, {"median", at(0.5)}, {"p99", at(0.99)}, {"worst", at(1)}, {"missed", qint64(late)}};
}
