#include "QrCode.h"

#include <exception>

#include "qrcodegen.hpp"

namespace {
bool encode(const QString &text, qrcodegen::QrCode &out)
{
    if (text.isEmpty())
        return false;
    try {
        out = qrcodegen::QrCode::encodeText(text.toUtf8().constData(), qrcodegen::QrCode::Ecc::MEDIUM);
    } catch (const std::exception &) { // longer than the biggest code holds
        return false;
    }
    return true;
}
} // namespace

QString QrCode::pathData(const QString &text) const
{
    qrcodegen::QrCode code = qrcodegen::QrCode::encodeText("", qrcodegen::QrCode::Ecc::MEDIUM);
    if (!encode(text, code))
        return {};
    QString d;
    for (int y = 0; y < code.getSize(); ++y)
        for (int x = 0; x < code.getSize(); ++x)
            if (code.getModule(x, y))
                d += QStringLiteral("M%1 %2h1v1h-1z").arg(x).arg(y);
    return d;
}

int QrCode::modules(const QString &text) const
{
    qrcodegen::QrCode code = qrcodegen::QrCode::encodeText("", qrcodegen::QrCode::Ecc::MEDIUM);
    return encode(text, code) ? code.getSize() : 0;
}
