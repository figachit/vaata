#pragma once

#include <QList>
#include <QObject>
#include <QSize>
#include <QString>
#include <QStringList>
#include <QTimer>

class AppSettings;

// Not from Qt: gamescope reports a made-up 96 ppi screen.
class DisplayInfo : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString distance READ distance NOTIFY changed)
    Q_PROPERTY(bool detectedTv READ detectedTv NOTIFY changed)
    Q_PROPERTY(QString reason READ reason NOTIFY changed)
    Q_PROPERTY(QString device READ device NOTIFY changed)
    Q_PROPERTY(QStringList outputs READ outputs NOTIFY changed)
public:
    struct Output {
        QString name;
        bool connected = false;
        bool enabled = false;
        bool internal = false;
        int widthCm = 0;
        int heightCm = 0;
        bool operator==(const Output &) const = default;
    };
    struct Verdict {
        bool tv = false;
        QString reason;
        bool certain = false;
    };

    explicit DisplayInfo(AppSettings *settings, QObject *parent = nullptr);

    QString distance() const;
    static QString distanceFor(const QString &setting, bool detectedTv);
    Q_INVOKABLE static double textScaleFor(const QString &distance, const QString &size);
    bool detectedTv() const { return m_verdict.tv; }
    QString reason() const { return m_verdict.reason; }
    QString device() const { return m_device; }
    QStringList outputs() const;

    Q_INVOKABLE void refresh();

    static QList<Output> readOutputs(const QString &sysRoot);
    static QString readDevice(const QString &sysRoot);
    static Verdict classify(const QList<Output> &outputs, QSize screen);
    static QString describe(const Output &o);

signals:
    void changed();

private:
    AppSettings *m_settings;
    QTimer m_timer;
    QList<Output> m_outputs;
    QString m_device;
    Verdict m_verdict;
    QSize m_screen;
};
