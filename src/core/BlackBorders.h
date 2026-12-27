#pragma once

#include <QImage>
#include <QList>
#include <QRect>
#include <QString>

// Errs toward keeping black: cutting into the picture is worse.
namespace BlackBorders {
// Empty under a quarter of the frame: a dark scene says nothing about borders.
QRect content(const QImage &frame);
QString crop(const QList<QRect> &found, const QSize &frame);
QString detect(const QString &videoPath);
} // namespace BlackBorders
