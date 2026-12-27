#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// A 3000-card QVariantList converts to JS at once (170 ms). This converts a card when it shows.
class CardList : public QObject {
    Q_OBJECT
    Q_PROPERTY(int count READ count CONSTANT)
    Q_PROPERTY(QStringList keys READ keys CONSTANT)
public:
    explicit CardList(const QVariantList &cards, QObject *parent = nullptr);
    int count() const { return int(m_cards.size()); }
    const QStringList &keys() const { return m_keys; }
    Q_INVOKABLE QVariantMap at(int index) const;

private:
    QVariantList m_cards;
    QStringList m_keys;
};
