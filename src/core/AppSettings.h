#pragma once

#include <QObject>
#include <QSettings>
#include <QVariant>

#include "Scanner.h"

// Persistent preferences, exposed to QML as the `settings` context property.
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
    // [{path: "/run/media/...", kind: "auto"}]
    Q_PROPERTY(QVariantList roots READ roots WRITE setRoots NOTIFY rootsChanged)

    KZ_SETTING(QString, tmdbKey, TmdbKey, "metadata/tmdbKey", QString())
    KZ_SETTING(QString, metadataLanguage, MetadataLanguage, "metadata/language", QStringLiteral("en-US"))
    KZ_SETTING(QString, subtitleLanguages, SubtitleLanguages, "playback/slang", QStringLiteral("en,eng"))
    KZ_SETTING(QString, audioLanguages, AudioLanguages, "playback/alang", QStringLiteral("en,eng"))
    KZ_SETTING(bool, autoplayNext, AutoplayNext, "playback/autoplayNext", true)
    KZ_SETTING(bool, nightMode, NightMode, "playback/nightMode", false)
    KZ_SETTING(bool, skipIntro, SkipIntro, "playback/skipIntro", false)
    KZ_SETTING(bool, findIntros, FindIntros, "playback/findIntros", true) // by comparing episodes' sound (IntroFinder)
    KZ_SETTING(double, subScale, SubScale, "subs/scale", 1.0)
    // Plain-text subtitles: font ("dejavu", "sans", "inter", "serif", "mono") and line height, a multiple of the letter size.
    KZ_SETTING(QString, subFont, SubFont, "subs/font", QStringLiteral("dejavu"))
    KZ_SETTING(double, subLeading, SubLeading, "subs/leading", 1.4)
    // Plain-text subtitles: height of the text's bottom edge above the bottom of the screen, in % of its height (0 is the very bottom; 7 is where they sat before this was adjustable).
    KZ_SETTING(int, subLift, SubLift, "subs/lift", 7)
    KZ_SETTING(QString, subColor, SubColor, "subs/color", QStringLiteral("#FFFFFFFF"))
    KZ_SETTING(int, subBackground, SubBackground, "subs/background", 0) // 0 outline, 1 shadow box, 2 none
    // Subtitle files can place and style lines themselves (next to a speaker, signs, lyrics). On, that is ignored: every line goes in the usual place in the user's style.
    KZ_SETTING(bool, subStandardPlacement, SubStandardPlacement, "subs/standardPlacement", false)
    KZ_SETTING(QString, osApiKey, OsApiKey, "opensubtitles/apiKey", QString())
    KZ_SETTING(QString, osUser, OsUser, "opensubtitles/user", QString())
    KZ_SETTING(QString, osPassword, OsPassword, "opensubtitles/password", QString())
    KZ_SETTING(bool, cecEnabled, CecEnabled, "input/cec", true)
    // Accent colour name (see Theme.qml).
    KZ_SETTING(QString, accentColor, AccentColor, "ui/accent", QStringLiteral("amber"))
    // Title and year under each cover in the grids; off shows covers only.
    KZ_SETTING(bool, coverTitles, CoverTitles, "ui/coverTitles", true)
    // Start fullscreen (Desktop Mode; Gaming Mode is always fullscreen). F11 and the Settings row change it.
    KZ_SETTING(bool, fullscreen, Fullscreen, "ui/fullscreen", true)
    KZ_SETTING(bool, reduceMotion, ReduceMotion, "ui/reduceMotion", false)
    // Stronger text, lines and focus ring, darker shading over artwork.
    KZ_SETTING(QString, emptyStyle, EmptyStyle, "ui/emptyStyle", QStringLiteral("ripple")) // the dot screen: ripple or quiet
    KZ_SETTING(int, coverColumns, CoverColumns, "ui/coverColumns", 0) // 0 auto, else 5 to 9
    KZ_SETTING(bool, highContrast, HighContrast, "ui/highContrast", false)
    // B on Home asks before closing the app.
    KZ_SETTING(bool, confirmQuit, ConfirmQuit, "ui/confirmQuit", true)
    // Developer section of Settings: logs, display details, the gallery. Turned on by tapping the version in About.
    KZ_SETTING(bool, developerMode, DeveloperMode, "developer/enabled", false)
    // Interface size: "smaller", "default", "larger" or "largest", a step from the base the viewing distance gives.
    KZ_SETTING(QString, textSize, TextSize, "ui/textSize", QStringLiteral("default"))
    // Home's category tab, kept between launches.
    KZ_SETTING(QString, homeCategory, HomeCategory, "ui/homeCategory", QStringLiteral("all"))
    // Pause while the app is not the active one (Steam menu, another app). Play on when it returns.
    KZ_SETTING(bool, pauseWhenAway, PauseWhenAway, "playback/pauseWhenAway", true)
    // After a few episodes in a row with no input, ask before the next one starts by itself.
    KZ_SETTING(bool, joinParts, JoinParts, "playback/joinParts", true) // a film split over files plays as one (JoinedFilm)
    KZ_SETTING(bool, groupVersions, GroupVersions, "library/groupVersions", true) // files of one movie are one title
    KZ_SETTING(bool, stillWatching, StillWatching, "playback/stillWatching", true)
    // Minutes without input before the screensaver; 0 is off.
    KZ_SETTING(int, screenSaver, ScreenSaver, "ui/screenSaver", 5)
    // Drives whose "not connected" notice was dismissed. It returns when the drive goes away again.
    KZ_SETTING(QStringList, dismissedDrives, DismissedDrives, "ui/dismissedDrives", QStringList())
    // Searches that led to a title, newest first (at most 6).
    KZ_SETTING(QStringList, recentSearches, RecentSearches, "ui/recentSearches", QStringList())
    // How far you sit: "auto" (read from the connected screen), "close", "desk" or "couch". The base interface size, the TV safe
    // area and the volume button follow it.
    KZ_SETTING(QString, display, Display, "ui/display",
               QStringLiteral("auto")) // the Viewing distance: auto, close, desk or couch
    // The first-run setup has been finished or skipped, or was not needed (see shouldRunSetup).
    KZ_SETTING(bool, setupDone, SetupDone, "ui/setupDone", false)
    // TV safe area: "auto" (on with a TV), "on", "off".
    KZ_SETTING(QString, tvSafeArea, TvSafeArea, "ui/tvSafeArea", QStringLiteral("auto"))
    // Short sounds for moving around, pressing, toggles and notices.
    KZ_SETTING(bool, uiSounds, UiSounds, "ui/sounds", true)
    // Player volume button: "auto" (hidden on a TV, whose remote sets the volume), "on", "off".
    KZ_SETTING(QString, volumeButton, VolumeButton, "player/volumeButton", QStringLiteral("auto"))
    // Open Steam's on-screen keyboard automatically for text fields.
    // Version of the title-matching rules last applied to unmatched titles.
    KZ_SETTING(int, matcherVersion, MatcherVersion, "library/matcherVersion", 0)
    // Files and folders removed from the library (scans skip them).
    KZ_SETTING(QStringList, excludedPaths, ExcludedPaths, "library/excluded", QStringList())
    // TMDB size the cached backdrops were fetched at ("w1280" or "original").
    KZ_SETTING(QString, backdropSize, BackdropSize, "library/backdropSize", QStringLiteral("w1280"))
    // TMDB size the cached posters were fetched at (w342, w500 or w780), chosen from how wide covers show.
    KZ_SETTING(QString, posterSize, PosterSize, "library/posterSize", QStringLiteral("w342"))
    KZ_SETTING(QString, sortOrder, SortOrder, "ui/sort", QStringLiteral("title"))

public:
    explicit AppSettings(QObject *parent = nullptr);

    QVariantList roots() const;
    void setRoots(const QVariantList &roots);
    QList<LibraryRoot> libraryRoots() const;

    // TMDB key from settings, falling back to $VAATA_TMDB_KEY.
    QString effectiveTmdbKey() const;

    // Where the keys and the OpenSubtitles account are kept. A new secret goes in this list: what is named here stays out of a
    // problem report and a backup.
    static QStringList secretKeys();
    // Their values, the ones that are set.
    QStringList secrets() const;

    // True on a fresh install: setup not done, no library folder, no TMDB key. An install that already has a folder or a key
    // (one that updated) is marked done instead, so the setup never opens over a working library.
    Q_INVOKABLE bool shouldRunSetup();

    // False when the folder is already a library folder.
    Q_INVOKABLE bool addRoot(const QString &path, const QString &kind);
    Q_INVOKABLE void removeRoot(int index);
    Q_INVOKABLE void setRootKind(int index, const QString &kind);
    // Per-category grid options: {sort, reverse, show, genres, decades}.
    Q_INVOKABLE QVariantMap gridOptions(const QString &category) const;
    Q_INVOKABLE void setGridOptions(const QString &category, const QVariantMap &options);
    Q_SIGNAL void gridOptionsChanged();

signals:
    void rootsChanged();

private:
    mutable QSettings m_s; // reading an array moves its group cursor
};
