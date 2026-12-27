#pragma once

#include <QStringList>

class QQuickItem;

// The idea is from Hyperbox's LayoutAudit (github.com/daedlock/hyperbox).
namespace LayoutAudit {
QStringList run(QQuickItem *root);
}
