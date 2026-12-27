#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>

class AppSettings;

class About : public QObject {
    Q_OBJECT
public:
    explicit About(const AppSettings *settings = nullptr, QObject *parent = nullptr)
        : QObject(parent)
        , m_settings(settings)
    {
    }

    static void installLog(const QString &dir);
    Q_INVOKABLE QString logPath() const;
    Q_INVOKABLE QString logTail(bool previous, int maxBytes = 6000) const;
    Q_INVOKABLE bool lastRunEndedBadly() const;

    Q_INVOKABLE QString report() const;
    Q_INVOKABLE QString saveReport(const QString &text) const;
    Q_INVOKABLE void copyReport(const QString &text) const;
    static QString redacted(QString text, const QString &home, QStringList roots, const QStringList &secrets);

    Q_INVOKABLE QString mpvVersion() const;
    Q_INVOKABLE QString ffmpegVersion() const;
    Q_INVOKABLE QString qtVersion() const;
    Q_INVOKABLE QVariantList credits() const;

private:
    const AppSettings *m_settings;
};
