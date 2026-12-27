#pragma once

#include <QHash>
#include <QList>
#include <QString>
#include <atomic>
#include <optional>

// 32 bits per point, after Haitsma and Kalker: loudness and encoding don't change them.
namespace IntroFinder {
constexpr double kHop = 0.05;
constexpr int kRate = 11025;
// Raise it when a change would find other ranges.
constexpr int kVersion = 2;

enum Part { Intro = 1, Credits = 2 };

struct Print {
    double start = 0;
    double hop = kHop;
    double span = 0;
    QList<quint32> bits;
    QList<float> loud;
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
    int introVotes = 0;
    int creditsVotes = 0;
};

Print fingerprint(const QList<float> &mono, int rate, double start);
std::optional<Match> match(const Print &a, const Print &b, double minLen, double maxLen, bool *same = nullptr);
Range snap(const Print &p, Range r);
Print readPrint(const QString &path, double from, double to, const std::atomic_bool *stop = nullptr);
double duration(const QString &path);
QHash<QString, Found> find(const QString &target, const QStringList &neighbours, const std::atomic_bool *stop = nullptr,
                           int parts = Intro | Credits);
// Reads chapter names as the player does (qml/SkipIntroButton.qml, creditsStart in qml/Player.qml).
int namedParts(const QString &path);
} // namespace IntroFinder
