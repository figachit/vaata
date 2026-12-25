#include "LayoutAudit.h"

#include <QFont>
#include <QFontInfo>
#include <QQuickItem>
#include <QRegularExpression>

#include <algorithm>

namespace {

// A pixel of rounding is not a fault.
constexpr qreal kSlack = 1.5;
// Two texts have to overlap by this much each way: line boxes have air around the letters.
constexpr qreal kOverlap = 4;
// Texts are compared when they meet within this many parents: farther apart, one is a layer over the other (a menu or a
// dialog over a page).
constexpr int kNearby = 5;
// A wrapped text is squeezed when it takes this many lines, or is cut, in a column narrower than this many letter heights.
constexpr int kSqueezedLines = 4;
constexpr qreal kSqueezedEms = 8;

struct DrawnText {
    const QQuickItem *item;
    QRectF glyphs; // in root's coordinates, clipped to what shows
};

struct Context {
    QRectF clip; // what can show, in root's coordinates
    const QQuickItem *control = nullptr; // the button, row or switch around the item
    bool scrollsSideways = false;
};

QString nameOf(const QQuickItem *item)
{
    static const QRegularExpression generated(QStringLiteral("(_QMLTYPE_\\d+|_QML_\\d+)+$"));
    QString name = QString::fromLatin1(item->metaObject()->className()).remove(generated);
    if (name.startsWith(QLatin1String("QQuick")))
        name.remove(0, 6);
    return item->objectName().isEmpty() ? name : name + QLatin1Char('#') + item->objectName();
}

// "Row > Button > Label "Play"": the nearest parents that are components of the app, then the text.
QString where(const QQuickItem *item)
{
    QStringList parts;
    for (const QQuickItem *p = item->parentItem(); p && parts.size() < 3; p = p->parentItem())
        if (QByteArrayView(p->metaObject()->className()).contains("_QMLTYPE_"))
            parts.prepend(nameOf(p));
    parts << QStringLiteral("\"%1\"").arg(item->property("text").toString().simplified().left(40));
    return parts.join(QLatin1String(" > "));
}

// The letters' own rectangle in the item, by the text's alignment.
QRectF glyphRect(const QQuickItem *t)
{
    const qreal w = t->property("contentWidth").toReal(), h = t->property("contentHeight").toReal();
    const qreal left = t->property("leftPadding").toReal(), top = t->property("topPadding").toReal();
    const qreal roomX = t->width() - left - t->property("rightPadding").toReal() - w;
    const qreal roomY = t->height() - top - t->property("bottomPadding").toReal() - h;
    const int across = t->property("horizontalAlignment").toInt(), down = t->property("verticalAlignment").toInt();
    const qreal x = across == Qt::AlignRight ? roomX : across == Qt::AlignHCenter ? roomX / 2 : 0;
    const qreal y = down == Qt::AlignBottom ? roomY : down == Qt::AlignVCenter ? roomY / 2 : 0;
    return {left + x, top + y, w, h};
}

// How many parents up from each the two items first meet (the larger of the two counts).
int distance(const QQuickItem *a, const QQuickItem *b)
{
    int up = 0;
    for (const QQuickItem *p = a; p; p = p->parentItem(), ++up)
        if (p == b || p->isAncestorOf(b)) {
            int other = 0;
            for (const QQuickItem *q = b; q != p; q = q->parentItem())
                ++other;
            return std::max(up, other);
        }
    return up;
}

struct Audit {
    QQuickItem *root;
    QStringList found;
    QList<DrawnText> texts;

    void say(const QString &problem, const QQuickItem *item)
    {
        const QString line = problem + QLatin1String(": ") + where(item);
        if (!found.contains(line))
            found << line;
    }

    void text(const QQuickItem *t, const Context &in)
    {
        const bool wraps = t->property("wrapMode").toInt() != 0; // Text.NoWrap
        const bool elides = t->property("elide").toInt() != Qt::ElideNone;
        const QRectF glyphs = glyphRect(t);
        const qreal room = t->width() - t->property("leftPadding").toReal() - t->property("rightPadding").toReal();
        if (glyphs.width() > room + kSlack && !elides)
            say(wraps ? QStringLiteral("a word wider than its box") : QStringLiteral("text wider than its box"), t);
        if (glyphs.height() > t->height() + kSlack && !t->clip())
            say(QStringLiteral("text taller than its box"), t);
        const int size = QFontInfo(t->property("font").value<QFont>()).pixelSize();
        if (wraps && (t->property("lineCount").toInt() >= kSqueezedLines || t->property("truncated").toBool())
            && room < size * kSqueezedEms)
            say(QStringLiteral("text squeezed into a narrow column"), t);

        const QRectF drawn = t->mapRectToItem(root, glyphs);
        const QRectF shows = drawn & in.clip;
        if (shows.isEmpty())
            return;
        if (!in.scrollsSideways && (drawn.left() < in.clip.left() - kSlack || drawn.right() > in.clip.right() + kSlack))
            say(QStringLiteral("text cut off at the side"), t);
        if (in.control) {
            const QRectF box = in.control->mapRectToItem(root, QRectF(0, 0, in.control->width(), in.control->height()));
            // On the control's own line: a caption under a round button may be wider than it.
            if (box.top() <= drawn.center().y() && drawn.center().y() <= box.bottom()
                && (drawn.left() < box.left() - kSlack || drawn.right() > box.right() + kSlack))
                say(QStringLiteral("text sticks out of its control"), t);
        }
        texts.append({t, shows});
    }

    void walk(QQuickItem *item, Context in, qreal opacity)
    {
        opacity *= item->opacity();
        if (!item->isVisible() || opacity < 0.05)
            return;
        if (item->inherits("QQuickText")) {
            if (!item->property("text").toString().isEmpty())
                text(item, in);
            return;
        }
        if (item->clip())
            in.clip &= item->mapRectToItem(root, QRectF(0, 0, item->width(), item->height()));
        if (item->inherits("QQuickAbstractButton"))
            in.control = item;
        if (item->inherits("QQuickFlickable") && item->property("contentWidth").toReal() > item->width() + 1)
            in.scrollsSideways = true;
        const QList<QQuickItem *> children = item->childItems();
        for (QQuickItem *child : children)
            walk(child, in, opacity);
    }

    void overlaps()
    {
        for (qsizetype i = 0; i < texts.size(); ++i)
            for (qsizetype j = i + 1; j < texts.size(); ++j) {
                const QRectF both = texts[i].glyphs & texts[j].glyphs;
                if (both.width() > kOverlap && both.height() > kOverlap && distance(texts[i].item, texts[j].item) <= kNearby)
                    say(QStringLiteral("texts on each other: %1 and").arg(where(texts[i].item)), texts[j].item);
            }
    }
};

} // namespace

QStringList LayoutAudit::run(QQuickItem *root)
{
    Audit audit{root, {}, {}};
    audit.walk(root, {QRectF(0, 0, root->width(), root->height()), nullptr, false}, 1);
    audit.overlaps();
    return audit.found;
}
