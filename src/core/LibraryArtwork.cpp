#include "Library.h"
#include "LibraryInternal.h"

#include "AppSettings.h"
#include "FileHash.h"
#include "FilenameParser.h"
#include "FrameGrabber.h"
#include "MatchScore.h"
#include "MediaProbe.h"
#include "NfoReader.h"

#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonArray>
#include <QScreen>
#include <QSqlRecord>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>
#include <QtConcurrent>
#include <algorithm>
#include <limits>
#include <memory>
#include <numeric>
#include <tuple>

using namespace LibraryInternal;

void Library::setImage(const QString &table, int id, const QString &column, const QString &url)
{
    if (url.isEmpty())
        return;
    ++m_metaPending;
    m_images.fetch(url, [this, table, id, column](const QString &local) {
        if (!local.isEmpty())
            m_db.write(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, column), {local, id});
        metaTaskDone();
    });
}

QString Library::artUrl(const QString &table, const QString &id, const QString &column, const QString &tmdbPath,
                        const QString &size)
{
    if (tmdbPath.isEmpty())
        return {};
    return QStringLiteral("image://art/%1/%2/%3/%4%5").arg(table, id, column, size, tmdbPath);
}

void Library::fetchArt(const QString &spec, bool urgent, const std::function<void(const QString &)> &done)
{
    // The table and column go into SQL, so only known names pass.
    const QStringList parts = spec.split('/');
    static const QStringList tables{"items", "shows", "seasons"};
    static const QStringList columns{"poster", "fanart", "logo", "still"};
    const QString table = parts.value(0), id = parts.value(1), column = parts.value(2);
    const QStringList season = id.split('-');
    bool ok = parts.size() >= 5 && tables.contains(table) && columns.contains(column) && !parts.last().isEmpty();
    int rowId = 0, seasonNo = 0;
    if (ok && table == QLatin1String("seasons")) {
        bool a = false, b = false;
        rowId = season.value(0).toInt(&a);
        seasonNo = season.value(1).toInt(&b);
        ok = season.size() == 2 && a && b && column == QLatin1String("poster");
    } else if (ok) {
        rowId = id.toInt(&ok);
    }
    if (!ok) {
        if (done)
            done({});
        return;
    }
    const QString tmdbPath = '/' + parts.mid(4).join('/');
    const QString url = TmdbClient::imageUrl(tmdbPath, parts.at(3));
    const bool isSeason = table == QLatin1String("seasons");
    const QString stored = (isSeason ? m_db.scalar("SELECT poster FROM seasons WHERE show_id=? AND season=?", {rowId, seasonNo})
                                     : m_db.scalar(QStringLiteral("SELECT %1 FROM %2 WHERE id=?").arg(column, table), {rowId}))
                               .toString();
    m_images.fetch(
        url,
        [this, table, column, rowId, seasonNo, done, stored, isSeason, tmdbPath](const QString &local) {
            // Quiet: the cards already name this picture. The download may land after "None" or another match.
            const QVariant current = isSeason
                ? m_db.scalar("SELECT poster_path FROM seasons WHERE show_id=? AND season=?", {rowId, seasonNo})
                : m_db.scalar(QStringLiteral("SELECT %1_path FROM %2 WHERE id=?").arg(column, table), {rowId});
            if (!local.isEmpty() && local != stored && current.toString() == tmdbPath) {
                if (isSeason)
                    m_db.writeQuiet("UPDATE seasons SET poster=? WHERE show_id=? AND season=?", {local, rowId, seasonNo});
                else
                    m_db.writeQuiet(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, column), {local, rowId});
            }
            // Offline: the size on disk beats nothing.
            const QString use = !local.isEmpty() || !isCached(stored) || QFileInfo(stored).size() <= 0 ? local : stored;
            if (done)
                done(use);
        },
        urgent);
}

void Library::prefetchArt(const QStringList &urls, bool urgent)
{
    static const QString scheme = QStringLiteral("image://art/");
    for (const QString &u : urls)
        if (u.startsWith(scheme))
            fetchArt(u.mid(scheme.size()), urgent, {});
}

QString Library::backdropSize() const
{
    // w1280 fills the Deck; a TV gets the original.
    int edge = 0;
    if (qobject_cast<QGuiApplication *>(QCoreApplication::instance())) {
        for (QScreen *screen : QGuiApplication::screens()) {
            const QSize sz = screen->size() * screen->devicePixelRatio();
            edge = qMax(edge, qMax(sz.width(), sz.height()));
        }
    }
    return edge > 1280 ? QStringLiteral("original") : QStringLiteral("w1280");
}

void Library::applyExtras(const QString &table, int id, const QJsonObject &json, bool refresh)
{
    const QVariantMap r = m_db.row(QStringLiteral("SELECT fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table), {id});
    if (r.isEmpty())
        return;
    const QString lang = m_tmdb.language().section('-', 0, 0);
    const QString logo = bestLogo(json, lang);
    const QString trailer = bestTrailer(json, lang);
    const QJsonObject images = json.value("images").toObject();

    // Older rows don't record their TMDB image.
    const QString fanart = r.value("fanart").toString();
    QString path = r.value("fanart_path").toString();
    if (path.isEmpty() && !fanart.isEmpty()) {
        QStringList candidates{json.value("backdrop_path").toString()};
        const QJsonArray backdrops = images.value("backdrops").toArray();
        for (const auto &v : backdrops)
            candidates << v.toObject().value("file_path").toString();
        for (const QString &c : std::as_const(candidates))
            for (const char *size : {"w1280", "original"})
                if (!c.isEmpty() && m_images.localPathFor(TmdbClient::imageUrl(c, QLatin1String(size))) == fanart)
                    path = c;
    }
    if (fanart.isEmpty() && !(r.value("art_locked").toInt() & 2))
        path = json.value("backdrop_path").toString();
    if (refresh && !(r.value("art_locked").toInt() & 2) && (fanart.isEmpty() || isCached(fanart))
        && !json.value("backdrop_path").toString().isEmpty())
        path = json.value("backdrop_path").toString();
    if (!path.isEmpty()) {
        m_db.write(QStringLiteral("UPDATE %1 SET fanart_path=? WHERE id=?").arg(table), {path, id});
        const QString url = TmdbClient::imageUrl(path, backdropSize());
        if (m_images.localPathFor(url) != fanart && isCached(fanart))
            m_db.write(QStringLiteral("UPDATE %1 SET fanart=NULL WHERE id=?").arg(table), {id});
    }
    m_db.write(QStringLiteral("UPDATE %1 SET logo=CASE WHEN ?='' THEN NULL ELSE logo END, logo_path=NULLIF(?,''), "
                              "trailer=NULLIF(?,''), extras=? WHERE id=?")
                   .arg(table),
               {logo, logo, trailer, kExtrasVersion, id});
}

void Library::fetchExtras()
{
    if (!m_tmdb.isConfigured())
        return;
    const QVariantList movies = m_db.rows("SELECT id, tmdb_id FROM items WHERE kind='movie' AND missing=0 AND tmdb_id>0 "
                                          "AND meta_state=? AND extras<?",
                                          {MetaDone, kExtrasVersion});
    const QVariantList shows = m_db.rows("SELECT id, tmdb_id FROM shows WHERE tmdb_id>0 AND meta_state=? AND extras<? "
                                         "AND id IN (SELECT show_id FROM items WHERE missing=0)",
                                         {MetaDone, kExtrasVersion});
    for (const auto &entry : {std::pair{movies, QStringLiteral("items")}, std::pair{shows, QStringLiteral("shows")}}) {
        const QString table = entry.second;
        for (const QVariant &v : entry.first) {
            const int id = v.toMap().value("id").toInt();
            const QString key = table + ':' + QString::number(id);
            if (m_extrasPending.contains(key))
                continue;
            m_extrasPending.insert(key);
            auto done = [this, table, id, key](bool ok, const QJsonObject &json) {
                m_extrasPending.remove(key);
                if (ok) {
                    applyExtras(table, id, json);
                    const bool show = table == QLatin1String("shows");
                    if (const QString names = creditNames(json, show); !names.isEmpty())
                        m_db.write(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, show ? "creators" : "directors"),
                                   {names, id});
                } else if (tmdbNotFound(json)) {
                    // Gone from TMDB: not asked again on every scan.
                    m_db.write(QStringLiteral("UPDATE %1 SET extras=? WHERE id=?").arg(table), {kExtrasVersion, id});
                }
                scheduleBackgroundChanged();
            };
            if (table == QLatin1String("items"))
                m_tmdb.movie(v.toMap().value("tmdb_id").toInt(), done);
            else
                m_tmdb.tv(v.toMap().value("tmdb_id").toInt(), done);
        }
    }
}

void Library::resizeBackdrops()
{
    const QString size = backdropSize();
    if (m_settings->backdropSize() == size)
        return;
    m_settings->setBackdropSize(size);
    forgetCards();
}

QString Library::posterSize() const
{
    return m_settings->posterSize();
}

QString Library::posterSizeFor(int pixels)
{
    return pixels <= 342 ? QStringLiteral("w342") : pixels <= 500 ? QStringLiteral("w500") : QStringLiteral("w780");
}

void Library::setCoverWidth(int pixels)
{
    const QString size = posterSizeFor(pixels);
    if (pixels <= 0 || m_settings->posterSize() == size)
        return;
    m_settings->setPosterSize(size);
    forgetCards();
}

QPair<QString, int> Library::artTarget(const QString &type, int id)
{
    if (type == QLatin1String("movie") || type == QLatin1String("still"))
        return {"items", id};
    return {"shows", showIdOf(type, id)};
}

QString Library::artRows(const QString &type, int row)
{
    return type == QLatin1String("movie") ? titleIds(type, row) : QString::number(row);
}

// Keeps a file another row still names: copies share one. Deleted rows too, as ids can come back.
void Library::dropOwnCopies(const QString &table, const QList<int> &rows, const QString &kind)
{
    QStringList prefixes;
    for (const int row : rows)
        prefixes << QStringLiteral("%1-%2-%3").arg(table).arg(row).arg(kind);
    const QString like = m_artworkDir + u'/' + QStringLiteral("%");
    QSet<QString> used;
    const QVariantList named = m_db.rows(QStringLiteral("SELECT poster FROM items WHERE poster LIKE ? UNION "
                                                        "SELECT fanart FROM items WHERE fanart LIKE ? UNION "
                                                        "SELECT still FROM items WHERE still LIKE ? UNION "
                                                        "SELECT poster FROM shows WHERE poster LIKE ? UNION "
                                                        "SELECT fanart FROM shows WHERE fanart LIKE ?"),
                                         {like, like, like, like, like});
    for (const QVariant &r : named)
        used.insert(r.toMap().cbegin().value().toString());
    // Done at once, so nothing is left to race with.
    const QDir d(m_artworkDir);
    const QStringList files = d.entryList({QStringLiteral("*.jpg")}, QDir::Files);
    for (const QString &name : files)
        if (!used.contains(d.filePath(name))
            && std::any_of(prefixes.cbegin(), prefixes.cend(), [&name](const QString &p) { return name.startsWith(p); }))
            QFile::remove(d.filePath(name));
}

void Library::cancelArtworkOptions()
{
    ++m_artworkGeneration;
    m_previews.dropQueued();
}

QString Library::previewFor(const QString &thumbUrl) const
{
    const QString local = m_previews.localPathFor(thumbUrl);
    return !thumbUrl.isEmpty() && QFileInfo(local).size() > 0 ? QUrl::fromLocalFile(local).toString() : QString();
}

namespace {
QVariantMap pictureInfo(const QString &file)
{
    if (file.isEmpty())
        return {};
    const QSize size = QImageReader(file).size();
    return {{"path", file}, {"url", QUrl::fromLocalFile(file).toString()}, {"width", size.width()}, {"height", size.height()}};
}

QString ownCopy(const QString &dir, const QString &stem)
{
    const auto files = QDir(dir).entryInfoList({stem + "-*.jpg"}, QDir::Files, QDir::Time);
    return files.isEmpty() ? QString() : files.first().absoluteFilePath();
}

QVariantMap withLocalCurrent(QVariantMap local, const QVariantMap &cur, const QString &cacheDir)
{
    for (const auto &[key, column, bit] :
         {std::tuple{"currentPoster", "poster", 1}, std::tuple{"currentBackdrop", "fanart", 2}}) {
        const QString file = cur.value(column).toString();
        if (file.isEmpty() && (cur.value("art_locked").toInt() & bit))
            local.insert(key, QStringLiteral("none"));
        else if (!file.isEmpty() && !file.startsWith(cacheDir + '/'))
            local.insert(key, file);
    }
    return local;
}

struct ArtSlot {
    QString table, column;
    int row = 0, bit = 0;
};
ArtSlot slotFor(const QPair<QString, int> &target, const QString &type, const QString &kind)
{
    if (type == QLatin1String("still"))
        return {QStringLiteral("items"), QStringLiteral("still"), target.second, 4};
    const bool poster = kind == QLatin1String("poster");
    return {target.first, poster ? QStringLiteral("poster") : QStringLiteral("fanart"), target.second, poster ? 1 : 2};
}
} // namespace

void Library::artworkOptions(const QString &type, int id)
{
    const int generation = ++m_artworkGeneration;
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    const bool show = table == QLatin1String("shows");
    const bool still = type == QLatin1String("still");
    const QString src
        = m_db.scalar(QStringLiteral("SELECT %1 FROM %2 WHERE id=?").arg(show ? "dir" : "path", table), {row}).toString();
    const QString episode = show && src.isEmpty()
        ? m_db.scalar("SELECT path FROM items WHERE show_id=? AND missing=0 ORDER BY season, episode LIMIT 1", {row}).toString()
        : QString();
    const QString stem = table + '-' + QString::number(row);
    // A sleeping drive can take seconds.
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher, generation, table, row, still]() {
        watcher->deleteLater();
        if (generation == m_artworkGeneration)
            artworkOptionsFromTmdb(table, row, still, generation, watcher->result());
    });
    watcher->setFuture(QtConcurrent::run([src, show, still, episode, stem, dir = m_artworkDir]() {
        if (still)
            return QVariantMap{{"folder", QFileInfo(src).absolutePath()},
                               {"folderBackdrop", pictureInfo(NfoReader::findThumb(src))},
                               {"ownBackdrop", pictureInfo(ownCopy(dir, stem + "-still"))}};
        const bool isDir = show || QFileInfo(src).isDir();
        return QVariantMap{{"folder",
                            !episode.isEmpty() ? QFileInfo(episode).absolutePath()
                                : isDir        ? src
                                               : QFileInfo(src).absolutePath()},
                           {"folderPoster", pictureInfo(NfoReader::findPoster(src, isDir))},
                           {"folderBackdrop", pictureInfo(NfoReader::findFanart(src, isDir))},
                           {"ownPoster", pictureInfo(ownCopy(dir, stem + "-poster"))},
                           {"ownBackdrop", pictureInfo(ownCopy(dir, stem + "-fanart"))}};
    }));
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is owned by this and deletes itself when done.
}

void Library::artworkOptionsFromTmdb(const QString &table, int row, bool still, int generation, const QVariantMap &local)
{
    const QVariantMap ids = still ? m_db.row("SELECT s.tmdb_id, i.season, i.episode FROM items i JOIN shows s ON s.id=i.show_id "
                                             "WHERE i.id=?",
                                             {row})
                                  : m_db.row(QStringLiteral("SELECT tmdb_id FROM %1 WHERE id=?").arg(table), {row});
    // A still's flag (4) stands in for the backdrop's (2).
    const QVariantMap cur = m_db.row(
        still ? QStringLiteral("SELECT '' AS poster, NULL AS poster_path, still AS fanart, still_path AS fanart_path, "
                               "(art_locked&4)/2 AS art_locked FROM items WHERE id=?")
              : QStringLiteral("SELECT poster, poster_path, fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table),
        {row});
    const int tmdbId = ids.value("tmdb_id").toInt();
    if (tmdbId <= 0 || !m_tmdb.isConfigured()) {
        emit artworkOptionsReady(withLocalCurrent(local, cur, m_imagesDir));
        return;
    }
    const auto answer = [this, cur, generation, local](bool ok, const QJsonObject &json) {
        if (generation != m_artworkGeneration)
            return;
        if (!ok) {
            QVariantMap out = withLocalCurrent(local, cur, m_imagesDir);
            out.insert("error", tr("Couldn't get artwork from TMDB. Check your connection and try again."));
            emit artworkOptionsReady(out);
            return;
        }
        auto list = [](const QJsonArray &arr, const char *thumbSize) {
            QVariantList out;
            for (const auto &v : arr) {
                const QJsonObject o = v.toObject();
                const QString path = o.value("file_path").toString();
                if (path.isEmpty())
                    continue;
                out.append(QVariantMap{{"path", path},
                                       {"thumb", TmdbClient::imageUrl(path, thumbSize)},
                                       {"lang", o.value("iso_639_1").toString()},
                                       {"width", o.value("width").toInt()},
                                       {"height", o.value("height").toInt()}});
                if (out.size() >= 60)
                    break;
            }
            return out;
        };
        const QVariantList posters = list(json.value("posters").toArray(), "w185");
        const QVariantList backdrops = list(json.value(json.contains("stills") ? "stills" : "backdrops").toArray(), "w300");
        auto current = [this](const QVariantList &opts, const QString &file, bool none, const QStringList &sizes,
                              const QString &knownPath = {}) -> QString {
            if (none && file.isEmpty())
                return QStringLiteral("none");
            if (!file.isEmpty() && !isCached(file))
                return file;
            if (!knownPath.isEmpty() && (file.isEmpty() ? !none : isCached(file)))
                return knownPath;
            for (const QVariant &v : opts) {
                const QString path = v.toMap().value("path").toString();
                for (const QString &size : sizes)
                    if (m_images.localPathFor(TmdbClient::imageUrl(path, size)) == file)
                        return path;
            }
            return {};
        };
        const int locked = cur.value("art_locked").toInt();
        QVariantMap out = local;
        out.insert({{"posters", posters},
                    {"backdrops", backdrops},
                    {"currentPoster",
                     current(posters, cur.value("poster").toString(), locked & 1, {"w342", "w500", "w780"},
                             cur.value("poster_path").toString())},
                    {"currentBackdrop",
                     current(backdrops, cur.value("fanart").toString(), locked & 2, {"w1280", "original", "w780"},
                             cur.value("fanart_path").toString())}});
        emit artworkOptionsReady(out);
        for (const QVariantList &list : {posters, backdrops}) {
            for (const QVariant &v : list) {
                const QString thumb = v.toMap().value("thumb").toString();
                m_previews.fetch(thumb, [this, thumb, generation](const QString &local) {
                    if (generation != m_artworkGeneration)
                        return;
                    emit artworkPreviewReady(thumb, local.isEmpty() ? thumb : QUrl::fromLocalFile(local).toString());
                });
            }
        }
    };
    if (still)
        m_tmdb.episodeImages(tmdbId, ids.value("season").toInt(), ids.value("episode").toInt(), answer, true);
    else
        m_tmdb.images(table == "shows", tmdbId, answer, true);
}

void Library::setArtwork(const QString &type, int id, const QString &kind, const QString &path)
{
    const ArtSlot slot = slotFor(artTarget(type, id), type, kind);
    const QString rows = artRows(type, slot.row);
    if (path.isEmpty()) {
        // The TMDB path goes too, or a card would fetch it (artOf).
        m_db.write(QStringLiteral("UPDATE %1 SET %2='', %2_path=NULL, art_locked=art_locked|%3 WHERE id IN (%4)")
                       .arg(slot.table, slot.column)
                       .arg(slot.bit)
                       .arg(rows));
        scheduleChanged();
        return;
    }
    const QString size = slot.column == QLatin1String("poster") ? posterSize()
        : slot.column == QLatin1String("still")                 ? QStringLiteral("w780")
                                                                : backdropSize();
    m_images.fetch(TmdbClient::imageUrl(path, size), [this, slot, path, rows](const QString &local) {
        if (local.isEmpty())
            return;
        m_db.write(QStringLiteral("UPDATE %1 SET %2=?, %2_path=?, art_locked=art_locked|%3 WHERE id IN (%4)")
                       .arg(slot.table, slot.column)
                       .arg(slot.bit)
                       .arg(rows),
                   {local, path});
        scheduleChanged();
    });
}

void Library::useArtworkFile(const QString &type, int id, const QString &kind, const QString &file)
{
    const ArtSlot slot = slotFor(artTarget(type, id), type, kind);
    const QString rows = artRows(type, slot.row);
    // The TMDB path stays for "Use default".
    m_db.write(QStringLiteral("UPDATE %1 SET %2=?, art_locked=art_locked|%3 WHERE id IN (%4)")
                   .arg(slot.table, slot.column)
                   .arg(slot.bit)
                   .arg(rows),
               {file});
    scheduleChanged();
}

void Library::importArtwork(const QString &type, int id, const QString &kind, const QString &file)
{
    const ArtSlot slot = slotFor(artTarget(type, id), type, kind);
    const bool poster = slot.column == QLatin1String("poster");
    const QString stem = QStringLiteral("%1-%2-%3").arg(slot.table).arg(slot.row).arg(slot.column);
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcher<QString>::finished, this, [this, watcher, type, id, kind, slot]() {
        const QString copy = watcher->result();
        watcher->deleteLater();
        if (copy.isEmpty()) {
            emit artworkImported(kind, tr("Couldn't use this picture. It may be damaged, or this device is full."));
            return;
        }
        useArtworkFile(type, id, kind, copy);
        dropOwnCopies(slot.table, {slot.row}, slot.column + u'-');
        emit artworkImported(kind, {});
    });
    watcher->setFuture(QtConcurrent::run([file, stem, poster, dir = m_artworkDir]() -> QString {
        QImageReader reader(file);
        reader.setAutoTransform(true);
        QImage image = reader.read();
        if (image.isNull())
            return {};
        const QSize most = poster ? QSize(2000, 3000) : QSize(3840, 2160);
        if (image.width() > most.width() || image.height() > most.height())
            image = image.scaled(most, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        QDir().mkpath(dir);
        // A new name each time, or the old picture stays on screen.
        QString copy = QStringLiteral("%1/%2-%3.jpg").arg(dir, stem).arg(QDateTime::currentMSecsSinceEpoch());
        if (!image.convertToFormat(QImage::Format_RGB32).save(copy, "JPG", 90))
            return {};
        return copy;
    }));
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is owned by this and deletes itself when done.
}

bool Library::hasCustomArtwork(const QString &type, int id)
{
    const auto target = artTarget(type, id);
    return m_db.scalar(QStringLiteral("SELECT art_locked FROM %1 WHERE id=?").arg(target.first), {target.second}).toInt() != 0;
}

void Library::resetArtwork(const QString &type, int id)
{
    // Not a structured binding: clang < 16 can't capture one.
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    const bool show = table == QLatin1String("shows");
    const bool still = type == QLatin1String("still");
    if (still)
        m_db.write("UPDATE items SET art_locked=art_locked&~4, still=NULL WHERE id=?", {row});
    else
        m_db.write(QStringLiteral("UPDATE %1 SET art_locked=0, poster=NULL, fanart=NULL, fanart_path=NULL WHERE id IN (%2)")
                       .arg(table, artRows(type, row)));
    const QString src
        = m_db.scalar(QStringLiteral("SELECT %1 FROM %2 WHERE id=?").arg(show ? "dir" : "path", table), {row}).toString();
    // Not a rematch: that could change the title.
    auto *watcher = new QFutureWatcher<QPair<QString, QString>>(this);
    connect(watcher, &QFutureWatcher<QPair<QString, QString>>::finished, this, [this, watcher, table, row, type, id, still]() {
        const auto folder = watcher->result();
        watcher->deleteLater();
        if (still && !folder.second.isEmpty())
            m_db.write("UPDATE items SET still=? WHERE id=? AND (art_locked&4)=0", {folder.second, row});
        else if (!folder.first.isEmpty())
            m_db.write(QStringLiteral("UPDATE %1 SET poster=? WHERE id=? AND (art_locked&1)=0").arg(table), {folder.first, row});
        if (!still && !folder.second.isEmpty())
            m_db.write(QStringLiteral("UPDATE %1 SET fanart=? WHERE id=? AND (art_locked&2)=0").arg(table), {folder.second, row});
        refreshTitle(still ? QStringLiteral("episode") : type, id);
        if (type == QLatin1String("movie"))
            for (const int other : movieIds(id))
                if (other != id)
                    refreshTitle(type, other);
        scheduleChanged();
        emit artworkReset();
    });
    dropOwnCopies(table, {row}, still ? QStringLiteral("still-") : QString());
    watcher->setFuture(QtConcurrent::run([src, show, still]() {
        if (still)
            return QPair<QString, QString>{{}, NfoReader::findThumb(src)};
        const bool isDir = show || QFileInfo(src).isDir();
        return QPair<QString, QString>{NfoReader::findPoster(src, isDir), NfoReader::findFanart(src, isDir)};
    }));
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is owned by this and deletes itself when done.
}
