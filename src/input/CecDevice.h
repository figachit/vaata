#pragma once

#include <QObject>
#include <QSocketNotifier>

class KeyInjector;

class CecDevice : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY statusChanged)

public:
    CecDevice(KeyInjector *keys, QObject *parent = nullptr);
    ~CecDevice() override;

    QString status() const { return m_status; }
    bool connected() const { return m_fd >= 0; }

    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();

    void handleMessage(const unsigned char *msg, int len);

signals:
    void statusChanged();
    void tvTurnedOff();

private:
    void announceActiveSource();
    void onReadable();
    void onEvent();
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
