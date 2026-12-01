#pragma once

#include <QImage>
#include <QList>
#include <QString>

// Picks a representative still from a video file with FFmpeg: decodes a
// frame at three points between 20% and 60% of the running time (past intros,
// before credits), scores each by contrast and brightness so black frames and
// fades lose, and saves the best one as a 16:9-friendly JPEG.
namespace FrameGrabber {
// `seed` varies the sample points per file. Returns false when the file has
// no decodable video. Blocking; call it from a worker thread.
bool grab(const QString &videoPath, const QString &jpegPath, quint32 seed, int width = 480);
// The frame at (or just after) `seconds`, e.g. for a chapter thumbnail.
bool grabAt(const QString &videoPath, const QString &jpegPath, double seconds, int width = 400);
// Up to `count` frames from 10% to 90% of the running time, at the stored size. Empty when the video can't be read,
// has no known length, or is stored rotated.
QList<QImage> samples(const QString &videoPath, int count);
} // namespace FrameGrabber
