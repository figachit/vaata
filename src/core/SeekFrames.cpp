#include "SeekFrames.h"

#include "DiscInfo.h"
#include "FrameGrabber.h"

#include <QtConcurrentRun>

struct SeekFrames::Film {
    QString path;
    std::unique_ptr<FrameGrabber::Reader> reader;
};

SeekFrames::SeekFrames(QObject *parent)
    : QObject(parent)
    , m_film(std::make_shared<Film>())
{
    m_pool.setMaxThreadCount(1);
    connect(&m_watcher, &QFutureWatcher<QImage>::finished, this, &SeekFrames::finished);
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
    m_last = wish;
    if (m_busy)
        m_next = wish;
    else
        start(wish);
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
    (void)QtConcurrent::run(&m_pool, [film = m_film]() { *film = {}; });
}

void SeekFrames::start(const Wish &wish)
{
    m_busy = true;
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
    if (!m_late && !image.isNull()) {
        m_image = image;
        ++m_number;
        emit sourceChanged();
    }
    m_late = m_busy = false;
    if (const auto next = std::exchange(m_next, std::nullopt))
        start(*next);
}
