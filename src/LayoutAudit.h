#pragma once

#include <QStringList>

class QQuickItem;

// Finds what looks broken in a drawn screen, for the tests and the script step `audit`: text that does not fit its box or
// its control, text cut off at the side, text squeezed into a narrow column, and texts drawn on each other. The idea is
// from Hyperbox's LayoutAudit (github.com/daedlock/hyperbox).
namespace LayoutAudit {
// One line per problem, for everything visible under root (a window's contentItem, or one control). Call it once the
// layout and the animations have settled.
QStringList run(QQuickItem *root);
} // namespace LayoutAudit
