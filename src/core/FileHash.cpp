#include "FileHash.h"

#include <QFile>
#include <QtEndian>

namespace FileHash {

QString of(const QString &path)
{
    constexpr qint64 kChunk = 64 * 1024;
    QFile f(path);
    const qint64 size = f.size();
    if (size < kChunk || !f.open(QIODevice::ReadOnly))
        return {};
    quint64 hash = quint64(size);
    auto sum = [&hash](const QByteArray &buf) {
        for (qsizetype i = 0; i + 8 <= buf.size(); i += 8)
            hash += qFromLittleEndian<quint64>(buf.constData() + i);
    };
    sum(f.read(kChunk));
    f.seek(size - kChunk);
    sum(f.read(kChunk));
    return QStringLiteral("%1").arg(hash, 16, 16, QLatin1Char('0'));
}

} // namespace FileHash
