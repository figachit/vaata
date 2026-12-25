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

// The audio and subtitle tracks in the file's order, with mpv's names for things (type "audio" or "sub", lang, title, codec,
// default, forced, demux-channel-count). Blocking.
QVariantList tracks(const QString &path);

// Only the length, in seconds. 0: the file can't be read. -1: it doesn't say (DVD images, VOBs, transport streams: FFmpeg
// can only guess from timestamps, which start over in the middle of a disc). Blocking; reads little more than the headers.
double duration(const QString &path);
} // namespace MediaProbe
