cmake_minimum_required(VERSION 3.21)
project(kinazala VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)   # for clang-tidy (scripts/check.sh tidy)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Quick QuickShapes Sql Network Concurrent DBus OpenGL Test)
find_package(PkgConfig REQUIRED)
pkg_check_modules(MPV REQUIRED IMPORTED_TARGET mpv)
pkg_check_modules(SDL3 IMPORTED_TARGET sdl3)
pkg_check_modules(AV REQUIRED IMPORTED_TARGET libavformat libavcodec libswscale libavutil)

qt_standard_project_setup(REQUIRES 6.5)
qt_policy(SET QTP0004 NEW)

# Library code shared by the app and the tests.
add_library(kinazala_core STATIC
    src/core/FilenameParser.cpp
    src/core/Scanner.cpp
    src/core/NfoReader.cpp
    src/core/Database.cpp
    src/core/ImageCache.cpp
    src/core/TmdbClient.cpp
    src/core/Library.cpp
    src/core/AppSettings.cpp
    src/core/FrameGrabber.cpp
    src/core/FileHash.cpp
    src/core/MediaProbe.cpp
)
target_include_directories(kinazala_core PUBLIC src)
target_link_libraries(kinazala_core PUBLIC Qt6::Core Qt6::Gui Qt6::Sql Qt6::Network Qt6::Concurrent PkgConfig::AV)

qt_add_executable(kinazala
    src/main.cpp
    src/player/MpvItem.cpp
    src/player/MpvNode.cpp
    src/player/TrailerResolver.cpp
    src/input/GamepadSdl.cpp
    src/input/CecDevice.cpp
    src/input/KeyInjector.cpp
    src/subs/OpenSubtitlesClient.cpp
    src/ScreenInhibitor.cpp
    src/SteamArtwork.cpp
)

set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(kinazala
    URI Kinazala
    VERSION 1.0
    QML_FILES
        qml/Main.qml
        qml/Theme.qml
        qml/Home.qml
        qml/PosterCard.qml
        qml/Hero.qml
        qml/Details.qml
        qml/Player.qml
        qml/Osd.qml
        qml/SidePanel.qml
        qml/SubtitlePanel.qml
        qml/AudioPanel.qml
        qml/OnScreenKeyboard.qml
        qml/Identify.qml
        qml/Settings.qml
        qml/Search.qml
        qml/FolderPicker.qml
        qml/Button.qml
        qml/LoadingLogo.qml
        qml/GlassPanel.qml
        qml/Scrim.qml
        qml/ConfirmDialog.qml
        qml/Toast.qml
        qml/HintBar.qml
        qml/SettingRow.qml
        qml/Icon.qml
        qml/TimeDialog.qml
        qml/Aurora.qml
        qml/HoldAction.qml
        qml/ArtworkPicker.qml
        qml/GridOptions.qml
        qml/RemovedTitles.qml
        qml/ButtonGlyph.qml
        qml/HiddenTitles.qml
        qml/TitleLogo.qml
        qml/TrailerPlayer.qml
)

# Inter (SIL Open Font License, fonts/OFL.txt), https://rsms.me/inter/
qt_add_resources(kinazala "fonts"
    PREFIX "/fonts"
    BASE fonts
    FILES fonts/Inter-Regular.ttf fonts/Inter-SemiBold.ttf fonts/Inter-Bold.ttf
)

target_include_directories(kinazala PRIVATE src/player)
target_link_libraries(kinazala PRIVATE kinazala_core Qt6::Quick Qt6::QuickShapes Qt6::DBus Qt6::OpenGL PkgConfig::MPV)
target_compile_definitions(kinazala PRIVATE KINAZALA_VERSION="${PROJECT_VERSION}")
if(SDL3_FOUND)
    target_link_libraries(kinazala PRIVATE PkgConfig::SDL3)
    target_compile_definitions(kinazala PRIVATE KINAZALA_HAVE_SDL3)
endif()

install(TARGETS kinazala RUNTIME DESTINATION bin)
# Steam library artwork, copied into Steam when launched from a shortcut.
install(FILES steam/grid-portrait.png steam/header.png steam/hero.png steam/logo.png steam/icon.png
        DESTINATION share/kinazala/steam)
install(FILES packaging/org.kinazala.Kinazala.desktop DESTINATION share/applications)
install(FILES packaging/org.kinazala.Kinazala.metainfo.xml DESTINATION share/metainfo)
install(FILES packaging/org.kinazala.Kinazala.svg DESTINATION share/icons/hicolor/scalable/apps)

enable_testing()
foreach(t tst_filenameparser tst_scanner tst_library)
    add_executable(${t} tests/${t}.cpp)
    target_link_libraries(${t} PRIVATE kinazala_core Qt6::Test)
    add_test(NAME ${t} COMMAND ${t})
endforeach()
