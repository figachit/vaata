#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// A list of cards kept in C++. Handing QML a 3000-card QVariantList converts every card to a JS object at once (about 170 ms);
// this converts a card only when a visible cover asks for it.
class CardList : public QObject {
    Q_OBJECT
    Q_PROPERTY(int count READ count CONSTANT)
    Q_PROPERTY(QStringList keys READ keys CONSTANT) // "type:id" of each card, as Theme.cardKey
public:
    explicit CardList(const QVariantList &cards, QObject *parent = nullptr);
    int count() const { return int(m_cards.size()); }
    const QStringList &keys() const { return m_keys; }
    Q_INVOKABLE QVariantMap at(int index) const;

private:
    QVariantList m_cards;
    QStringList m_keys;
};
