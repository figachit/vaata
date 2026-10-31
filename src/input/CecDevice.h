#pragma once

#include <QObject>
#include <QSocketNotifier>

class KeyInjector;

// HDMI-CEC remote support through the kernel CEC framework (/dev/cecN).
// Claims a Playback logical address, announces itself as active source and
// turns User Control Pressed/Released messages into key presses.
class CecDevice : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY statusChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)

public:
    CecDevice(KeyInjector *keys, QObject *parent = nullptr);
    ~CecDevice() override;

    bool available() const { return m_fd >= 0; }
    QString status() const { return m_status; }

    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void announceActiveSource();

signals:
    void statusChanged();

private:
    void onReadable();
    void onEvent();
    void handleMessage(const unsigned char *msg, int len);
    void transmit(const QByteArray &bytes);
    void setStatus(const QString &s);

    KeyInjector *m_keys;
    int m_fd = -1;
    QSocketNotifier *m_readNotifier = nullptr;
    QSocketNotifier *m_eventNotifier = nullptr;
    int m_logAddr = 0xf;
    quint16 m_physAddr = 0xffff;
    int m_heldKey = 0;
    QString m_status;
};
