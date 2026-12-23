#pragma once

#include <QString>

// Until its rename the app was Kinazala (Flatpak ID org.kinazala.Kinazala). The new app starts with empty folders, so its
// first run copies the old app's library, settings and picture cache once. This is the one place that still names the old
// app. Delete this file, its test and the manifest's permission for the old folder once nobody runs the old version.
namespace LegacyMigration {

// The old app's folder (~/.var/app/<old id>). Only readable when the manifest grants it.
QString oldRoot();
// The old Flatpak ID, to recognise shortcuts the old app added to Steam.
QString oldAppId();

// Copies the old library, settings and cache into the new app's folders when the new library does not exist yet, and
// rewrites the picture paths the library stores so they point into the new cache. Returns true when it copied.
// Nothing is changed in the old folder. A half-done copy is never taken for a finished one: the library appears last.
bool run(const QString &oldRoot, const QString &dataDir, const QString &cacheDir, const QString &settingsFile);

} // namespace LegacyMigration
