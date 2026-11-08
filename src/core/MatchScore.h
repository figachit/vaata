#pragma once

#include <QString>

// How sure a TMDB search result is the title a file names, 0-100. A lookup
// only takes a result that reaches kAccept; otherwise the title stays
// unidentified (shown by its cleaned file name) for the user to Identify.
// Title up to 60 (equal after normalising, else the share of words in
// common), year +30 equal / +20 one off / +10 unknown / -10 different, TMDB's
// first result +10, second +5.
namespace MatchScore {

constexpr int kAccept = 70;

// want / wantYear: what the file (or folder) name says; name / original /
// year: the result's; rank: its place in TMDB's list (0 = first).
int score(const QString &want, int wantYear, const QString &name, const QString &original, int year, int rank);

// How alike two titles are, 0-1: 1 when equal after normalising (case,
// punctuation, a leading article), otherwise the share of words in common.
double titleSimilarity(const QString &a, const QString &b);

} // namespace MatchScore
