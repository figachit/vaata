#pragma once

#include <QObject>
#include <QString>

class QrCode : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;

    Q_INVOKABLE QString pathData(const QString &text) const;
    Q_INVOKABLE int modules(const QString &text) const;
};
