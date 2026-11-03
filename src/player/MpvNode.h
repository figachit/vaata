#pragma once

#include <QVariant>
#include <QtGlobal>
#include <mpv/client.h>

// Conversions between QVariant and mpv_node (after mpv's qthelper.hpp).
namespace MpvNode {

QVariant toVariant(const mpv_node *node);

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
