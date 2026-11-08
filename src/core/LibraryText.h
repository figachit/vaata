#pragma once

#include <QJsonArray>
#include <QString>
#include <QStringList>

// meta_state values (items, shows)
enum MetaState { MetaPending = 0, MetaDone = 1, MetaUnmatched = 2 };

// Text helpers Library.cpp and LibraryUpkeep.cpp share (defined in Library.cpp).
namespace LibraryText {
QString sortKey(const QString &title); // for sorting: no leading article, lower case
QString yearOf(const QString &date); // "1995-12-15" -> "1995"
QStringList genreNames(const QJsonArray &genres); // TMDB genre objects -> names
} // namespace LibraryText
