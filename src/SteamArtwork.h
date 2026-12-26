#pragma once

#include <QByteArray>
#include <QString>

class QSettings;

namespace SteamArtwork {
void installForShortcut();
bool syncFile(const QString &dest, const QByteArray &bytes, QSettings &settings);
} // namespace SteamArtwork
