#include "AppSettings.h"

#include <QDir>
#include <QFile>
#include <QSettings>
#include <QStandardPaths>
#include <algorithm>

AppSettings::AppSettings(QObject *parent)
    : QObject(parent)
{
    // The old Display setting held "handheld" or "tv".
    const QString display = m_s.value("ui/display").toString();
    if (display == QLatin1String("handheld"))
        m_s.setValue("ui/display", QStringLiteral("close"));
    else if (display == QLatin1String("tv"))
        m_s.setValue("ui/display", QStringLiteral("couch"));
    // Once only: the old "larger" is "largest" now.
    if (!m_s.value("ui/textSizeMigrated", false).toBool()) {
        const QString size = m_s.value("ui/textSize").toString();
        if (size == QLatin1String("large"))
            m_s.setValue("ui/textSize", QStringLiteral("larger"));
        else if (size == QLatin1String("larger"))
            m_s.setValue("ui/textSize", QStringLiteral("largest"));
        else if (size == QLatin1String("auto"))
            m_s.setValue("ui/textSize", QStringLiteral("default"));
        m_s.setValue("ui/textSizeMigrated", true);
    }
    // Was mpv's sub-pos: 100 = bottom, with the text 7% above the edge.
    if (m_s.contains("subs/pos")) {
        if (!m_s.contains("subs/lift"))
            m_s.setValue("subs/lift", qBound(0, 100 - m_s.value("subs/pos").toInt() + 7, 50));
        m_s.remove("subs/pos");
    }
    // Holds a password and keys. QSettings makes a new file readable by all, so make it first.
    m_s.waitForWrites();
    if (!QFile::setPermissions(QSettings().fileName(), QFile::ReadOwner | QFile::WriteOwner))
        qWarning() << "Cannot make the settings file private";
}

QVariantList AppSettings::roots() const
{
    QVariantList out;
    const int n = m_s.value("library/roots/size").toInt();
    for (int i = 1; i <= n; ++i) {
        const QString root = QStringLiteral("library/roots/%1/").arg(i);
        out.append(QVariantMap{{"path", m_s.value(root + "path")}, {"kind", m_s.value(root + "kind", "auto")}});
    }
    return out;
}

void AppSettings::setRoots(const QVariantList &roots)
{
    m_s.remove("library/roots");
    m_s.setValue("library/roots/size", roots.size());
    for (int i = 0; i < roots.size(); ++i) {
        const QString root = QStringLiteral("library/roots/%1/").arg(i + 1);
        const QVariantMap r = roots[i].toMap();
        m_s.setValue(root + "path", r.value("path"));
        m_s.setValue(root + "kind", r.value("kind", "auto"));
    }
    emit rootsChanged();
}

QList<LibraryRoot> AppSettings::libraryRoots() const
{
    QList<LibraryRoot> out;
    const QVariantList all = roots();
    for (const QVariant &v : all) {
        const QVariantMap r = v.toMap();
        out.append({r.value("path").toString(), r.value("kind", "auto").toString(), excludedPaths()});
    }
    return out;
}

QString AppSettings::effectiveTmdbKey() const
{
    const QString k = tmdbKey().trimmed();
    return k.isEmpty() ? qEnvironmentVariable("VAATA_TMDB_KEY") : k;
}

QStringList AppSettings::secretKeys()
{
    return {QStringLiteral("metadata/tmdbKey"), QStringLiteral("opensubtitles/apiKey"), QStringLiteral("opensubtitles/user"),
            QStringLiteral("opensubtitles/password")};
}

QStringList AppSettings::secrets() const
{
    QStringList out{effectiveTmdbKey()};
    const QStringList keys = secretKeys();
    for (const QString &key : keys)
        out.append(m_s.value(key).toString().trimmed());
    out.removeAll(QString());
    out.removeDuplicates();
    return out;
}

bool AppSettings::shouldRunSetup()
{
    if (setupDone())
        return false;
    if (roots().isEmpty() && effectiveTmdbKey().isEmpty())
        return true;
    setSetupDone(true);
    return false;
}

bool AppSettings::addRoot(const QString &path, const QString &kind)
{
    const QString clean = QDir::cleanPath(path);
    QVariantList r = roots();
    for (const QVariant &v : r)
        if (v.toMap().value("path").toString() == clean)
            return false;
    r.append(QVariantMap{{"path", clean}, {"kind", kind}});
    setRoots(r);
    return true;
}

void AppSettings::removeRoot(int index)
{
    QVariantList r = roots();
    if (index < 0 || index >= r.size())
        return;
    r.removeAt(index);
    setRoots(r);
}

QVariantMap AppSettings::filterOf(const QVariantMap &options)
{
    QVariantMap out;
    if (const QString show = options.value("show").toString(); !show.isEmpty())
        out.insert("show", show);
    if (QStringList genres = options.value("genres").toStringList(); !genres.isEmpty()) {
        genres.sort();
        out.insert("genres", genres);
    }
    QList<int> decades;
    for (const QVariant &d : options.value("decades").toList())
        decades.append(d.toInt());
    std::sort(decades.begin(), decades.end());
    if (!decades.isEmpty())
        out.insert("decades", QVariantList(decades.cbegin(), decades.cend()));
    if (const int under = options.value("under").toInt(); under > 0)
        out.insert("under", under);
    return out;
}

// What versions before the tabs saved for a category.
QVariantMap AppSettings::oldFilter(const QString &category) const
{
    QVariantMap o = m_s.value(QStringLiteral("grid/") + category).toMap();
    if (o.take(QStringLiteral("hideWatched")).toBool() && !o.contains(QStringLiteral("show")))
        o.insert(QStringLiteral("show"), QStringLiteral("unwatched"));
    const QString genre = o.take(QStringLiteral("genre")).toString();
    if (!genre.isEmpty() && !o.contains(QStringLiteral("genres")))
        o.insert(QStringLiteral("genres"), QStringList{genre});
    const int decade = o.take(QStringLiteral("decade")).toInt();
    if (decade > 0 && !o.contains(QStringLiteral("decades")))
        o.insert(QStringLiteral("decades"), QVariantList{decade});
    return o;
}

QVariantList AppSettings::tabs(const QString &section) const
{
    const QString key = QStringLiteral("tabs/") + section;
    if (m_s.contains(key))
        return m_s.value(key).toList();

    QVariantMap own = oldFilter(section);
    QVariantMap order;
    for (const char *k : {"sort", "reverse"})
        if (own.contains(QLatin1String(k)))
            order.insert(QLatin1String(k), own.value(QLatin1String(k)));
    QVariantList out{QVariantMap{{"id", "all"}, {"opts", order}}};
    QList<QVariantMap> have;
    const auto add = [&](const QString &id, const QVariantMap &opts) {
        const QVariantMap filter = filterOf(opts);
        if (filter.isEmpty() || have.contains(filter))
            return;
        have.append(filter);
        out.append(QVariantMap{{"id", id}, {"opts", opts}});
    };
    if (section != QLatin1String("other"))
        add("favorites", {{"show", "favorites"}});
    add("unwatched", {{"show", "unwatched"}});
    if (section == QLatin1String("movies"))
        add("short", {{"under", 90}});
    add("old-" + section, own);
    if (section != QLatin1String("other"))
        add("old-all", filterOf(oldFilter("all")));
    return out;
}

void AppSettings::setTabs(const QString &section, const QVariantList &tabs)
{
    m_s.setValue(QStringLiteral("tabs/") + section, tabs);
    emit tabsChanged();
}

void AppSettings::setRootKind(int index, const QString &kind)
{
    QVariantList r = roots();
    if (index < 0 || index >= r.size())
        return;
    QVariantMap m = r[index].toMap();
    m["kind"] = kind;
    r[index] = m;
    setRoots(r);
}
