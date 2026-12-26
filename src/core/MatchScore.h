#pragma once

#include <QString>

namespace MatchScore {

constexpr int kAccept = 70;

int score(const QString &want, int wantYear, const QString &name, const QString &original, int year, int rank);

double titleSimilarity(const QString &a, const QString &b);

bool isShortTitle(const QString &want, const QString &full);

// A clip of that name, not the film.
bool tooShort(double fileMinutes, int filmMinutes);

bool fits(double fileMinutes, int filmMinutes);

} // namespace MatchScore
