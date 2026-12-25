#pragma once

#include <QString>
#include <QVariantMap>

// Telling the copies of one movie apart: what a file's quality is called, and which copy is the better one.
namespace MovieVersion {

// "4K HDR", "1080p". By the larger class of width and height, so a widescreen 3840x1600 is 4K. Empty when the size is unknown.
QString quality(int width, int height, bool hdr);

// Whether copy `a` comes before `b` (rows of `items`): resolution, then HDR, then bitrate, then the last added. A file whose
// quality isn't known comes last.
bool better(const QVariantMap &a, const QVariantMap &b);

} // namespace MovieVersion
