#pragma once

#include <QString>
#include <QVariantMap>

namespace MovieVersion {

// A widescreen 3840x1600 is 4K.
QString quality(int width, int height, bool hdr);

bool better(const QVariantMap &a, const QVariantMap &b);

} // namespace MovieVersion
