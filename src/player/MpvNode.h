#pragma once

#include <QVariant>
#include <QtGlobal>
#include <mpv/client.h>

// Conversions between QVariant and mpv_node (after mpv's qthelper.hpp).
namespace MpvNode {

QVariant toVariant(const mpv_node *node);

// A track language's name ("eng", "en", "zh-Hans" -> English, English, Chinese); an unknown code as it is.
QString languageName(const QString &code);
// A track as the Audio and Subtitles panels name it: the language, then the title unless it only says the language.
QString trackName(const QString &lang, const QString &title);

// True when a loaded file has video but none of it plays: mpv drops a track it can't decode. A cover picture isn't video.
bool videoDropped(const QVariantList &tracks);

// RAII holder for an mpv_node built from a QVariant.
class Builder {
    Q_DISABLE_COPY_MOVE(Builder) // owns the allocated strings and lists
public:
    explicit Builder(const QVariant &v);
    ~Builder();
    mpv_node *node() { return &m_node; }

private:
    void set(mpv_node *dst, const QVariant &src);
    void free(mpv_node *dst);
    mpv_node m_node;
};

} // namespace MpvNode
