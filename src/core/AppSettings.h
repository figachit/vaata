#pragma once

#include <QObject>
#include <QSettings>
#include <QVariant>

#include "Scanner.h"

#define KZ_SETTING(Type, name, Name, key, def)                                                                                   \
    Q_PROPERTY(Type name READ name WRITE set##Name NOTIFY name##Changed)                                                         \
public:                                                                                                                          \
    Type name() const                                                                                                            \
    {                                                                                                                            \
        return m_s.value(key, def).value<Type>();                                                                                \
    }                                                                                                                            \
    void set##Name(const Type &v)                                                                                                \
    {                                                                                                                            \
        if (name() == v)                                                                                                         \
            return;                                                                                                              \
        m_s.setValue(key, v);                                                                                                    \
        emit name##Changed();                                                                                                    \
    }                                                                                                                            \
    Q_SIGNAL void name##Changed();                                                                                               \
                                                                                                                                 \
private:

class AppSettings : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList roots READ roots WRITE setRoots NOTIFY rootsChanged)

    KZ_SETTING(QString, tmdbKey, TmdbKey, "metadata/tmdbKey", QString())
    KZ_SETTING(QString, metadataLanguage, MetadataLanguage, "metadata/language", QStringLiteral("en-US"))
    KZ_SETTING(QString, subtitleLanguages, SubtitleLanguages, "playback/slang", QStringLiteral("en,eng"))
    KZ_SETTING(QString, audioLanguages, AudioLanguages, "playback/alang", QStringLiteral("en,eng"))
    KZ_SETTING(bool, autoplayNext, AutoplayNext, "playback/autoplayNext", true)
    KZ_SETTING(bool, nightMode, NightMode, "playback/nightMode", false)
    KZ_SETTING(bool, skipIntro, SkipIntro, "playback/skipIntro", false)
    KZ_SETTING(bool, findIntros, FindIntros, "playback/findIntros", true)
    KZ_SETTING(double, subScale, SubScale, "subs/scale", 1.0)
    KZ_SETTING(QString, subFont, SubFont, "subs/font", QStringLiteral("dejavu"))
    KZ_SETTING(double, subLeading, SubLeading, "subs/leading", 1.4)
    // % of the screen's height above its bottom edge.
    KZ_SETTING(int, subLift, SubLift, "subs/lift", 7)
    KZ_SETTING(QString, subColor, SubColor, "subs/color", QStringLiteral("#FFFFFFFF"))
    KZ_SETTING(int, subBackground, SubBackground, "subs/background", 0) // 0 outline, 1 shadow box, 2 none
    KZ_SETTING(bool, subStandardPlacement, SubStandardPlacement, "subs/standardPlacement", false)
    KZ_SETTING(QString, osApiKey, OsApiKey, "opensubtitles/apiKey", QString())
    KZ_SETTING(QString, osUser, OsUser, "opensubtitles/user", QString())
    KZ_SETTING(QString, osPassword, OsPassword, "opensubtitles/password", QString())
    KZ_SETTING(bool, cecEnabled, CecEnabled, "input/cec", true)
    KZ_SETTING(QString, accentColor, AccentColor, "ui/accent", QStringLiteral("amber"))
    KZ_SETTING(bool, coverTitles, CoverTitles, "ui/coverTitles", true)
    KZ_SETTING(bool, fullscreen, Fullscreen, "ui/fullscreen", true)
    KZ_SETTING(bool, reduceMotion, ReduceMotion, "ui/reduceMotion", false)
    KZ_SETTING(QString, emptyStyle, EmptyStyle, "ui/emptyStyle", QStringLiteral("ripple"))
    KZ_SETTING(int, coverColumns, CoverColumns, "ui/coverColumns", 0) // 0 = auto
    KZ_SETTING(bool, highContrast, HighContrast, "ui/highContrast", false)
    KZ_SETTING(bool, confirmQuit, ConfirmQuit, "ui/confirmQuit", true)
    KZ_SETTING(bool, developerMode, DeveloperMode, "developer/enabled", false)
    KZ_SETTING(QString, textSize, TextSize, "ui/textSize", QStringLiteral("default"))
    // Older versions kept the category here.
    KZ_SETTING(QString, homeSection, HomeSection, "ui/homeSection", m_s.value("ui/homeCategory").toString())
    KZ_SETTING(QVariantMap, homeTabs, HomeTabs, "ui/homeTabs", QVariantMap()) // section: tab id
    KZ_SETTING(bool, pauseWhenAway, PauseWhenAway, "playback/pauseWhenAway", true)
    KZ_SETTING(bool, joinParts, JoinParts, "playback/joinParts", true)
    KZ_SETTING(bool, groupVersions, GroupVersions, "library/groupVersions", true)
    KZ_SETTING(bool, stillWatching, StillWatching, "playback/stillWatching", true)
    // 0 = off
    KZ_SETTING(int, screenSaver, ScreenSaver, "ui/screenSaver", 5)
    KZ_SETTING(QStringList, dismissedDrives, DismissedDrives, "ui/dismissedDrives", QStringList())
    KZ_SETTING(QStringList, recentSearches, RecentSearches, "ui/recentSearches", QStringList())
    KZ_SETTING(QString, display, Display, "ui/display", QStringLiteral("auto"))
    KZ_SETTING(bool, setupDone, SetupDone, "ui/setupDone", false)
    KZ_SETTING(QString, tvSafeArea, TvSafeArea, "ui/tvSafeArea", QStringLiteral("auto"))
    KZ_SETTING(bool, uiSounds, UiSounds, "ui/sounds", true)
    KZ_SETTING(QString, volumeButton, VolumeButton, "player/volumeButton", QStringLiteral("auto"))
    KZ_SETTING(int, matcherVersion, MatcherVersion, "library/matcherVersion", 0)
    KZ_SETTING(QStringList, excludedPaths, ExcludedPaths, "library/excluded", QStringList())
    KZ_SETTING(QString, backdropSize, BackdropSize, "library/backdropSize", QStringLiteral("w1280"))
    KZ_SETTING(QString, posterSize, PosterSize, "library/posterSize", QStringLiteral("w342"))
    KZ_SETTING(QString, sortOrder, SortOrder, "ui/sort", QStringLiteral("title"))
    KZ_SETTING(bool, checkUpdates, CheckUpdates, "updates/check", true)
    // What Flatpak was told: "" (not asked yet), "yes" or "no".
    KZ_SETTING(QString, updatesAllowed, UpdatesAllowed, "updates/allowed", QString())
    KZ_SETTING(QString, hiddenUpdate, HiddenUpdate, "updates/hidden", QString())

public:
    explicit AppSettings(QObject *parent = nullptr);

    QVariantList roots() const;
    void setRoots(const QVariantList &roots);
    QList<LibraryRoot> libraryRoots() const;

    QString effectiveTmdbKey() const;

    // Kept out of problem reports and backups. A new secret goes in this list.
    static QStringList secretKeys();
    QStringList secrets() const;

    // An updated install that has a folder or a key counts as set up.
    Q_INVOKABLE bool shouldRunSetup();

    Q_INVOKABLE bool addRoot(const QString &path, const QString &kind);
    Q_INVOKABLE void removeRoot(int index);
    Q_INVOKABLE void setRootKind(int index, const QString &kind);
    // Each {id, name, opts}; the first is always "all". opts: show, genres, decades, under (minutes), sort, reverse.
    Q_INVOKABLE QVariantList tabs(const QString &section) const;
    Q_INVOKABLE void setTabs(const QString &section, const QVariantList &tabs);
    Q_SIGNAL void tabsChanged();
    // What the options leave out, in one form, so two can be compared. Not the order.
    static QVariantMap filterOf(const QVariantMap &options);

signals:
    void rootsChanged();

private:
    QVariantMap oldFilter(const QString &category) const;

    mutable QSettings m_s; // reading an array moves its group cursor
};
