#pragma once

#include <QList>
#include <QObject>
#include <QSize>
#include <QString>
#include <QStringList>
#include <QTimer>

class AppSettings;

// How far from the screen you sit, exposed to QML as `displayInfo`. Detected: a handheld's own screen or a TV or monitor.
// Qt cannot tell: under gamescope it reports a made-up 96 ppi screen, so the size is useless there. The kernel's
// display connectors can: an external one in use means a TV or monitor, only the built-in panel means a handheld.
class DisplayInfo : public QObject {
    Q_OBJECT
    // How far you sit, which the app acts on: the Viewing distance setting ("close", "desk" or "couch") if it is not Auto,
    // else "couch" for a TV and "close" for a handheld, as detected.
    Q_PROPERTY(QString distance READ distance NOTIFY changed)
    Q_PROPERTY(bool detectedTv READ detectedTv NOTIFY changed)
    // Why it was detected so, in a sentence, and what it looked at (for the About page).
    Q_PROPERTY(QString reason READ reason NOTIFY changed)
    Q_PROPERTY(QString device READ device NOTIFY changed)
    Q_PROPERTY(QStringList outputs READ outputs NOTIFY changed)
public:
    struct Output {
        QString name; // "eDP-1", "HDMI-A-1"
        bool connected = false;
        bool enabled = false; // showing something right now; goes off when the screen sleeps, so it only breaks ties
        bool internal = false; // the device's own panel
        int widthCm = 0; // from the EDID; 0 when it does not say
        int heightCm = 0;
        bool operator==(const Output &) const = default;
    };
    struct Verdict {
        bool tv = false;
        QString reason;
        bool certain = false; // false: a guess from the screen size, which a refresh may replace with the last certain answer
    };

    explicit DisplayInfo(AppSettings *settings, QObject *parent = nullptr);

    QString distance() const;
    // The distance for a Viewing distance setting and a TV verdict. Auto never gives "desk".
    static QString distanceFor(const QString &setting, bool detectedTv);
    // The text scale: the distance's base (Couch a little bigger) plus the Interface size's step, kept in range.
    Q_INVOKABLE static double textScaleFor(const QString &distance, const QString &size);
    bool detectedTv() const { return m_verdict.tv; }
    QString reason() const { return m_verdict.reason; }
    QString device() const { return m_device; }
    QStringList outputs() const;

    // Reads the connectors again (the dock can be plugged in while the app runs).
    Q_INVOKABLE void refresh();

    // `sysRoot` is "/sys", or a copy of its class/drm and class/dmi/id for the tests.
    static QList<Output> readOutputs(const QString &sysRoot);
    static QString readDevice(const QString &sysRoot);
    // `screen` is the size Qt reports, used only when the connectors say nothing.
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
