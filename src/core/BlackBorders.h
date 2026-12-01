#pragma once

#include <QImage>
#include <QList>
#include <QRect>
#include <QString>

// Black borders that are part of the video itself, which Fill leaves out. It errs toward keeping black: cutting into
// the picture is worse.
namespace BlackBorders {
// The part of a frame that is not near black. Empty when it covers under a quarter of the frame, so a dark scene says
// nothing about the borders.
QRect content(const QImage &frame);
// mpv's video-crop ("WxH+X+Y", stored pixels) for everything the frames showed; "" for no crop.
QString crop(const QList<QRect> &found, const QSize &frame);
// Measures frames from across the video; "" when there is nothing to crop or it can't be read. Blocking; call it from
// a worker thread.
QString detect(const QString &videoPath);
} // namespace BlackBorders
