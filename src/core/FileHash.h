#pragma once

#include <QString>

// OpenSubtitles "moviehash": size plus the 64-bit sums of the first and last 64 KiB.
namespace FileHash {
QString of(const QString &path);
}
