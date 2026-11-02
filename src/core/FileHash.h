#pragma once

#include <QString>

// OpenSubtitles "moviehash": file size plus the 64-bit sums of the first and
// last 64 KiB. Cheap (reads 128 KiB) and the same for a file after it is
// moved or renamed. Empty for folders and files under 64 KiB.
namespace FileHash {
QString of(const QString &path);
}
