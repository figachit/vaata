#include "GamepadSdl.h"
#include "InputMapping.h"
#include "KeyInjector.h"

#include <QDebug>
#include <QFile>

#ifdef VAATA_HAVE_SDL3
#include <SDL3/SDL.h>
#endif

namespace {
enum AxisGroup { StickX, StickY, TriggerL, TriggerR };

// Separate holders: the D-pad and the stick can both hold Up.
constexpr QLatin1String kAxes("gamepad-axes");

#ifdef VAATA_HAVE_SDL3
constexpr QLatin1String kButtons("gamepad");
constexpr int kPollMs = 8;
// A few checks a second without a pad let the Deck's CPU sleep.
constexpr int kIdlePollMs = 500;

bool onSteamDeck()
{
    QFile f("/sys/class/dmi/id/product_name");
    if (!f.open(QIODevice::ReadOnly))
        return false;
    const QByteArray name = f.readAll().trimmed();
    return name == "Jupiter" || name == "Galileo"; // LCD and OLED
}

int keyForButton(int button)
{
    switch (button) {
    case SDL_GAMEPAD_BUTTON_SOUTH: return Qt::Key_Return;
    case SDL_GAMEPAD_BUTTON_EAST: return Qt::Key_Escape;
    case SDL_GAMEPAD_BUTTON_WEST: return Qt::Key_F2;
    case SDL_GAMEPAD_BUTTON_NORTH: return Qt::Key_F1;
    case SDL_GAMEPAD_BUTTON_START: return Qt::Key_Menu;
    case SDL_GAMEPAD_BUTTON_BACK: return Qt::Key_F3;
    case SDL_GAMEPAD_BUTTON_LEFT_SHOULDER: return Qt::Key_PageUp;
    case SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER: return Qt::Key_PageDown;
    case SDL_GAMEPAD_BUTTON_DPAD_UP: return Qt::Key_Up;
    case SDL_GAMEPAD_BUTTON_DPAD_DOWN: return Qt::Key_Down;
    case SDL_GAMEPAD_BUTTON_DPAD_LEFT: return Qt::Key_Left;
    case SDL_GAMEPAD_BUTTON_DPAD_RIGHT: return Qt::Key_Right;
    default: return 0;
    }
}

#endif
} // namespace

GamepadSdl::GamepadSdl(KeyInjector *keys, QObject *parent)
    : QObject(parent)
    , m_keys(keys)
{
#ifdef VAATA_HAVE_SDL3
    // SDL has no window here, so it never sees focus.
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    // SDL's HIDAPI drivers can switch off the Deck's trackpad mouse, also after exit. evdev is enough.
    SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI, "0");
    SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI_STEAM, "0");
    SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI_STEAMDECK, "0");
    SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI_STEAM_HORI, "0");
    if (!SDL_Init(SDL_INIT_GAMEPAD | SDL_INIT_EVENTS)) {
        qWarning() << "SDL gamepad init failed:" << SDL_GetError();
        return;
    }
    m_ok = true;
    m_timer.setInterval(kPollMs);
    connect(&m_timer, &QTimer::timeout, this, &GamepadSdl::poll);
    m_timer.start();
#else
    Q_UNUSED(m_keys);
#endif
}

GamepadSdl::~GamepadSdl()
{
#ifdef VAATA_HAVE_SDL3
    if (m_ok) {
        int n = 0;
        if (SDL_JoystickID *ids = SDL_GetGamepads(&n)) {
            for (int i = 0; i < n; ++i)
                if (SDL_Gamepad *pad = SDL_GetGamepadFromID(ids[i]))
                    SDL_CloseGamepad(pad);
            SDL_free(ids);
        }
        SDL_Quit();
    }
#endif
}

bool GamepadSdl::accepts(quint32 instanceId) const
{
    bool haveVirtual = false;
    for (bool v : m_pads)
        haveVirtual |= v;
    return !haveVirtual || m_pads.value(instanceId, false);
}

void GamepadSdl::setAxisKey(int group, int key)
{
    const int current = m_axisKey.value(group, 0);
    if (current == key)
        return;
    if (current)
        m_keys->release(current, kAxes);
    m_axisKey[group] = key;
    if (key)
        m_keys->press(key, true, QStringLiteral("gamepad"), kAxes);
}

void GamepadSdl::poll()
{
#ifdef VAATA_HAVE_SDL3
    SDL_Event ev;
    while (SDL_PollEvent(&ev)) {
        switch (ev.type) {
        case SDL_EVENT_GAMEPAD_ADDED: {
            if (SDL_Gamepad *pad = SDL_OpenGamepad(ev.gdevice.which)) {
                ++m_count;
                // Steam Input's virtual pad.
                m_pads.insert(ev.gdevice.which, SDL_GetGamepadVendor(pad) == 0x28de && SDL_GetGamepadProduct(pad) == 0x11ff);
                m_name = QString::fromUtf8(SDL_GetGamepadName(pad));
                switch (SDL_GetGamepadType(pad)) {
                case SDL_GAMEPAD_TYPE_PS3:
                case SDL_GAMEPAD_TYPE_PS4:
                case SDL_GAMEPAD_TYPE_PS5: m_style = "playstation"; break;
                case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_PRO:
                case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_PAIR: m_style = "nintendo"; break;
                default: m_style = "xbox"; break;
                }
                if ((m_pads.value(ev.gdevice.which) || m_name.contains("Steam Deck")) && onSteamDeck())
                    m_style = "steamdeck";
                qInfo().noquote() << "controller:" << m_name
                                  << QStringLiteral("%1:%2")
                                         .arg(SDL_GetGamepadVendor(pad), 4, 16, QLatin1Char('0'))
                                         .arg(SDL_GetGamepadProduct(pad), 4, 16, QLatin1Char('0'));
                emit connectedChanged();
            }
            break;
        }
        case SDL_EVENT_GAMEPAD_REMOVED:
            if (SDL_Gamepad *pad = SDL_GetGamepadFromID(ev.gdevice.which))
                SDL_CloseGamepad(pad);
            m_pads.remove(ev.gdevice.which);
            qInfo() << "controller disconnected";
            m_count = qMax(0, m_count - 1);
            m_keys->releaseAll(kButtons);
            m_keys->releaseAll(kAxes);
            m_axisKey.clear();
            emit connectedChanged();
            break;
        case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
            if (!accepts(ev.gbutton.which))
                break;
            if (const int key = keyForButton(ev.gbutton.button))
                m_keys->press(key, KeyInjector::isRepeatable(key), QStringLiteral("gamepad"), kButtons);
            break;
        case SDL_EVENT_GAMEPAD_BUTTON_UP:
            if (!accepts(ev.gbutton.which))
                break;
            if (const int key = keyForButton(ev.gbutton.button))
                m_keys->release(key, kButtons);
            break;
        case SDL_EVENT_GAMEPAD_AXIS_MOTION: {
            if (!accepts(ev.gaxis.which))
                break;
            const int v = ev.gaxis.value;
            const int held = [&] {
                switch (ev.gaxis.axis) {
                case SDL_GAMEPAD_AXIS_LEFTX: return m_axisKey.value(StickX);
                case SDL_GAMEPAD_AXIS_LEFTY: return m_axisKey.value(StickY);
                default: return 0;
                }
            }();
            using namespace InputMapping;
            switch (ev.gaxis.axis) {
            case SDL_GAMEPAD_AXIS_LEFTX: setAxisKey(StickX, stickKey(v, held, Qt::Key_Left, Qt::Key_Right)); break;
            case SDL_GAMEPAD_AXIS_LEFTY: setAxisKey(StickY, stickKey(v, held, Qt::Key_Up, Qt::Key_Down)); break;
            case SDL_GAMEPAD_AXIS_LEFT_TRIGGER: setAxisKey(TriggerL, triggerKey(v, Qt::Key_AudioRewind)); break;
            case SDL_GAMEPAD_AXIS_RIGHT_TRIGGER: setAxisKey(TriggerR, triggerKey(v, Qt::Key_AudioForward)); break;
            default: break;
            }
            break;
        }
        default: break;
        }
    }
    const int interval = m_count > 0 ? kPollMs : kIdlePollMs;
    if (m_timer.interval() != interval)
        m_timer.setInterval(interval);
#endif
}
