cmake_minimum_required(VERSION 3.25)   # as CMakePresets.json needs
# The version comes from the release tag: CI computes it from the commit titles (semantic-release) and
# scripts/build.sh <version> passes it in. Any other build is a development one. Never write a version here by hand.
set(VAATA_VERSION_STRING "0.0.0-dev" CACHE STRING "Release version (Semantic Versioning), set by scripts/build.sh")
# CMake's own version cannot carry a pre-release label (-alpha.N), so it takes the numbers in front.
string(REGEX MATCH "^[0-9]+\\.[0-9]+\\.[0-9]+" VAATA_VERSION_NUMBER "${VAATA_VERSION_STRING}")
if(NOT VAATA_VERSION_NUMBER)
    message(FATAL_ERROR "VAATA_VERSION_STRING (${VAATA_VERSION_STRING}) is not a Semantic Versioning version")
endif()
project(vaata VERSION ${VAATA_VERSION_NUMBER} LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)   # for clang-tidy, clazy and clangd

# Developer options; CMakePresets.json has ready combinations (dev, ci, asan,
# tsan, coverage, profile, release).
option(VAATA_WARNINGS_AS_ERRORS "Treat warnings in the app's own code as errors" OFF)
set(VAATA_SANITIZE "" CACHE STRING "Sanitizers for the app and tests, e.g. address,undefined or thread")
option(VAATA_COVERAGE "Instrument for test coverage (gcov / gcovr)" OFF)
# Compiling the QML to C++ at build time makes the shipped app start faster, but it is about half of all compile time.
# CI never runs the app, so the ci preset turns it off.
option(VAATA_QML_CACHEGEN "Compile the QML files to C++ at build time" ON)
option(VAATA_FAST_TOOLS "Use ccache and the mold linker when they are installed" ON)

if(VAATA_FAST_TOOLS)
    # flatpak-builder --ccache already wraps the compiler (it sets CCACHE_DIR).
    find_program(VAATA_CCACHE ccache)
    if(VAATA_CCACHE AND NOT CMAKE_CXX_COMPILER_LAUNCHER AND NOT DEFINED ENV{CCACHE_DIR})
        set(CMAKE_CXX_COMPILER_LAUNCHER "${VAATA_CCACHE}")
    endif()
    include(CheckLinkerFlag)
    check_linker_flag(CXX "-fuse-ld=mold" VAATA_HAVE_MOLD)
    if(VAATA_HAVE_MOLD)
        add_link_options(-fuse-ld=mold)
    endif()
endif()

# Warnings, sanitizers and coverage for the app's own targets only (not for
# Qt's generated code or other libraries).
function(vaata_dev_options target)
    target_compile_options(${target} PRIVATE -Wall -Wextra)
    if(VAATA_WARNINGS_AS_ERRORS)
        target_compile_options(${target} PRIVATE -Werror)
    endif()
    if(VAATA_SANITIZE)
        target_compile_options(${target} PRIVATE -fsanitize=${VAATA_SANITIZE} -fno-omit-frame-pointer)
        target_link_options(${target} PRIVATE -fsanitize=${VAATA_SANITIZE})
    endif()
    if(VAATA_COVERAGE)
        target_compile_options(${target} PRIVATE --coverage -O0)
        target_link_options(${target} PRIVATE --coverage)
    endif()
endfunction()

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Quick QuickShapes ShaderTools Sql Network Concurrent DBus OpenGL Multimedia Test QuickTest)
find_package(PkgConfig REQUIRED)
pkg_check_modules(MPV REQUIRED IMPORTED_TARGET mpv)
pkg_check_modules(SDL3 IMPORTED_TARGET sdl3)
# Without SDL3 the gamepad code is left out; CI asks for it so that code is
# compiled and checked too.
option(VAATA_REQUIRE_SDL3 "Fail when SDL3 (gamepads) isn't found" OFF)
if(VAATA_REQUIRE_SDL3 AND NOT SDL3_FOUND)
    message(FATAL_ERROR "SDL3 not found (pkg-config sdl3)")
endif()
pkg_check_modules(AV REQUIRED IMPORTED_TARGET libavformat libavcodec libswscale libavutil)

qt_standard_project_setup(REQUIRES 6.5)
qt_policy(SET QTP0004 NEW)

# Nayuki's QR code generator, vendored as it is (MIT, licenses/qrcodegen-MIT.txt): no project warning flags on it.
add_library(qrcodegen STATIC src/third_party/qrcodegen/qrcodegen.cpp)
target_include_directories(qrcodegen PUBLIC src/third_party/qrcodegen)

# Library code shared by the app and the tests.
add_library(vaata_core STATIC
    src/core/QrCode.cpp
    src/core/PhoneEntry.cpp
    src/core/FilenameParser.cpp
    src/core/Scanner.cpp
    src/core/NfoReader.cpp
    src/core/Database.cpp
    src/core/CardList.cpp
    src/core/ImageCache.cpp
    src/core/TmdbClient.cpp
    src/core/Library.cpp
    src/core/LibraryArtwork.cpp
    src/core/LibraryCards.cpp
    src/core/LibraryFiles.cpp
    src/core/LibraryIdentify.cpp
    src/core/LibraryInternal.cpp
    src/core/LibraryMetadata.cpp
    src/core/LibraryPlayback.cpp
    src/core/LibraryScan.cpp
    src/core/LibraryUpkeep.cpp
    src/core/LibraryVersions.cpp
    src/core/AppSettings.cpp
    src/core/DisplayInfo.cpp
    src/core/FrameGrabber.cpp
    src/core/BlackBorders.cpp
    src/core/IntroFinder.cpp
    src/core/DiscInfo.cpp
    src/core/JoinedFilm.cpp
    src/core/MovieVersion.cpp
    src/core/FileHash.cpp
    src/core/Backup.cpp
    src/core/LegacyMigration.cpp
    src/core/MediaProbe.cpp
    src/core/MatchScore.cpp
)
target_include_directories(vaata_core PUBLIC src)
target_link_libraries(vaata_core PUBLIC qrcodegen Qt6::Core Qt6::Gui Qt6::Sql Qt6::Network Qt6::Concurrent PkgConfig::AV)
vaata_dev_options(vaata_core)

# The app's other C++ (input, subtitles, trailers, system helpers): a library
# too, so the tests can use it. Only what QML registers (MpvItem) stays in the
# executable with the QML module.
add_library(vaata_app STATIC
    src/player/MpvNode.cpp
    src/player/TrailerResolver.cpp
    src/input/InputMapping.cpp
    src/input/GamepadSdl.cpp
    src/input/CecDevice.cpp
    src/input/KeyInjector.cpp
    src/input/TouchpadGlide.cpp
    src/subs/OpenSubtitlesClient.cpp
    src/About.cpp
    src/ArtImageProvider.cpp
    src/FrameMeter.cpp
    src/LayoutAudit.cpp
    src/ScreenInhibitor.cpp
    src/ScriptRunner.cpp
    src/SingleInstance.cpp
    src/SteamArtwork.cpp
    src/UiSounds.cpp
)
target_include_directories(vaata_app PUBLIC src src/player)
target_link_libraries(vaata_app PUBLIC vaata_core Qt6::Quick Qt6::DBus Qt6::Multimedia PkgConfig::MPV)
target_compile_definitions(vaata_app PUBLIC VAATA_VERSION="${VAATA_VERSION_STRING}")
vaata_dev_options(vaata_app)
if(SDL3_FOUND)
    target_link_libraries(vaata_app PRIVATE PkgConfig::SDL3)
    target_compile_definitions(vaata_app PRIVATE VAATA_HAVE_SDL3)
endif()

qt_add_executable(vaata
    src/main.cpp
    src/player/MpvItem.cpp
)

if(NOT VAATA_QML_CACHEGEN)
    set(VAATA_NO_CACHEGEN NO_CACHEGEN)
endif()

set_source_files_properties(qml/Theme.qml qml/IconData.qml qml/ArtKeeper.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(vaata
    URI Vaata
    VERSION 1.0
    ${VAATA_NO_CACHEGEN}
    QML_FILES
        qml/Main.qml
        qml/Theme.qml
        qml/IconData.qml
        qml/ArtKeeper.qml
        qml/Home.qml
        qml/HomeNotices.qml
        qml/ImmersiveInfo.qml
        qml/ImmersiveRow.qml
        qml/CategoryBar.qml
        qml/LibraryGrid.qml
        qml/PosterCard.qml
        qml/CoverGridLayout.qml
        qml/CoverGrid.qml
        qml/ImmersiveBackdrop.qml
        qml/Details.qml
        qml/Player.qml
        qml/Osd.qml
        qml/VolumeToast.qml
        qml/UpNextCard.qml
        qml/SkipIntroButton.qml
        qml/ScreenSaver.qml
        qml/PlaybackFailed.qml
        qml/ShowEndCard.qml
        qml/PlaybackOverlay.qml
        qml/SeekBar.qml
        qml/VolumePopup.qml
        qml/ChapterStrip.qml
        qml/SidePanel.qml
        qml/PanelPage.qml
        qml/PanelList.qml
        qml/EdgeProgress.qml
        qml/CapText.qml
        qml/EntryField.qml
        qml/FieldAction.qml
        qml/KeyCap.qml
        qml/SubtitlePanel.qml
        qml/AudioPanel.qml
        qml/OnScreenKeyboard.qml
        qml/Identify.qml
        qml/Settings.qml
        qml/Search.qml
        qml/FolderPicker.qml
        qml/SetupWizard.qml
        qml/QrView.qml
        qml/Gallery.qml
        qml/KeyPanel.qml
        qml/PhonePanel.qml
        qml/Pressable.qml
        qml/Spring.qml
        qml/Spinner.qml
        qml/FocusGroup.qml
        qml/Label.qml
        qml/Checkbox.qml
        qml/Menu.qml
        qml/Dialog.qml
        qml/DialogActions.qml
        qml/ListRow.qml
        qml/RowControl.qml
        qml/Button.qml
        qml/IconButton.qml
        qml/Switch.qml
        qml/Stepper.qml
        qml/LoadingLogo.qml
        qml/GlassPanel.qml
        qml/PixelScale.qml
        qml/Scrim.qml
        qml/HoldRing.qml
        qml/Fade.qml
        qml/FocusRing.qml
        qml/Picture.qml
        qml/PictureFailed.qml
        qml/RoundedImage.qml
        qml/FileInfoDialog.qml
        qml/Illustration.qml
        qml/EmptyState.qml
        qml/EdgeMask.qml
        qml/Shimmer.qml
        qml/Badge.qml
        qml/ConfirmDialog.qml
        qml/Toast.qml
        qml/Modal.qml
        qml/TabPill.qml
        qml/TestCard.qml
        qml/TitleActions.qml
        qml/HintBar.qml
        qml/SettingRow.qml
        qml/FormRow.qml
        qml/FormList.qml
        qml/Select.qml
        qml/LibraryPage.qml
        qml/Icon.qml
        qml/TimeDialog.qml
        qml/DotScreen.qml
        qml/HoldAction.qml
        qml/HoldMouseArea.qml
        qml/TapArea.qml
        qml/ScrollPane.qml
        qml/FocusList.qml
        qml/CaretBlink.qml
        qml/CreditsDialog.qml
        qml/LogDialog.qml
        qml/ArtworkPicker.qml
        qml/GridOptions.qml
        qml/RemovedTitles.qml
        qml/ButtonGlyph.qml
        qml/HiddenTitles.qml
        qml/TitleLogo.qml
        qml/SubtitleLook.qml
        qml/CornerShade.qml
        qml/SoftArt.qml
        qml/SubtitleStyle.qml
        qml/TrailerChoicePanel.qml
        qml/TrailerPlayer.qml
)

# The dot screen's and the rounded pictures' shaders, compiled for every graphics API at build time.
qt_add_shaders(vaata "shaders"
    PREFIX "/shaders"
    BASE shaders
    FILES shaders/dots.frag shaders/rounded.frag
)

# Inter (SIL Open Font License, fonts/OFL.txt), https://rsms.me/inter/
qt_add_resources(vaata "fonts"
    PREFIX "/fonts"
    BASE fonts
    FILES fonts/Inter-Regular.ttf fonts/Inter-Medium.ttf fonts/Inter-SemiBold.ttf fonts/Inter-Bold.ttf
)

# Qt Quick named here too: the QML type registration of MpvItem looks for
# the modules this target links itself.
target_link_libraries(vaata PRIVATE vaata_app Qt6::Quick Qt6::QuickShapes Qt6::OpenGL)
vaata_dev_options(vaata)

install(TARGETS vaata RUNTIME DESTINATION bin)
# Steam library artwork, copied into Steam when launched from a shortcut.
# The sources keep the names they were drawn with; installed under the names SteamArtwork.cpp copies.
foreach(pair "Capsule|grid-portrait" "Wide capsule|header" "Hero|hero" "Logo|logo" "Icon|icon")
    string(REPLACE "|" ";" pair "${pair}")
    list(GET pair 0 from)
    list(GET pair 1 to)
    install(FILES "steam/assets/${from}.png" DESTINATION share/vaata/steam RENAME ${to}.png)
endforeach()
# Inter for subtitles too (mpv reads fonts from files, not Qt resources).
install(FILES fonts/Inter-Medium.ttf fonts/OFL.txt DESTINATION share/vaata/fonts)
install(FILES licenses/qrcodegen-MIT.txt DESTINATION share/vaata/licenses)
install(FILES licenses/tabler-icons.txt DESTINATION share/vaata/licenses)   # the icons in qml/Icon.qml
# Interface sounds (UiSounds): UI SFX's "zen" pack, CC0 (licenses/uisfx-audio-CC0.txt).
file(GLOB VAATA_SOUNDS sounds/*.wav)
install(FILES ${VAATA_SOUNDS} DESTINATION share/vaata/sounds)
install(FILES licenses/uisfx-audio-CC0.txt DESTINATION share/vaata/licenses)
install(FILES packaging/io.github.figachit.Vaata.desktop DESTINATION share/applications)
# AppStream writes a pre-release as 1.0.0~alpha.1, so it sorts before 1.0.0.
string(REPLACE "-" "~" VAATA_METAINFO_VERSION "${VAATA_VERSION_STRING}")
string(TIMESTAMP VAATA_RELEASE_DATE "%Y-%m-%d" UTC)
configure_file(packaging/io.github.figachit.Vaata.metainfo.xml.in io.github.figachit.Vaata.metainfo.xml @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/io.github.figachit.Vaata.metainfo.xml DESTINATION share/metainfo)
install(FILES packaging/io.github.figachit.Vaata.svg DESTINATION share/icons/hicolor/scalable/apps)
# A simpler mark for the smallest sizes (title bar, tray), where the wordmark would blur. The larger ones are the SVG drawn
# at each size (rsvg-convert -w N -h N): a desktop that picks the closest picture over the SVG (Plasma 5 with scaling) would
# otherwise stretch the 24 px mark. The sizes are those qBittorrent ships, with 36, 72 and 96 for 48 px at 75, 150 and 200%.
foreach(s 16 22 24 32 36 48 64 72 96 128 192 256 512)
    install(FILES packaging/icons/${s}x${s}/io.github.figachit.Vaata.png DESTINATION share/icons/hicolor/${s}x${s}/apps)
endforeach()

enable_testing()
foreach(t tst_filenameparser tst_discinfo tst_joinedfilm tst_movieversion tst_versions tst_scanner tst_library tst_matchscore tst_filehash tst_nforeader tst_database
        tst_tmdbpicks tst_tmdb tst_imagecache tst_mediaprobe tst_displayinfo tst_blackborders tst_setup tst_qrcode tst_phoneentry tst_legacymigration tst_backup tst_interruptedscan tst_introfinder)
    add_executable(${t} tests/${t}.cpp)
    target_link_libraries(${t} PRIVATE vaata_core Qt6::Test)
    vaata_dev_options(${t})
    add_test(NAME ${t} COMMAND ${t})
endforeach()
# Tests of the app's own C++ (input, player helpers, subtitles).
foreach(t tst_input tst_player tst_opensubtitles tst_artprovider tst_steamartwork tst_layoutaudit tst_framemeter tst_damagedinput)
    add_executable(${t} tests/${t}.cpp)
    target_link_libraries(${t} PRIVATE vaata_app Qt6::Test)
    vaata_dev_options(${t})
    add_test(NAME ${t} COMMAND ${t})
endforeach()
set_tests_properties(tst_artprovider tst_layoutaudit PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# On a bus of its own, not the desktop's. Without one (the CI image) the test skips itself.
add_executable(tst_singleinstance tests/tst_singleinstance.cpp)
target_link_libraries(tst_singleinstance PRIVATE vaata_app Qt6::Test)
vaata_dev_options(tst_singleinstance)
find_program(DBUS_RUN_SESSION dbus-run-session)
if(DBUS_RUN_SESSION)
    add_test(NAME tst_singleinstance COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_singleinstance>)
else()
    add_test(NAME tst_singleinstance COMMAND tst_singleinstance)
endif()

# The versions and licenses shown in About, held to the Flatpak manifest.
add_executable(tst_about tests/tst_about.cpp)
target_link_libraries(tst_about PRIVATE vaata_app Qt6::Test)
target_compile_definitions(tst_about PRIVATE VAATA_MANIFEST="${CMAKE_SOURCE_DIR}/io.github.figachit.Vaata.yml")
vaata_dev_options(tst_about)
add_test(NAME tst_about COMMAND tst_about)

# Qt Quick Tests for the QML logic with no C++ behind it and for the shared controls. They run copies of the real QML files as
# one module (AppUnderTest), because the app's own module is built into the executable.
set(QMLTEST_DIR ${CMAKE_BINARY_DIR}/qmltest)
foreach(f Theme HoldAction CaretBlink CoverGrid CoverGridLayout Icon IconData ButtonGlyph Pressable Spring Spinner FocusGroup Label Checkbox Menu EdgeMask FileInfoDialog DialogActions Dialog ListRow RowControl SettingRow Button IconButton Switch Stepper FormRow FormList HintBar Modal TitleActions TapArea ScrollPane FocusList HoldMouseArea OnScreenKeyboard KeyCap EntryField FieldAction
        Select GridOptions SidePanel PanelPage PanelList ArtworkPicker FolderPicker LibraryPage Gallery PosterCard SoftArt DotScreen EdgeProgress Shimmer Fade FocusRing Picture PictureFailed RoundedImage ArtKeeper CapText Badge TabPill HoldRing PixelScale EmptyState Illustration QrView UpNextCard SkipIntroButton Scrim ImmersiveBackdrop SeekBar)
    configure_file(qml/${f}.qml ${QMLTEST_DIR}/AppUnderTest/${f}.qml COPYONLY)
endforeach()
configure_file(tests/qml/qmldir ${QMLTEST_DIR}/AppUnderTest/qmldir COPYONLY)
configure_file(tests/qml/MpvItem.qml ${QMLTEST_DIR}/AppUnderTest/MpvItem.qml COPYONLY)
add_executable(tst_qml tests/tst_qml.cpp src/LayoutAudit.cpp)
target_include_directories(tst_qml PRIVATE src)
target_link_libraries(tst_qml PRIVATE Qt6::QuickTest Qt6::Quick)
target_compile_definitions(tst_qml PRIVATE
    VAATA_QMLTEST_DIR="${QMLTEST_DIR}" QUICK_TEST_SOURCE_DIR="${CMAKE_SOURCE_DIR}/tests/qml"
    VAATA_GOLDENS_DIR="${CMAKE_SOURCE_DIR}/tests/qml/goldens" VAATA_FONTS_DIR="${CMAKE_SOURCE_DIR}/fonts")
qt_add_shaders(tst_qml "test_shaders" PREFIX "/shaders" BASE shaders FILES shaders/rounded.frag)
vaata_dev_options(tst_qml)
# Each file is a test of its own, so ctest -j runs them side by side. A warning (a binding that fails, a missing picture) is a
# failure: a test that means to cause one says so with ignoreWarning().
file(GLOB VAATA_QML_TESTS CONFIGURE_DEPENDS tests/qml/tst_*.qml)
foreach(f ${VAATA_QML_TESTS})
    get_filename_component(t ${f} NAME_WE)
    add_test(NAME qml_${t} COMMAND tst_qml -input ${f})
    set_tests_properties(qml_${t} PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen FAIL_REGULAR_EXPRESSION "QWARN")
endforeach()
