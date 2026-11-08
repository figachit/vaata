#include "GamepadSdl.h"
#include "KeyInjector.h"

#include <QDebug>
#include <QFile>

#ifdef KINAZALA_HAVE_SDL3
#include <SDL3/SDL.h>
#endif

namespace {
enum AxisGroup { StickX, StickY, TriggerL, TriggerR };

#ifdef KINAZALA_HAVE_SDL3
constexpr int kPollMs = 8;
// With no pad connected, only looking out for one: a few checks a second
// instead of 125 keeps the Deck's CPU asleep.
constexpr int kIdlePollMs = 500;
constexpr int kStickThreshold = 16000;
constexpr int kStickRelease = 9000;
constexpr int kTriggerThreshold = 12000;

bool onSteamDeck()
{
    QFile f("/sys/class/dmi/id/product_name");
    if (!f.open(QIODevice::ReadOnly))
        return false;
    const QByteArray name = f.readAll().trimmed();
    return name == "Jupiter" || name == "Galileo"; // LCD and OLED models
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

bool isRepeatable(int key)
{
    switch (key) {
    case Qt::Key_Up:
    case Qt::Key_Down:
    case Qt::Key_Left:
    case Qt::Key_Right:
    case Qt::Key_PageUp:
    case Qt::Key_PageDown:
    case Qt::Key_AudioRewind:
    case Qt::Key_AudioForward: return true;
    default: return false;
    }
}
#endif
} // namespace

GamepadSdl::GamepadSdl(KeyInjector *keys, QObject *parent)
    : QObject(parent)
    , m_keys(keys)
{
#ifdef KINAZALA_HAVE_SDL3
    // We have no SDL window, so SDL never sees focus; accept events anyway.
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    // Never talk to controllers over raw HID. SDL's HIDAPI drivers send
    // configuration reports to the device; for the Deck's built-in controller
    // that switches off its trackpad mouse and keyboard mappings, and Steam
    // doesn't always restore them after we exit (Desktop Mode loses the
    // mouse). The kernel evdev drivers give us everything we need, and in
    // Steam the virtual gamepad is evdev anyway.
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
#ifdef KINAZALA_HAVE_SDL3
    if (m_ok) {
        // Close every pad explicitly so the devices are handed back cleanly.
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
        m_keys->release(current);
    m_axisKey[group] = key;
    if (key)
        m_keys->press(key, true);
}

void GamepadSdl::poll()
{
#ifdef KINAZALA_HAVE_SDL3
    SDL_Event ev;
    while (SDL_PollEvent(&ev)) {
        switch (ev.type) {
        case SDL_EVENT_GAMEPAD_ADDED: {
            if (SDL_Gamepad *pad = SDL_OpenGamepad(ev.gdevice.which)) {
                ++m_count;
                // Steam Input virtual gamepad: Valve vendor id, product 0x11ff.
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
                // On a Steam Deck the built-in controls (directly or through
                // Steam's virtual pad) are labelled A/B/X/Y with L1/R1.
                if ((m_pads.value(ev.gdevice.which) || m_name.contains("Steam Deck")) && onSteamDeck())
                    m_style = "steamdeck";
                emit connectedChanged();
            }
            break;
        }
        case SDL_EVENT_GAMEPAD_REMOVED:
            if (SDL_Gamepad *pad = SDL_GetGamepadFromID(ev.gdevice.which))
                SDL_CloseGamepad(pad);
            m_pads.remove(ev.gdevice.which);
            m_count = qMax(0, m_count - 1);
            m_keys->releaseAll();
            m_axisKey.clear();
            emit connectedChanged();
            break;
        case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
            if (!accepts(ev.gbutton.which))
                break;
            if (const int key = keyForButton(ev.gbutton.button)) {
                m_keys->press(key, isRepeatable(key));
                emit m_keys->activity("gamepad");
            }
            break;
        case SDL_EVENT_GAMEPAD_BUTTON_UP:
            if (!accepts(ev.gbutton.which))
                break;
            if (const int key = keyForButton(ev.gbutton.button))
                m_keys->release(key);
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
            // Hysteresis: a held direction releases below a lower threshold.
            const int threshold = held ? kStickRelease : kStickThreshold;
            switch (ev.gaxis.axis) {
            case SDL_GAMEPAD_AXIS_LEFTX:
                setAxisKey(StickX, v < -threshold ? Qt::Key_Left : v > threshold ? Qt::Key_Right : 0);
                break;
            case SDL_GAMEPAD_AXIS_LEFTY:
                setAxisKey(StickY, v < -threshold ? Qt::Key_Up : v > threshold ? Qt::Key_Down : 0);
                break;
            case SDL_GAMEPAD_AXIS_LEFT_TRIGGER: setAxisKey(TriggerL, v > kTriggerThreshold ? Qt::Key_AudioRewind : 0); break;
            case SDL_GAMEPAD_AXIS_RIGHT_TRIGGER: setAxisKey(TriggerR, v > kTriggerThreshold ? Qt::Key_AudioForward : 0); break;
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
