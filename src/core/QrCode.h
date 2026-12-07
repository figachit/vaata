#pragma once

#include <QObject>
#include <QString>

// A QR code for QML (`qr`): the squares as one SVG path, to draw with a Shape. The text is a short address, so the
// smallest code that holds it at Medium error correction is used.
class QrCode : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;

    // One 1 x 1 square per dark module ("M x y h1v1h-1z"), empty for empty text.
    Q_INVOKABLE QString pathData(const QString &text) const;
    // The side of the code in modules, 0 for empty text. Too long to encode also gives 0.
    Q_INVOKABLE int modules(const QString &text) const;
};
