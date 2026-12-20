cmake_minimum_required(VERSION 3.25)   # as CMakePresets.json needs
# The version comes from the release tag: CI computes it from the commit titles (semantic-release) and
# scripts/build.sh <version> passes it in. Any other build is a development one. Never write a version here by hand.
set(KINAZALA_VERSION_STRING "0.0.0-dev" CACHE STRING "Release version (Semantic Versioning), set by scripts/build.sh")
# CMake's own version cannot carry a pre-release label (-alpha.N), so it takes the numbers in front.
string(REGEX MATCH "^[0-9]+\\.[0-9]+\\.[0-9]+" KINAZALA_VERSION_NUMBER "${KINAZALA_VERSION_STRING}")
if(NOT KINAZALA_VERSION_NUMBER)
    message(FATAL_ERROR "KINAZALA_VERSION_STRING (${KINAZALA_VERSION_STRING}) is not a Semantic Versioning version")
endif()
project(kinazala VERSION ${KINAZALA_VERSION_NUMBER} LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)   # for clang-tidy, clazy and clangd

# Developer options; CMakePresets.json has ready combinations (dev, ci, asan,
# tsan, coverage, profile, release).
option(KINAZALA_WARNINGS_AS_ERRORS "Treat warnings in the app's own code as errors" OFF)
set(KINAZALA_SANITIZE "" CACHE STRING "Sanitizers for the app and tests, e.g. address,undefined or thread")
option(KINAZALA_COVERAGE "Instrument for test coverage (gcov / gcovr)" OFF)
# Compiling the QML to C++ at build time makes the shipped app start faster, but it is about half of all compile time.
# CI never runs the app, so the ci preset turns it off.
option(KINAZALA_QML_CACHEGEN "Compile the QML files to C++ at build time" ON)
option(KINAZALA_FAST_TOOLS "Use ccache and the mold linker when they are installed" ON)

if(KINAZALA_FAST_TOOLS)
    # flatpak-builder --ccache already wraps the compiler (it sets CCACHE_DIR).
    find_program(KINAZALA_CCACHE ccache)
    if(KINAZALA_CCACHE AND NOT CMAKE_CXX_COMPILER_LAUNCHER AND NOT DEFINED ENV{CCACHE_DIR})
        set(CMAKE_CXX_COMPILER_LAUNCHER "${KINAZALA_CCACHE}")
    endif()
    include(CheckLinkerFlag)
    check_linker_flag(CXX "-fuse-ld=mold" KINAZALA_HAVE_MOLD)
    if(KINAZALA_HAVE_MOLD)
        add_link_options(-fuse-ld=mold)
    endif()
endif()

# Warnings, sanitizers and coverage for the app's own targets only (not for
# Qt's generated code or other libraries).
function(kinazala_dev_options target)
    target_compile_options(${target} PRIVATE -Wall -Wextra)
    if(KINAZALA_WARNINGS_AS_ERRORS)
        target_compile_options(${target} PRIVATE -Werror)
    endif()
    if(KINAZALA_SANITIZE)
        target_compile_options(${target} PRIVATE -fsanitize=${KINAZALA_SANITIZE} -fno-omit-frame-pointer)
        target_link_options(${target} PRIVATE -fsanitize=${KINAZALA_SANITIZE})
    endif()
    if(KINAZALA_COVERAGE)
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
option(KINAZALA_REQUIRE_SDL3 "Fail when SDL3 (gamepads) isn't found" OFF)
if(KINAZALA_REQUIRE_SDL3 AND NOT SDL3_FOUND)
    message(FATAL_ERROR "SDL3 not found (pkg-config sdl3)")
endif()
pkg_check_modules(AV REQUIRED IMPORTED_TARGET libavformat libavcodec libswscale libavutil)

qt_standard_project_setup(REQUIRES 6.5)
qt_policy(SET QTP0004 NEW)

# Nayuki's QR code generator, vendored as it is (MIT, licenses/qrcodegen-MIT.txt): no project warning flags on it.
add_library(qrcodegen STATIC src/third_party/qrcodegen/qrcodegen.cpp)
target_include_directories(qrcodegen PUBLIC src/third_party/qrcodegen)

# Library code shared by the app and the tests.
add_library(kinazala_core STATIC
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
    src/core/AppSettings.cpp
    src/core/DisplayInfo.cpp
    src/core/FrameGrabber.cpp
    src/core/BlackBorders.cpp
    src/core/FileHash.cpp
    src/core/MediaProbe.cpp
    src/core/MatchScore.cpp
)
target_include_directories(kinazala_core PUBLIC src)
target_link_libraries(kinazala_core PUBLIC qrcodegen Qt6::Core Qt6::Gui Qt6::Sql Qt6::Network Qt6::Concurrent PkgConfig::AV)
kinazala_dev_options(kinazala_core)

# The app's other C++ (input, subtitles, trailers, system helpers): a library
# too, so the tests can use it. Only what QML registers (MpvItem) stays in the
# executable with the QML module.
add_library(kinazala_app STATIC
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
    src/ScreenInhibitor.cpp
    src/ScriptRunner.cpp
    src/SteamArtwork.cpp
    src/UiSounds.cpp
)
target_include_directories(kinazala_app PUBLIC src src/player)
target_link_libraries(kinazala_app PUBLIC kinazala_core Qt6::Quick Qt6::DBus Qt6::Multimedia PkgConfig::MPV)
target_compile_definitions(kinazala_app PUBLIC KINAZALA_VERSION="${KINAZALA_VERSION_STRING}")
kinazala_dev_options(kinazala_app)
if(SDL3_FOUND)
    target_link_libraries(kinazala_app PRIVATE PkgConfig::SDL3)
    target_compile_definitions(kinazala_app PRIVATE KINAZALA_HAVE_SDL3)
endif()

qt_add_executable(kinazala
    src/main.cpp
    src/player/MpvItem.cpp
)

if(NOT KINAZALA_QML_CACHEGEN)
    set(KINAZALA_NO_CACHEGEN NO_CACHEGEN)
endif()

set_source_files_properties(qml/Theme.qml qml/IconData.qml qml/MaskPool.qml qml/ArtKeeper.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(kinazala
    URI Kinazala
    VERSION 1.0
    ${KINAZALA_NO_CACHEGEN}
    QML_FILES
        qml/Main.qml
        qml/Theme.qml
        qml/IconData.qml
        qml/MaskPool.qml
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

# The dot screen's shader, compiled for every graphics API at build time.
qt_add_shaders(kinazala "shaders"
    PREFIX "/shaders"
    BASE shaders
    FILES shaders/dots.frag
)

# Inter (SIL Open Font License, fonts/OFL.txt), https://rsms.me/inter/
qt_add_resources(kinazala "fonts"
    PREFIX "/fonts"
    BASE fonts
    FILES fonts/Inter-Regular.ttf fonts/Inter-Medium.ttf fonts/Inter-SemiBold.ttf fonts/Inter-Bold.ttf
)

# Qt Quick named here too: the QML type registration of MpvItem looks for
# the modules this target links itself.
target_link_libraries(kinazala PRIVATE kinazala_app Qt6::Quick Qt6::QuickShapes Qt6::OpenGL)
kinazala_dev_options(kinazala)

install(TARGETS kinazala RUNTIME DESTINATION bin)
# Steam library artwork, copied into Steam when launched from a shortcut.
install(FILES steam/grid-portrait.png steam/header.png steam/hero.png steam/logo.png steam/icon.png
        DESTINATION share/kinazala/steam)
# Inter for subtitles too (mpv reads fonts from files, not Qt resources).
install(FILES fonts/Inter-Medium.ttf fonts/OFL.txt DESTINATION share/kinazala/fonts)
install(FILES licenses/qrcodegen-MIT.txt DESTINATION share/kinazala/licenses)
install(FILES licenses/tabler-icons.txt DESTINATION share/kinazala/licenses)   # the icons in qml/Icon.qml
# Interface sounds (UiSounds): UI SFX's "zen" pack, CC0 (licenses/uisfx-audio-CC0.txt).
file(GLOB KINAZALA_SOUNDS sounds/*.wav)
install(FILES ${KINAZALA_SOUNDS} DESTINATION share/kinazala/sounds)
install(FILES licenses/uisfx-audio-CC0.txt DESTINATION share/kinazala/licenses)
install(FILES packaging/org.kinazala.Kinazala.desktop DESTINATION share/applications)
# AppStream writes a pre-release as 1.0.0~alpha.1, so it sorts before 1.0.0.
string(REPLACE "-" "~" KINAZALA_METAINFO_VERSION "${KINAZALA_VERSION_STRING}")
string(TIMESTAMP KINAZALA_RELEASE_DATE "%Y-%m-%d" UTC)
configure_file(packaging/org.kinazala.Kinazala.metainfo.xml.in org.kinazala.Kinazala.metainfo.xml @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kinazala.Kinazala.metainfo.xml DESTINATION share/metainfo)
install(FILES packaging/org.kinazala.Kinazala.svg DESTINATION share/icons/hicolor/scalable/apps)

enable_testing()
foreach(t tst_filenameparser tst_scanner tst_library tst_matchscore tst_filehash tst_nforeader tst_database
        tst_tmdbpicks tst_tmdb tst_imagecache tst_mediaprobe tst_displayinfo tst_blackborders tst_setup tst_qrcode tst_phoneentry)
    add_executable(${t} tests/${t}.cpp)
    target_link_libraries(${t} PRIVATE kinazala_core Qt6::Test)
    kinazala_dev_options(${t})
    add_test(NAME ${t} COMMAND ${t})
endforeach()
# Tests of the app's own C++ (input, player helpers, subtitles).
foreach(t tst_input tst_player tst_opensubtitles tst_artprovider)
    add_executable(${t} tests/${t}.cpp)
    target_link_libraries(${t} PRIVATE kinazala_app Qt6::Test)
    kinazala_dev_options(${t})
    add_test(NAME ${t} COMMAND ${t})
endforeach()
set_tests_properties(tst_artprovider PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# The versions and licenses shown in About, held to the Flatpak manifest.
add_executable(tst_about tests/tst_about.cpp)
target_link_libraries(tst_about PRIVATE kinazala_app Qt6::Test)
target_compile_definitions(tst_about PRIVATE KINAZALA_MANIFEST="${CMAKE_SOURCE_DIR}/org.kinazala.Kinazala.yml")
kinazala_dev_options(tst_about)
add_test(NAME tst_about COMMAND tst_about)

# Qt Quick Tests for the QML logic with no C++ behind it and for the shared controls. They run copies of the real QML files as
# one module (KinazalaUnderTest), because the app's own module is built into the executable.
set(QMLTEST_DIR ${CMAKE_BINARY_DIR}/qmltest)
foreach(f Theme HoldAction CaretBlink CoverGrid CoverGridLayout Icon IconData ButtonGlyph Pressable Spring Spinner FocusGroup Label Checkbox Menu EdgeMask FileInfoDialog DialogActions Dialog ListRow RowControl SettingRow Button IconButton Switch Stepper FormRow FormList HintBar Modal TitleActions TapArea ScrollPane FocusList HoldMouseArea OnScreenKeyboard KeyCap EntryField FieldAction
        Select GridOptions SidePanel PanelPage PanelList ArtworkPicker LibraryPage Gallery PosterCard SoftArt DotScreen EdgeProgress Shimmer Fade FocusRing Picture PictureFailed RoundedImage MaskPool ArtKeeper CapText Badge TabPill HoldRing PixelScale EmptyState Illustration QrView)
    configure_file(qml/${f}.qml ${QMLTEST_DIR}/KinazalaUnderTest/${f}.qml COPYONLY)
endforeach()
configure_file(tests/qml/qmldir ${QMLTEST_DIR}/KinazalaUnderTest/qmldir COPYONLY)
add_executable(tst_qml tests/tst_qml.cpp)
target_link_libraries(tst_qml PRIVATE Qt6::QuickTest Qt6::Quick)
target_compile_definitions(tst_qml PRIVATE
    KINAZALA_QMLTEST_DIR="${QMLTEST_DIR}" QUICK_TEST_SOURCE_DIR="${CMAKE_SOURCE_DIR}/tests/qml"
    KINAZALA_GOLDENS_DIR="${CMAKE_SOURCE_DIR}/tests/qml/goldens" KINAZALA_FONTS_DIR="${CMAKE_SOURCE_DIR}/fonts")
kinazala_dev_options(tst_qml)
add_test(NAME tst_qml COMMAND tst_qml)
set_tests_properties(tst_qml PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)
