#pragma once

#include <QTemporaryDir>
#include <QTest>
#include <array>
#include <functional>

#include "FakeTmdb.h"
#include "LibraryHelpers.h"
#include "core/AppSettings.h"
#include "core/Database.h"
#include "core/Library.h"

using Films = QList<std::array<int, 3>>;

// The database is one shared connection, so each scan opens a new library.
class LengthCase {
public:
    FakeTmdb tmdb;
    AppSettings settings;
    QTemporaryDir data, media;

    LengthCase()
    {
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        settings.addRoot(media.path(), "auto");
    }
    ~LengthCase() { settings.setTmdbKey({}); }
    void films(const QByteArray &name, const Films &list)
    {
        QByteArray results;
        for (const auto &[id, year, minutes] : list) {
            const QByteArray n = QByteArray::number(id), date = QByteArray::number(year) + "-01-01";
            const QByteArray film = R"({"id":)" + n + R"(,"title":")" + name + R"(","release_date":")" + date + R"(","runtime":)"
                + QByteArray::number(minutes) + "}";
            results += (results.isEmpty() ? "" : ",") + film;
            tmdb.found.insert("/3/movie/" + n, film);
        }
        tmdb.found.insert("/3/search/movie", R"({"results":[)" + results + "]}");
    }
    QVariant sql(const QString &query)
    {
        Database db;
        if (!db.open(data.path() + "/data/library.sqlite"))
            return {};
        if (query.startsWith(QLatin1String("SELECT")))
            return db.scalar(query);
        db.write(query);
        return {};
    }
    QVariantMap run(const std::function<void(Library &)> &then = {}, const QByteArray &heldPath = {})
    {
        tmdb.hold = heldPath;
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        [&]() { QTRY_COMPARE_WITH_TIMEOUT(lib.tmdbKeyStatus(), QStringLiteral("valid"), 5000); }();
        scan(lib);
        if (heldPath.isEmpty())
            settle(lib);
        else
            [&]() { QTRY_COMPARE_WITH_TIMEOUT(tmdb.asks(QString::fromUtf8(heldPath)), 1, 5000); }();
        if (then)
            then(lib);
        tmdb.hold.clear();
        tmdb.release();
        settle(lib);
        return lib.browse("all", "title").value(0).toMap();
    }

private:
    void settle(Library &lib)
    {
        for (qsizetype before = -1, quiet = 0; quiet < 4;) {
            QTest::qWait(60);
            quiet = before == tmdb.asked.size() && lib.status().isEmpty() ? quiet + 1 : 0;
            before = tmdb.asked.size();
        }
    }
};
