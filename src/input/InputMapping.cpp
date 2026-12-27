#include "InputMapping.h"

#include <QByteArray>
#include <QtEnvironmentVariables>
#include <qnamespace.h>

namespace InputMapping {

int cecKey(int code)
{
    switch (code) {
    case 0x00: return Qt::Key_Return; // Select
    case 0x2B: return Qt::Key_Return; // Enter
    case 0x01: return Qt::Key_Up;
    case 0x02: return Qt::Key_Down;
    case 0x03: return Qt::Key_Left;
    case 0x04: return Qt::Key_Right;
    case 0x09:
    case 0x0A:
    case 0x0B:
    case 0x71: // Root / Setup / Contents menu, Blue
        return Qt::Key_Menu;
    case 0x0D: return Qt::Key_Escape; // Exit / Back
    case 0x35: return Qt::Key_Info; // Display information
    case 0x51:
    case 0x72: return Qt::Key_F1; // Subtitles, Red
    case 0x73: return Qt::Key_F2; // Green
    case 0x74: return Qt::Key_F3; // Yellow
    case 0x30: return Qt::Key_PageUp; // Channel up
    case 0x31: return Qt::Key_PageDown; // Channel down
    case 0x44:
    case 0x60: return Qt::Key_MediaPlay;
    case 0x46:
    case 0x61: return Qt::Key_MediaTogglePlayPause; // Pause, Pause-Play function
    case 0x45:
    case 0x64: return Qt::Key_MediaStop;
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

int stickKey(int value, int heldKey, int negKey, int posKey)
{
    const int threshold = heldKey ? kStickRelease : kStickThreshold;
    return value < -threshold ? negKey : value > threshold ? posKey : 0;
}

int triggerKey(int value, int key)
{
    return value > kTriggerThreshold ? key : 0;
}

bool steamNeedsX11()
{
    if (qEnvironmentVariableIsSet("GAMESCOPE_WAYLAND_DISPLAY"))
        return true;
    const QByteArray steamInput = qgetenv("SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD").toLower();
    return !steamInput.isEmpty() && steamInput != "0" && steamInput != "false" && !qEnvironmentVariableIsEmpty("DISPLAY");
}

} // namespace InputMapping
