#pragma once

#include <QImage>
#include <QList>
#include <QString>

namespace FrameGrabber {
bool grab(const QString &videoPath, const QString &jpegPath, quint32 seed, int width = 480);
bool grabAt(const QString &videoPath, const QString &jpegPath, double seconds, int width = 400);
QList<QImage> samples(const QString &videoPath, int count);
} // namespace FrameGrabber
