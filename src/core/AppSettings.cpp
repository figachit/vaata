#include "AppSettings.h"

#include <QDir>
#include <QStandardPaths>

AppSettings::AppSettings(QObject *parent)
    : QObject(parent)
{
}

QVariantList AppSettings::roots() const
{
    QVariantList out;
    const int n = const_cast<QSettings &>(m_s).beginReadArray("library/roots");
    for (int i = 0; i < n; ++i) {
        const_cast<QSettings &>(m_s).setArrayIndex(i);
        out.append(QVariantMap{{"path", m_s.value("path")}, {"kind", m_s.value("kind", "auto")}});
    }
    const_cast<QSettings &>(m_s).endArray();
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
    for (const QVariant &v : roots()) {
        const QVariantMap r = v.toMap();
        out.append({r.value("path").toString(), r.value("kind", "auto").toString(), excludedPaths()});
    }
    return out;
}

QString AppSettings::effectiveTmdbKey() const
{
    const QString k = tmdbKey().trimmed();
    return k.isEmpty() ? qEnvironmentVariable("KINAZALA_TMDB_KEY") : k;
}

void AppSettings::addRoot(const QString &path, const QString &kind)
{
    const QString clean = QDir::cleanPath(path);
    QVariantList r = roots();
    for (const QVariant &v : r)
        if (v.toMap().value("path").toString() == clean)
            return;
    r.append(QVariantMap{{"path", clean}, {"kind", kind}});
    setRoots(r);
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
    return m_s.value(QStringLiteral("grid/") + category).toMap();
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
