#pragma once

#include <QString>

// The app was Kinazala before. Delete this file, its test and the manifest's permission once nobody runs that
// version.
namespace LegacyMigration {

QString oldRoot();
QString oldAppId();

bool run(const QString &oldRoot, const QString &dataDir, const QString &cacheDir, const QString &settingsFile);

} // namespace LegacyMigration
