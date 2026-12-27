#pragma once

namespace InputMapping {

int cecKey(int code);

// Lets go at a smaller deflection, so a stick near the threshold doesn't flicker.
int stickKey(int value, int heldKey, int negKey, int posKey);

int triggerKey(int value, int key);

// Steam follows the focus of X11 windows only. On a desktop it sends no controller input without it.
bool steamNeedsX11();

constexpr int kStickThreshold = 16000;
constexpr int kStickRelease = 9000;
constexpr int kTriggerThreshold = 12000;

} // namespace InputMapping
