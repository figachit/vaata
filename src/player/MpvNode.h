#pragma once

#include <QVariant>
#include <mpv/client.h>

// Conversions between QVariant and mpv_node (after mpv's qthelper.hpp).
namespace MpvNode {

QVariant toVariant(const mpv_node *node);

// RAII holder for an mpv_node built from a QVariant.
class Builder {
public:
    explicit Builder(const QVariant &v);
    ~Builder();
    mpv_node *node() { return &m_node; }

private:
    void set(mpv_node *dst, const QVariant &src);
    void free(mpv_node *dst);
    mpv_node m_node;
};

}
