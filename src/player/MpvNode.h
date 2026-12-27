#pragma once

#include "core/DiscInfo.h"

#include <QVariant>
#include <QtGlobal>
#include <mpv/client.h>

// After mpv's qthelper.hpp.
namespace MpvNode {

QVariant toVariant(const mpv_node *node);

QString languageName(const QString &code);
QString trackName(const QString &lang, const QString &title);

// mpv drops a track it can't decode. A cover isn't video.
bool videoDropped(const QVariantList &tracks);

void load(mpv_handle *mpv, const QString &url, double start, const DiscInfo::SideFiles &beside = {});

void command(mpv_handle *mpv, const QVariantList &args);

DiscInfo::SideKinds sideKinds(mpv_handle *mpv);

class Builder {
    Q_DISABLE_COPY_MOVE(Builder)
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
