#include "SeekFrames.h"

#include "DiscInfo.h"
#include "FrameGrabber.h"

#include <QtConcurrentRun>

namespace {
constexpr int kGapMs = 80;
}

struct SeekFrames::Film {
    QString path;
    std::unique_ptr<FrameGrabber::Reader> reader;
};

SeekFrames::SeekFrames(QObject *parent, int restMs)
    : QObject(parent)
    , m_film(std::make_shared<Film>())
{
    m_pool.setMaxThreadCount(1);
    m_gap.setSingleShot(true);
    m_gap.setInterval(kGapMs);
    m_rest.setSingleShot(true);
    m_rest.setInterval(restMs);
    connect(&m_watcher, &QFutureWatcher<QImage>::finished, this, &SeekFrames::finished);
    connect(&m_gap, &QTimer::timeout, this, &SeekFrames::next);
    connect(&m_rest, &QTimer::timeout, this, &SeekFrames::letGo);
}

QString SeekFrames::source() const
{
    return m_image.isNull() ? QString() : QStringLiteral("image://seek/%1").arg(m_number);
}

void SeekFrames::want(const QString &path, double seconds, int width)
{
    const Wish wish{path, seconds, width};
    if (m_last == wish)
        return;
    m_last = m_next = wish;
    next();
}

void SeekFrames::clear()
{
    m_last.reset();
    m_next.reset();
    m_late = m_busy;
    if (m_image.isNull())
        return;
    m_image = {};
    emit sourceChanged();
}

void SeekFrames::close()
{
    clear();
    letGo();
}

// An open 4K film holds about 170 MB.
void SeekFrames::letGo()
{
    (void)QtConcurrent::run(&m_pool, [film = m_film]() { *film = {}; });
}

void SeekFrames::next()
{
    if (!m_next || m_busy || m_gap.isActive())
        return;
    const Wish wish = *m_next;
    m_next.reset();
    m_busy = true;
    m_gap.start();
    m_rest.start();
    m_watcher.setFuture(QtConcurrent::run(&m_pool, [film = m_film, wish]() {
        if (film->path != wish.path) {
            film->reader = DiscInfo::isDisc(wish.path) ? nullptr : std::make_unique<FrameGrabber::Reader>(wish.path);
            film->path = wish.path;
        }
        return film->reader ? film->reader->at(wish.seconds, wish.width) : QImage();
    }));
}

void SeekFrames::finished()
{
    const QImage image = m_watcher.result();
    if (!m_late && !image.isNull() && image.cacheKey() != m_image.cacheKey()) {
        m_image = image;
        ++m_number;
        emit sourceChanged();
    }
    m_late = m_busy = false;
    next();
}
