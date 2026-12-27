#pragma once

#include <QString>
#include <QStringList>

namespace DiscInfo {

bool isGenericName(const QString &name);

QString title(const QString &path);

QString titleFromLabel(const QString &label);

bool isLooseDvd(const QStringList &videoNames);

QString playPath(const QString &path);

// A fake film can be a list of web addresses. Only discs, joined films and trailers may open what they name.
bool mayOpenLinks(const QString &url);

// A folder or an image.
bool isDisc(const QString &url);

// What mpv looks for beside a film, from its own options.
struct SideKinds {
    QStringList folders, subtitles, audio;
};
struct SideFiles {
    bool refused = false; // one is not what its name says
    QStringList subtitles, audio;
};
// Slow: reads each of them.
SideFiles filesBeside(const QString &disc, const SideKinds &kinds);

struct CdFolder {
    int part = 0;
    QString title;
};
CdFolder cdFolder(const QString &folderName);

QString filmFolder(const QString &filePath);

} // namespace DiscInfo
