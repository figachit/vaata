#pragma once

#include <QString>
#include <QStringList>

namespace DiscInfo {

bool isGenericName(const QString &name);

QString title(const QString &path);

QString titleFromLabel(const QString &label);

bool isLooseDvd(const QStringList &videoNames);

QString playPath(const QString &path);

struct CdFolder {
    int part = 0;
    QString title;
};
CdFolder cdFolder(const QString &folderName);

QString filmFolder(const QString &filePath);

} // namespace DiscInfo
