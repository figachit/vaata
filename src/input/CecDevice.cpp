#include "CecDevice.h"
#include "KeyInjector.h"

#include <QDebug>
#include <QDir>

#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <linux/cec.h>
#include <sys/ioctl.h>
#include <unistd.h>

namespace {

// CEC UI command codes (HDMI-CEC 1.4 table 27).
int keyForUiCommand(int code)
{
    switch (code) {
    case 0x00: return Qt::Key_Return;        // Select
    case 0x2B: return Qt::Key_Return;        // Enter
    case 0x01: return Qt::Key_Up;
    case 0x02: return Qt::Key_Down;
    case 0x03: return Qt::Key_Left;
    case 0x04: return Qt::Key_Right;
    case 0x09: case 0x0A: case 0x0B: case 0x71: // Root / Setup / Contents menu, Blue
        return Qt::Key_Menu;
    case 0x0D: return Qt::Key_Escape;        // Exit / Back
    case 0x35: return Qt::Key_Info;          // Display information
    case 0x51: case 0x72: return Qt::Key_F1; // Subtitles, Red
    case 0x73: return Qt::Key_F2;            // Green
    case 0x74: return Qt::Key_F3;            // Yellow
    case 0x30: return Qt::Key_PageUp;        // Channel up
    case 0x31: return Qt::Key_PageDown;      // Channel down
    case 0x44: case 0x60: return Qt::Key_MediaPlay;
    case 0x46: case 0x61: return Qt::Key_MediaTogglePlayPause; // Pause, Pause-Play function
    case 0x45: case 0x64: return Qt::Key_MediaStop;
    case 0x48: return Qt::Key_AudioRewind;
    case 0x49: return Qt::Key_AudioForward;
    case 0x4B: return Qt::Key_MediaNext;
    case 0x4C: return Qt::Key_MediaPrevious;
    default:
        if (code >= 0x20 && code <= 0x29)
            return Qt::Key_0 + (code - 0x20);
        return 0;
    }
}

bool repeatable(int key)
{
    return key == Qt::Key_Up || key == Qt::Key_Down || key == Qt::Key_Left || key == Qt::Key_Right
        || key == Qt::Key_AudioRewind || key == Qt::Key_AudioForward;
}

} // namespace

CecDevice::CecDevice(KeyInjector *keys, QObject *parent)
    : QObject(parent)
    , m_keys(keys)
{
}

CecDevice::~CecDevice()
{
    stop();
}

void CecDevice::setStatus(const QString &s)
{
    m_status = s;
    emit statusChanged();
}

void CecDevice::start()
{
    if (m_fd >= 0)
        return;
    const QStringList devices = QDir("/dev").entryList({"cec*"}, QDir::System, QDir::Name);
    for (const QString &name : devices) {
        const QByteArray path = ("/dev/" + name).toLocal8Bit();
        int fd = ::open(path.constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0)
            continue;

        cec_caps caps{};
        if (ioctl(fd, CEC_ADAP_G_CAPS, &caps) < 0) {
            ::close(fd);
            continue;
        }
        // Receive everything addressed to us; kernel still handles core messages.
        __u32 mode = CEC_MODE_INITIATOR | CEC_MODE_FOLLOWER;
        if (ioctl(fd, CEC_S_MODE, &mode) < 0) {
            qWarning() << "CEC: cannot become follower on" << name << strerror(errno);
            ::close(fd);
            continue;
        }

        cec_log_addrs laddrs{};
        ioctl(fd, CEC_ADAP_G_LOG_ADDRS, &laddrs);
        if (laddrs.num_log_addrs == 0 && (caps.capabilities & CEC_CAP_LOG_ADDRS)) {
            std::memset(&laddrs, 0, sizeof(laddrs));
            laddrs.cec_version = CEC_OP_CEC_VERSION_1_4;
            laddrs.vendor_id = CEC_VENDOR_ID_NONE;
            std::strncpy(laddrs.osd_name, "Kinazala", sizeof(laddrs.osd_name) - 1);
            laddrs.num_log_addrs = 1;
            laddrs.log_addr_type[0] = CEC_LOG_ADDR_TYPE_PLAYBACK;
            laddrs.primary_device_type[0] = CEC_OP_PRIM_DEVTYPE_PLAYBACK;
            laddrs.all_device_types[0] = CEC_OP_ALL_DEVTYPE_PLAYBACK;
            if (ioctl(fd, CEC_ADAP_S_LOG_ADDRS, &laddrs) < 0)
                qWarning() << "CEC: cannot claim logical address:" << strerror(errno);
        }
        if (laddrs.num_log_addrs > 0 && laddrs.log_addr[0] != CEC_LOG_ADDR_INVALID)
            m_logAddr = laddrs.log_addr[0];
        ioctl(fd, CEC_ADAP_G_PHYS_ADDR, &m_physAddr);

        m_fd = fd;
        m_readNotifier = new QSocketNotifier(fd, QSocketNotifier::Read, this);
        connect(m_readNotifier, &QSocketNotifier::activated, this, &CecDevice::onReadable);
        m_eventNotifier = new QSocketNotifier(fd, QSocketNotifier::Exception, this);
        connect(m_eventNotifier, &QSocketNotifier::activated, this, &CecDevice::onEvent);

        setStatus(tr("Connected (%1, %2)").arg(name, QString::fromUtf8(caps.name)));
        announceActiveSource();
        return;
    }
    setStatus(devices.isEmpty() ? tr("No CEC adapter found") : tr("CEC adapter not accessible"));
}

void CecDevice::stop()
{
    if (m_fd < 0)
        return;
    m_keys->releaseAll();
    m_heldKey = 0;   // released above; the next press must go through
    delete m_readNotifier;
    delete m_eventNotifier;
    m_readNotifier = m_eventNotifier = nullptr;
    ::close(m_fd);
    m_fd = -1;
    setStatus(tr("Off"));
}

void CecDevice::transmit(const QByteArray &bytes)
{
    if (m_fd < 0 || bytes.size() < 1 || bytes.size() > CEC_MAX_MSG_SIZE)
        return;
    cec_msg msg{};
    msg.len = bytes.size();
    std::memcpy(msg.msg, bytes.constData(), bytes.size());
    if (ioctl(m_fd, CEC_TRANSMIT, &msg) < 0 && errno != EAGAIN)
        qWarning() << "CEC transmit failed:" << strerror(errno);
}

void CecDevice::announceActiveSource()
{
    if (m_fd < 0 || m_physAddr == 0xffff || m_logAddr == 0xf)
        return;
    // <Active Source> broadcast, then tell the TV our menu is active so it
    // forwards remote buttons to us.
    transmit(QByteArray()
                 .append(char((m_logAddr << 4) | 0xf))
                 .append(char(CEC_MSG_ACTIVE_SOURCE))
                 .append(char(m_physAddr >> 8))
                 .append(char(m_physAddr & 0xff)));
    transmit(QByteArray()
                 .append(char((m_logAddr << 4) | 0x0))
                 .append(char(CEC_MSG_MENU_STATUS))
                 .append(char(CEC_OP_MENU_STATE_ACTIVATED)));
}

void CecDevice::onEvent()
{
    cec_event ev{};
    while (ioctl(m_fd, CEC_DQEVENT, &ev) == 0) {
        if (ev.event == CEC_EVENT_STATE_CHANGE) {
            m_physAddr = ev.state_change.phys_addr;
            cec_log_addrs laddrs{};
            if (ioctl(m_fd, CEC_ADAP_G_LOG_ADDRS, &laddrs) == 0 && laddrs.num_log_addrs > 0
                && laddrs.log_addr[0] != CEC_LOG_ADDR_INVALID)
                m_logAddr = laddrs.log_addr[0];
            announceActiveSource();
        }
    }
}

void CecDevice::onReadable()
{
    cec_msg msg{};
    while (true) {
        std::memset(&msg, 0, sizeof(msg));
        if (ioctl(m_fd, CEC_RECEIVE, &msg) < 0)
            break;
        handleMessage(msg.msg, int(msg.len));
    }
}

void CecDevice::handleMessage(const unsigned char *msg, int len)
{
    if (len < 2)
        return;
    const int from = msg[0] >> 4;
    const int opcode = msg[1];
    auto reply = [&](std::initializer_list<int> payload) {
        QByteArray b;
        b.append(char((m_logAddr << 4) | from));
        for (int v : payload)
            b.append(char(v));
        transmit(b);
    };

    switch (opcode) {
    case CEC_MSG_USER_CONTROL_PRESSED: {
        if (len < 3)
            return;
        const int key = keyForUiCommand(msg[2]);
        if (m_heldKey && m_heldKey != key)
            m_keys->release(m_heldKey);
        if (!key) {
            m_heldKey = 0;
            return;
        }
        if (m_heldKey != key) {
            // TVs resend "pressed" while a button is held; our injector repeats.
            m_keys->press(key, repeatable(key), QStringLiteral("remote"));
            emit m_keys->activity("cec");
            m_heldKey = key;
        }
        break;
    }
    case CEC_MSG_USER_CONTROL_RELEASED:
        if (m_heldKey)
            m_keys->release(m_heldKey);
        m_heldKey = 0;
        break;
    case CEC_MSG_MENU_REQUEST:
        reply({CEC_MSG_MENU_STATUS, CEC_OP_MENU_STATE_ACTIVATED});
        break;
    case CEC_MSG_GIVE_DECK_STATUS:
        reply({CEC_MSG_DECK_STATUS, CEC_OP_DECK_INFO_PLAY});
        break;
    case CEC_MSG_REQUEST_ACTIVE_SOURCE:
        announceActiveSource();
        break;
    case CEC_MSG_SET_STREAM_PATH:
        if (len >= 4 && ((msg[2] << 8) | msg[3]) == m_physAddr)
            announceActiveSource();
        break;
    default:
        break;
    }
}
