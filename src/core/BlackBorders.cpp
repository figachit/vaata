#include "BlackBorders.h"
#include <QDebug>

#include "FrameGrabber.h"

#include <QFileInfo>
#include <algorithm>

namespace {

constexpr int kBlack = 24; // luma at or below this is near black
constexpr int kSamples = 8;
// A single bright frame may have dark edges of its own, which a crop would cut for the whole file.
constexpr int kUsable = 2;

// The first and last line holding picture: more than 1% of it brighter than near black. False when none does.
bool span(const QList<int> &bright, int length, int &first, int &last)
{
    first = -1;
    for (int i = 0; i < bright.size(); ++i) {
        if (bright[i] * 100 <= length)
            continue;
        if (first < 0)
            first = i;
        last = i;
    }
    return first >= 0;
}

// One side of the crop, rounded outward to even numbers. Borders under 1% are left alone.
void side(int from, int size, int full, int &start, int &length)
{
    if ((full - size) * 100 < full) {
        start = 0;
        length = full;
        return;
    }
    const int end = from + size;
    start = from - from % 2;
    length = std::min(full, end + end % 2) - start;
}

} // namespace

namespace BlackBorders {

QRect content(const QImage &frame)
{
    const QImage img = frame.convertToFormat(QImage::Format_RGB888);
    const int w = img.width(), h = img.height();
    QList<int> rows(h, 0), columns(w, 0);
    for (int y = 0; y < h; ++y) {
        const uchar *p = img.constScanLine(y);
        for (int x = 0; x < w; ++x, p += 3) {
            if (299 * p[0] + 587 * p[1] + 114 * p[2] > kBlack * 1000) {
                ++rows[y];
                ++columns[x];
            }
        }
    }
    int top = 0, bottom = 0, left = 0, right = 0;
    if (!span(rows, w, top, bottom) || !span(columns, h, left, right))
        return {};
    const QRect found(QPoint(left, top), QPoint(right, bottom));
    return qint64(found.width()) * found.height() * 4 < qint64(w) * h ? QRect() : found;
}

QString crop(const QList<QRect> &found, const QSize &frame)
{
    QRect all;
    for (const QRect &r : found)
        all |= r;
    if (all.isEmpty())
        return {};
    int x = 0, y = 0, w = 0, h = 0;
    side(all.x(), all.width(), frame.width(), x, w);
    side(all.y(), all.height(), frame.height(), y, h);
    if (w == frame.width() && h == frame.height())
        return {};
    return QStringLiteral("%1x%2+%3+%4").arg(w).arg(h).arg(x).arg(y);
}

QString detect(const QString &videoPath)
{
    // A disc folder has no single stream to measure.
    if (!QFileInfo(videoPath).isFile())
        return {};
    // Breadcrumbs for the log: a crash in FFmpeg leaves no message, so the last line says how far this got.
    qInfo() << "crop: grabbing frames from" << videoPath;
    const QList<QImage> frames = FrameGrabber::samples(videoPath, kSamples);
    qInfo() << "crop: got" << frames.size() << "frames";
    if (frames.isEmpty())
        return {};
    QList<QRect> found;
    for (const QImage &f : frames) {
        // A stream that changes size midway has no one crop.
        if (f.size() != frames.first().size())
            return {};
        if (const QRect r = content(f); !r.isEmpty())
            found << r;
    }
    if (found.size() < kUsable)
        return {};
    return crop(found, frames.first().size());
}

} // namespace BlackBorders
