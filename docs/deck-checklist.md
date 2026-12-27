# Checks on a Steam Deck

What the automated tests can't see. Go through it before a stable release, with the Flatpak from `scripts/build.sh`. Note what
you skipped in the release pull request.

## Gaming Mode

- [ ] The app fills the screen, and text is sharp and not cut.
- [ ] The Deck's buttons, D-pad and stick work, and each press counts once.
- [ ] A Bluetooth or USB controller works beside the Deck's own, also when it is connected while the app is open.
- [ ] Holding a direction scrolls smoothly in a big library, also while covers load.
- [ ] The touchpad and the touchscreen work. An arrow press brings the focused cover back.
- [ ] Steam's keyboard (Steam + X) types into a text field once per press.
- [ ] After sleep and wake: the app answers, and a paused film goes on with picture and sound.
- [ ] Quit goes back to Steam.

## Desktop Mode

- [ ] **Started from Steam:** the Deck's controls and another controller work. The problem report says `desktop (xcb)`.
- [ ] Started from the application menu: it opens, and keyboard, mouse and touchpad work.

## Playback

Look in the problem report (Settings, About) for `video decoding`: `hardware` or `software`.

| Video | Decoding | Picture and sound | Jump, pause, go on |
|---|---|---|---|
| H.264 | | [ ] | [ ] |
| HEVC 8-bit | | [ ] | [ ] |
| HEVC 10-bit, HDR | | [ ] | [ ] |
| VP9 | | [ ] | [ ] |
| AV1 (software on the Deck) | | [ ] | [ ] |
| DVD or Blu-ray folder or image | | [ ] | [ ] |
| Film in two parts, over the join | | [ ] | [ ] |

- [ ] Change the audio track and the subtitles. Both are remembered next time.
- [ ] A trailer from YouTube and one from Vimeo play with sound.
- [ ] Stop halfway and start again: it goes on from the same place.

## Sleep

First set a short screen timeout in Steam's Settings, Power.

- [ ] A playing film keeps the screen on for at least two timeouts, on battery and plugged in.
- [ ] Paused, or back in the library, the screen dims and the Deck sleeps as usual.

## Drives and the TV

- [ ] Pull out the SD card or USB drive: its titles hide. Put it back: they return with their watch state.
- [ ] Dock and undock while the app is open: the picture fits each screen.
- [ ] On a TV with Game Resolution at Native, text and video are sharp.
- [ ] The TV remote works (HDMI-CEC), if the dock and the TV support it.

## Install

- [ ] A fresh install opens setup, and a key can be sent from a phone.
- [ ] An update over the last release keeps the library, watch history and settings.
