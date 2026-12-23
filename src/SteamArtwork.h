#pragma once

#include <QByteArray>
#include <QString>

class QSettings;

// Puts the app's artwork (capsule, wide capsule, hero, logo) and its logo layout into Steam's grid folder for every non-Steam shortcut that runs it, and keeps them current when a build changes them. A file the user replaced is left alone. Steam shows new images after its library refreshes.
namespace SteamArtwork {
void installForShortcut();
// Writes bytes to dest when it is missing or still what this app wrote last time (kept in settings). Returns true when it wrote.
bool syncFile(const QString &dest, const QByteArray &bytes, QSettings &settings);
} // namespace SteamArtwork
