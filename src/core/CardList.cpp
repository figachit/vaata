#include "CardList.h"

CardList::CardList(const QVariantList &cards, QObject *parent)
    : QObject(parent)
    , m_cards(cards)
{
    m_keys.reserve(cards.size());
    for (const QVariant &v : cards) {
        const QVariantMap c = v.toMap();
        m_keys.append(c.value("type").toString() + QLatin1Char(':') + c.value("id").toString());
    }
}

QVariantMap CardList::at(int index) const
{
    return index >= 0 && index < m_cards.size() ? m_cards.at(index).toMap() : QVariantMap();
}
