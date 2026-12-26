#pragma once

#include <QVariantMap>

namespace MediaProbe {
QVariantMap probe(const QString &path);

QVariantList tracks(const QString &path);

// 0: can't be read. -1: it doesn't say (VOB, TS: a disc's timestamps start over).
double duration(const QString &path);
} // namespace MediaProbe
