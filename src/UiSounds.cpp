#include "UiSounds.h"

#include "core/AppSettings.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QSoundEffect>
#include <QUrl>

namespace {

// Which cue wins when one press raises several: the more it tells, the
// higher. Unknown cues rank lowest.
int rank(const QString &cue)
{
    static const QStringList order{"edge", "move", "activate", "type", "adjust", "hold", "choose", "switch",
                                   // Opening or closing outranks the press that did it: one sound, not two.
                                   "page-close", "menu-close", "page-open", "menu-open", "info", "connect", "toggle-off",
                                   "toggle-on", "remove", "disconnect", "success", "warning", "error"};
    return int(order.indexOf(cue));
}

constexpr int kGatherMs = 40; // cues from one press arrive within a frame or two
constexpr int kInputWindowMs = 400; // how long after input a cue still answers it
constexpr int kRepeatGapMs = 45; // held d-pad: at most one tick per this gap
constexpr int kQuietAfterInputMs = 1500; // a toast this soon after a press is that press's
constexpr float kVolume = 0.45f; // under the film's level, never startling

} // namespace

UiSounds::UiSounds(AppSettings *settings, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_dir(QCoreApplication::applicationDirPath() + "/../share/kinazala/sounds/")
{
    m_clock.start();
    m_gather.setSingleShot(true);
    m_gather.setInterval(kGatherMs);
    connect(&m_gather, &QTimer::timeout, this, &UiSounds::flush);
    // Loaded up front: a sound decoded on first use would come late.
    for (const QFileInfo &f : QDir(m_dir).entryInfoList({"*.wav"}, QDir::Files))
        effect(f.completeBaseName());
}

void UiSounds::input()
{
    m_lastInput = m_clock.elapsed();
}

void UiSounds::play(const QString &cue)
{
    if (m_clock.elapsed() - m_lastInput > kInputWindowMs)
        return;
    queue(cue);
}

void UiSounds::notify(const QString &cue)
{
    // A toast that confirms what was just pressed adds nothing to that
    // press's own sound; only one that comes by itself is heard.
    if (cue == QLatin1String("info") && m_clock.elapsed() - m_lastInput <= kQuietAfterInputMs)
        return;
    queue(cue);
}

void UiSounds::setSuppressed(bool s)
{
    if (m_suppressed == s)
        return;
    m_suppressed = s;
    emit suppressedChanged();
}

void UiSounds::queue(const QString &cue)
{
    if (!m_settings->uiSounds() || m_suppressed)
        return;
    if (m_pending.isEmpty() || rank(cue) > rank(m_pending))
        m_pending = cue;
    if (!m_gather.isActive())
        m_gather.start();
}

void UiSounds::flush()
{
    const QString cue = std::exchange(m_pending, QString());
    const qint64 now = m_clock.elapsed();
    // A held d-pad repeats fast; a tick per repeat would buzz.
    if (cue == m_lastCue && now - m_lastPlayed < kRepeatGapMs)
        return;
    if (QSoundEffect *e = effect(cue)) {
        e->play();
        m_lastCue = cue;
        m_lastPlayed = now;
    }
}

QSoundEffect *UiSounds::effect(const QString &cue)
{
    if (const auto it = m_effects.constFind(cue); it != m_effects.constEnd())
        return *it;
    QSoundEffect *e = nullptr;
    const QString file = m_dir + cue + ".wav";
    if (QFileInfo::exists(file)) {
        e = new QSoundEffect(this);
        e->setSource(QUrl::fromLocalFile(file));
        e->setVolume(kVolume);
    }
    m_effects.insert(cue, e); // also remembers a missing file
    return e;
}
