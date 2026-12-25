#pragma once

#include <QHash>
#include <QList>
#include <QString>
#include <atomic>
#include <optional>

// Finds an episode's intro and end credits by the sound it shares with other episodes of its season: the same opening
// song and the same closing music, at other times in each episode. The fingerprint is a point every kHop seconds: 32 bits,
// each whether the energy difference of two neighbouring frequency bands rose or fell (Haitsma and Kalker), so it
// ignores loudness and tone changes from encoding. Blocking; call it from a worker.
namespace IntroFinder {
constexpr double kHop = 0.05;
constexpr int kRate = 11025; // about the rate the sound is analysed at: the bands go up to 3 kHz
// Of how intros are found. Raise it when a change would find other ranges: answers saved by another version are looked
// for again.
constexpr int kVersion = 2;

enum Part { Intro = 1, Credits = 2 };

struct Print {
    double start = 0; // seconds into the file of the first point
    double hop = kHop; // seconds between points (a whole number of samples, so near kHop)
    double span = 0; // seconds each point's frames cover
    QList<quint32> bits;
    QList<float> loud; // dBFS of the sound at each point
};
struct Range {
    double start = -1;
    double end = -1;
    bool valid() const { return start >= 0 && end > start; }
};
struct Match {
    Range a, b;
};
struct Found {
    Range intro, credits;
    int introVotes = 0; // how many compared episodes found that range (one is weak proof)
    int creditsVotes = 0;
};

// The fingerprint of mono samples that start `start` seconds into the file.
Print fingerprint(const QList<float> &mono, int rate, double start);
// The longest stretch both share, `minLen` to `maxLen` seconds; none when the longest is outside that. `same` is set when
// that stretch is most of the shorter print: the two are one recording (a copy, another release), not a shared intro.
std::optional<Match> match(const Print &a, const Print &b, double minLen, double maxLen, bool *same = nullptr);
// The range with its start moved towards where a nearby silence begins, and its end towards where one ends, by at most
// 1.5 s.
Range snap(const Print &p, Range r);
// The fingerprint of the first audio track from `from` to `to` seconds; empty when it can't be read.
Print readPrint(const QString &path, double from, double to, const std::atomic_bool *stop = nullptr);
// The running time in seconds, 0 when unknown.
double duration(const QString &path);
// The intro and credits (the `parts` asked for) of `target`, compared with each neighbour. Neighbours matched on the way
// by at least two pairs are in the result too. `stop` set: it ends soon, with what it has.
QHash<QString, Found> find(const QString &target, const QStringList &neighbours, const std::atomic_bool *stop = nullptr,
                           int parts = Intro | Credits);
// The parts the file's chapter names give, read as the player reads them (qml/SkipIntroButton.qml, creditsStart in
// qml/Player.qml): those needn't be looked for.
int namedParts(const QString &path);
} // namespace IntroFinder
