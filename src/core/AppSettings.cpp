#include "AppSettings.h"

#include <QDir>
#include <QFile>
#include <QStandardPaths>

AppSettings::AppSettings(QObject *parent)
    : QObject(parent)
{
    // The Display setting held "handheld" or "tv" before it became the viewing distance.
    const QString display = m_s.value("ui/display").toString();
    if (display == QLatin1String("handheld"))
        m_s.setValue("ui/display", QStringLiteral("close"));
    else if (display == QLatin1String("tv"))
        m_s.setValue("ui/display", QStringLiteral("couch"));
    // Interface size was Auto, Default, Large or Larger (absolute sizes); it is now a step from the distance's base: Smaller,
    // Default, Larger or Largest. Moved over once (the old "larger" is "largest" now, so it must not run twice).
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
    // Before the position counted from the bottom, it was mpv's sub-pos (100 = bottom, the text 7% above the edge): 7 more for each point lower.
    if (m_s.contains("subs/pos")) {
        if (!m_s.contains("subs/lift"))
            m_s.setValue("subs/lift", qBound(0, 100 - m_s.value("subs/pos").toInt() + 7, 50));
        m_s.remove("subs/pos");
    }
    // It holds the OpenSubtitles password and the keys: for this user's eyes only. QSettings keeps the permissions of a file
    // it writes again, but makes a new one readable by all, so the file must be there first.
    m_s.sync();
    if (!QFile::setPermissions(m_s.fileName(), QFile::ReadOwner | QFile::WriteOwner))
        qWarning() << "Cannot make the settings file private";
}

QVariantList AppSettings::roots() const
{
    QVariantList out;
    const int n = m_s.beginReadArray("library/roots");
    for (int i = 0; i < n; ++i) {
        m_s.setArrayIndex(i);
        out.append(QVariantMap{{"path", m_s.value("path")}, {"kind", m_s.value("kind", "auto")}});
    }
    m_s.endArray();
    return out;
}

void AppSettings::setRoots(const QVariantList &roots)
{
    m_s.remove("library/roots");
    m_s.beginWriteArray("library/roots", roots.size());
    for (int i = 0; i < roots.size(); ++i) {
        m_s.setArrayIndex(i);
        const QVariantMap r = roots[i].toMap();
        m_s.setValue("path", r.value("path"));
        m_s.setValue("kind", r.value("kind", "auto"));
    }
    m_s.endArray();
    m_s.sync();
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

QVariantMap AppSettings::gridOptions(const QString &category) const
{
    QVariantMap o = m_s.value(QStringLiteral("grid/") + category).toMap();
    // Saved with one genre or decade, before they took several: the same pick, as a list.
    const QString genre = o.take(QStringLiteral("genre")).toString();
    if (!genre.isEmpty() && !o.contains(QStringLiteral("genres")))
        o.insert(QStringLiteral("genres"), QStringList{genre});
    const int decade = o.take(QStringLiteral("decade")).toInt();
    if (decade > 0 && !o.contains(QStringLiteral("decades")))
        o.insert(QStringLiteral("decades"), QVariantList{decade});
    return o;
}

void AppSettings::setGridOptions(const QString &category, const QVariantMap &options)
{
    m_s.setValue(QStringLiteral("grid/") + category, options);
    emit gridOptionsChanged();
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
