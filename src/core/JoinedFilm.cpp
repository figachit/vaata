#include "JoinedFilm.h"

#include "FilenameParser.h"

#include <QDir>
#include <QFileInfo>
#include <QMap>
#include <QRegularExpression>
#include <QSet>
#include <algorithm>

namespace {

// The next n bytes as they are, so a name may hold ; and ,.
QString quoted(const QString &text)
{
    return QLatin1Char('%') + QString::number(text.toUtf8().size()) + QLatin1Char('%') + text;
}

QString segment(const QString &path, double seconds)
{
    return quoted(path) + QStringLiteral(",length=") + QString::number(seconds, 'f', 6);
}

QList<QVariantMap> ofType(const QVariant &file, const QString &type)
{
    QList<QVariantMap> out;
    for (const QVariant &t : file.toList())
        if (t.toMap().value(QStringLiteral("type")) == type)
            out.append(t.toMap());
    return out;
}

// How many of mpv's tracks of a type are the files' own. The ones after them are subtitle files.
qsizetype ownTracks(const QVariantList &files, const QString &type)
{
    qsizetype most = 0;
    for (const QVariant &f : files)
        most = std::max(most, ofType(f, type).size());
    return most;
}

} // namespace

namespace JoinedFilm {

bool tracksDiffer(const QVariantList &files)
{
    auto names = [](const QVariant &file) {
        QStringList out;
        for (const QString &type : {QStringLiteral("audio"), QStringLiteral("sub")})
            for (const QVariantMap &t : ofType(file, type))
                out << type << t.value("lang").toString() << t.value("title").toString();
        return out;
    };
    return std::any_of(files.cbegin(), files.cend(), [&](const QVariant &f) { return names(f) != names(files.first()); });
}

QString sameTrack(const QVariantList &files, const QString &type, int from, int to, const QString &id)
{
    bool isNumber = false;
    const int n = id.toInt(&isNumber);
    if (!isNumber || n > ownTracks(files, type))
        return id;
    const QList<QVariantMap> theirs = ofType(files.value(to), type);
    const QVariantMap want = ofType(files.value(from), type).value(n - 1);
    auto alike = [&](const QVariantMap &t, bool title) {
        return t.value("lang").toString() == want.value("lang").toString()
            && (!title || t.value("title").toString() == want.value("title").toString());
    };
    for (const bool title : {true, false}) {
        if (n <= theirs.size() && alike(theirs.at(n - 1), title))
            return id;
        for (qsizetype i = 0; i < theirs.size(); ++i)
            if (alike(theirs.at(i), title))
                return QString::number(i + 1);
    }
    return {};
}

QVariantList tracksOf(const QVariantList &tracks, const QVariantList &files, int at)
{
    if (files.isEmpty())
        return tracks;
    QVariantList out;
    for (const QVariant &v : tracks) {
        QVariantMap t = v.toMap();
        const QString type = t.value("type").toString();
        const int n = t.value("id").toInt();
        if (type != QLatin1String("video") && n <= ownTracks(files, type)) {
            const QList<QVariantMap> theirs = ofType(files.value(at), type);
            if (n > theirs.size())
                continue; // silent in this file
            const QVariantMap &own = theirs.at(n - 1);
            for (auto it = own.cbegin(); it != own.cend(); ++it)
                t[it.key()] = it.value();
        }
        out.append(t);
    }
    return out;
}

bool canJoin(const QString &path)
{
    static const QSet<QString> noLength{"iso", "img", "vob", "ts", "m2ts", "mts", "mpg", "mpeg"};
    const QString name = path.section(QLatin1Char('/'), -1);
    return FilenameParser::isVideoFile(name) && !noLength.contains(QFileInfo(name).suffix().toLower());
}

QList<Subtitles> subtitles(const QStringList &parts)
{
    // The folders mpv is told to look in for a single video (MpvItem, sub-file-paths). Only text formats: joined, mpv
    // refuses the others (.sub, .idx), and with them the whole film.
    static const QStringList folders{".", "subs", "Subs", "subtitles", "Subtitles", "Sub", "sub"};
    static const QStringList filters{"*.srt", "*.ass", "*.ssa", "*.vtt"};
    static const QRegularExpression language(QStringLiteral("^[a-zA-Z]{2,3}$"));
    QMap<QString, QStringList> bySuffix; // ".en.srt" -> a file per part
    for (qsizetype i = 0; i < parts.size(); ++i) {
        const QFileInfo part(parts.at(i));
        const QString base = part.completeBaseName() + QLatin1Char('.');
        for (const QString &folder : folders) {
            const QDir dir(part.absoluteDir().filePath(folder));
            for (const QFileInfo &fi : dir.entryInfoList(filters, QDir::Files, QDir::Name)) {
                if (!fi.fileName().startsWith(base, Qt::CaseInsensitive))
                    continue;
                QStringList &files = bySuffix[fi.fileName().mid(base.size()).section(QLatin1Char('.'), 0, -2)];
                files.resize(parts.size());
                if (files.at(i).isEmpty())
                    files[i] = QDir::cleanPath(fi.absoluteFilePath());
            }
        }
    }
    QList<Subtitles> out;
    for (auto it = bySuffix.cbegin(); it != bySuffix.cend(); ++it) {
        QStringList words = it.key().split(QLatin1Char('.'), Qt::SkipEmptyParts);
        Subtitles s;
        if (!words.isEmpty() && language.match(words.first()).hasMatch())
            s.language = words.takeFirst().toLower();
        s.title = words.join(QLatin1Char(' '));
        s.files = it.value();
        out.append(s);
    }
    return out;
}

QString url(const QList<Part> &parts, const QList<Subtitles> &subtitles, const QString &blank)
{
    QStringList out;
    for (const Part &p : parts)
        out << segment(p.path, p.seconds) + QStringLiteral(",title=") + quoted(p.title);
    for (const Subtitles &s : subtitles) {
        QString meta = QStringLiteral("!track_meta");
        if (!s.language.isEmpty())
            meta += QStringLiteral(",lang=") + quoted(s.language);
        else // no language setting would pick it; mpv shows such a file by default beside a single video
            meta += QStringLiteral(",flags=default");
        if (!s.title.isEmpty())
            meta += QStringLiteral(",title=") + quoted(s.title);
        out << QStringLiteral("!new_stream") << QStringLiteral("!no_chapters") << meta;
        for (qsizetype i = 0; i < parts.size(); ++i)
            out << segment(s.files.value(i).isEmpty() ? blank : s.files.at(i), parts.at(i).seconds);
    }
    return QStringLiteral("edl://") + out.join(QLatin1Char(';'));
}

} // namespace JoinedFilm
