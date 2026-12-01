// Artwork: TMDB images (posters, backdrops, logos, trailers) and the ones a user picks by hand.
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
#include <QGuiApplication>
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

QString Library::backdropSize() const
{
    // w1280 fills the Deck. Larger screens (docked to a TV) get the original.
    int edge = 0;
    if (qobject_cast<QGuiApplication *>(QCoreApplication::instance())) {
        for (QScreen *screen : QGuiApplication::screens()) {
            const QSize sz = screen->size() * screen->devicePixelRatio();
            edge = qMax(edge, qMax(sz.width(), sz.height()));
        }
    }
    return edge > 1280 ? QStringLiteral("original") : QStringLiteral("w1280");
}

// From a details reply with images and videos appended.
void Library::applyExtras(const QString &table, int id, const QJsonObject &json, bool refresh)
{
    const QVariantMap r = m_db.row(QStringLiteral("SELECT fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table), {id});
    if (r.isEmpty())
        return;
    const QString lang = m_tmdb.language().section('-', 0, 0);
    const QString logo = bestLogo(json, lang);
    const QString trailer = bestTrailer(json, lang);
    const QJsonObject images = json.value("images").toObject();

    // Older rows do not record their TMDB image, so it is found among the reply's images.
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
    // A refresh follows TMDB's backdrop, unless it was picked by hand or is a local fanart.jpg.
    if (refresh && !(r.value("art_locked").toInt() & 2) && (fanart.isEmpty() || isCached(fanart))
        && !json.value("backdrop_path").toString().isEmpty())
        path = json.value("backdrop_path").toString();
    if (!path.isEmpty()) {
        m_db.write(QStringLiteral("UPDATE %1 SET fanart_path=? WHERE id=?").arg(table), {path, id});
        const QString url = TmdbClient::imageUrl(path, backdropSize());
        if (m_images.localPathFor(url) != fanart)
            setImage(table, id, "fanart", url);
    }

    if (!logo.isEmpty())
        setImage(table, id, "logo", TmdbClient::imageUrl(logo, "w500"));
    m_db.write(QStringLiteral("UPDATE %1 SET logo=CASE WHEN ?='' THEN NULL ELSE logo END, logo_path=NULLIF(?,''), "
                              "trailer=NULLIF(?,''), extras=? WHERE id=?")
                   .arg(table),
               {logo, logo, trailer, kExtrasVersion, id});
}

// Backfills logos, trailers, backdrop paths and credits for titles matched earlier.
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
                    // The same request carries the credits, which titles matched before they were kept lack.
                    const bool show = table == QLatin1String("shows");
                    if (const QString names = creditNames(json, show); !names.isEmpty())
                        m_db.write(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, show ? "creators" : "directors"),
                                   {names, id});
                }
                scheduleChanged();
            };
            if (table == QLatin1String("items"))
                m_tmdb.movie(v.toMap().value("tmdb_id").toInt(), done);
            else
                m_tmdb.tv(v.toMap().value("tmdb_id").toInt(), done);
        }
    }
}

// The screen changed size class (docked to a TV): backdrops are fetched again at the new size.
void Library::resizeBackdrops()
{
    const QString size = backdropSize();
    if (m_settings->backdropSize() == size)
        return;
    m_settings->setBackdropSize(size);
    for (const char *table : {"items", "shows"}) {
        for (const QVariant &v : m_db.rows(
                 QStringLiteral("SELECT id, fanart_path FROM %1 WHERE COALESCE(fanart_path,'')<>''").arg(QLatin1String(table)))) {
            const QVariantMap r = v.toMap();
            setImage(QLatin1String(table), r.value("id").toInt(), "fanart",
                     TmdbClient::imageUrl(r.value("fanart_path").toString(), size));
        }
    }
}

QString Library::posterSize() const
{
    return m_settings->posterSize();
}

QString Library::posterSizeFor(int pixels)
{
    return pixels <= 342 ? QStringLiteral("w342") : pixels <= 500 ? QStringLiteral("w500") : QStringLiteral("w780");
}

// The covers now show wider or narrower (Covers per row, another screen): posters are fetched again at the size that stays sharp.
void Library::setCoverWidth(int pixels)
{
    const QString size = posterSizeFor(pixels);
    if (pixels <= 0 || m_settings->posterSize() == size)
        return;
    m_settings->setPosterSize(size);
    for (const char *table : {"items", "shows"}) {
        for (const QVariant &v : m_db.rows(
                 QStringLiteral("SELECT id, poster_path FROM %1 WHERE COALESCE(poster_path,'')<>''").arg(QLatin1String(table)))) {
            const QVariantMap r = v.toMap();
            setImage(QLatin1String(table), r.value("id").toInt(), "poster",
                     TmdbClient::imageUrl(r.value("poster_path").toString(), size));
        }
    }
    for (const QVariant &v : m_db.rows("SELECT show_id, season, poster_path FROM seasons WHERE COALESCE(poster_path,'')<>''")) {
        const QVariantMap r = v.toMap();
        setSeasonPoster(r.value("show_id").toInt(), r.value("season").toInt(), r.value("poster_path").toString());
    }
}

// Movies are in items, shows in shows.
QPair<QString, int> Library::artTarget(const QString &type, int id)
{
    if (type == QLatin1String("movie"))
        return {"items", id};
    return {"shows", showIdOf(type, id)};
}

void Library::cancelArtworkOptions()
{
    ++m_artworkGeneration;
    // The picker is gone: don't download the rest.
    m_previews.dropQueued();
}

QString Library::previewFor(const QString &thumbUrl) const
{
    const QString local = m_previews.localPathFor(thumbUrl);
    return !thumbUrl.isEmpty() && QFileInfo(local).size() > 0 ? QUrl::fromLocalFile(local).toString() : QString();
}

void Library::artworkOptions(const QString &type, int id)
{
    const int generation = ++m_artworkGeneration;
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    const int tmdbId = m_db.scalar(QStringLiteral("SELECT tmdb_id FROM %1 WHERE id=?").arg(table), {row}).toInt();
    if (tmdbId <= 0 || !m_tmdb.isConfigured()) {
        emit artworkOptionsReady({{"error", tr("Identify this title first, then pick its artwork.")}});
        return;
    }
    const QVariantMap cur
        = m_db.row(QStringLiteral("SELECT poster, fanart, fanart_path, art_locked FROM %1 WHERE id=?").arg(table), {row});
    m_tmdb.images(table == "shows", tmdbId, [this, cur, generation](bool ok, const QJsonObject &json) {
        if (generation != m_artworkGeneration)
            return;
        if (!ok) {
            emit artworkOptionsReady({{"error", tr("Couldn't get artwork from TMDB. Check your connection and try again.")}});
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
        const QVariantList backdrops = list(json.value("backdrops").toArray(), "w300");
        // "none" when cleared by hand; the TMDB path when it matches the cache; else "" (e.g. a local poster.jpg).
        auto current = [this](const QVariantList &opts, const QString &file, bool none, const QStringList &sizes,
                              const QString &knownPath = {}) -> QString {
            if (none && file.isEmpty())
                return QStringLiteral("none");
            if (!knownPath.isEmpty() && !file.isEmpty())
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
        emit artworkOptionsReady(
            {{"posters", posters},
             {"backdrops", backdrops},
             {"currentPoster", current(posters, cur.value("poster").toString(), locked & 1, {"w342", "w500", "w780"})},
             {"currentBackdrop",
              current(backdrops, cur.value("fanart").toString(), locked & 2, {"w1280", "original"},
                      cur.value("fanart_path").toString())}});
        // Thumbnails download four at a time, in display order.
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
    });
}

void Library::setArtwork(const QString &type, int id, const QString &kind, const QString &path)
{
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    const bool poster = kind == "poster";
    if (path.isEmpty()) {
        // "None" stays none across metadata refreshes.
        m_db.write(QStringLiteral("UPDATE %1 SET %2='', art_locked=art_locked|%3 WHERE id=?")
                       .arg(table, poster ? "poster" : "fanart")
                       .arg(poster ? 1 : 2),
                   {row});
        if (!poster)
            m_db.write(QStringLiteral("UPDATE %1 SET fanart_path=NULL WHERE id=?").arg(table), {row});
        scheduleChanged();
        return;
    }
    const QString url = TmdbClient::imageUrl(path, poster ? posterSize() : backdropSize());
    m_images.fetch(url, [this, table, row, poster, path](const QString &local) {
        if (local.isEmpty())
            return;
        m_db.write(QStringLiteral("UPDATE %1 SET %2=?, art_locked=art_locked|%3 WHERE id=?")
                       .arg(table, poster ? "poster" : "fanart")
                       .arg(poster ? 1 : 2),
                   {local, row});
        m_db.write(QStringLiteral("UPDATE %1 SET %2=? WHERE id=?").arg(table, poster ? "poster_path" : "fanart_path"),
                   {path, row});
        scheduleChanged();
    });
}

bool Library::hasCustomArtwork(const QString &type, int id)
{
    const auto target = artTarget(type, id);
    return m_db.scalar(QStringLiteral("SELECT art_locked FROM %1 WHERE id=?").arg(target.first), {target.second}).toInt() != 0;
}

void Library::resetArtwork(const QString &type, int id)
{
    // Not a structured binding: lambdas below capture these (clang < 16 can't).
    const auto target = artTarget(type, id);
    const QString table = target.first;
    const int row = target.second;
    m_db.write(QStringLiteral("UPDATE %1 SET art_locked=0, poster=NULL, fanart=NULL, fanart_path=NULL WHERE id=?").arg(table),
               {row});
    refreshMetadata(table == "items" ? "movie" : "show", row);
}
