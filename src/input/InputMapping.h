#pragma once

// How controller and remote input becomes keys, kept apart from the devices
// so it can be tested without SDL or a CEC adapter.
namespace InputMapping {

// The Qt key for an HDMI-CEC "user control" code (HDMI-CEC 1.4, table 27);
// 0 for codes we don't use.
int cecKey(int code);

// The key a stick axis holds: negKey below -threshold, posKey above it, else
// none (0). A held direction lets go only at a smaller deflection, so a stick
// resting near the threshold doesn't flicker on and off.
int stickKey(int value, int heldKey, int negKey, int posKey);

// The key a trigger holds: key when pulled past the threshold, else 0.
int triggerKey(int value, int key);

constexpr int kStickThreshold = 16000;
constexpr int kStickRelease = 9000;
constexpr int kTriggerThreshold = 12000;

} // namespace InputMapping
