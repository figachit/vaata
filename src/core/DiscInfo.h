#pragma once

#include <QString>
#include <QStringList>

// DVDs and Blu-rays kept as an image (.iso) or as the disc's own files: what the disc is called, and what to play.
namespace DiscInfo {

// "DISC1", "DVD_VIDEO", "New Folder": says nothing about the film.
bool isGenericName(const QString &name);

// The disc's own title: a DVD image's volume label ("CASINO_DISC1"), or the title on a Blu-ray folder. Empty when there is
// none or it says nothing. Reads the file: blocking.
QString title(const QString &path);

// A volume label as a title to search for: "THE_MATRIX_16X9_D1" -> "THE MATRIX". Empty when it says nothing.
QString titleFromLabel(const QString &label);

// Whether these are the loose files of one DVD (VTS_01_1.VOB, VIDEO_TS.VOB, ...) and nothing else.
bool isLooseDvd(const QStringList &videoNames);

// What the player opens for a library path: the path itself, but for a DVD without its index files (.IFO), its film's VOBs
// one after another.
QString playPath(const QString &path);

// A folder for one disc of a film: "CD1", "Heat DVD2". `part` 0: it isn't one.
struct CdFolder {
    int part = 0;
    QString title; // in front of the number; empty when there is none
};
CdFolder cdFolder(const QString &folderName);

// The folder that holds a film's file, or all its CD folders.
QString filmFolder(const QString &filePath);

} // namespace DiscInfo
