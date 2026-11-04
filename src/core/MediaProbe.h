#pragma once

#include <QVariantMap>

// The format and streams of a media file, read with FFmpeg (headers only, no
// decoding), for the File info dialog. Keys: path, size, container,
// duration (s), bitrate (bit/s), video / audio / subtitles (lists of maps
// with codec, language, languageName, title, default; video adds width, height, fps, hdr;
// audio adds channels). Only path and size when the file can't be read.
// Blocking; call it from a worker thread.
namespace MediaProbe {
QVariantMap probe(const QString &path);
} // namespace MediaProbe
