# Checks on a Steam Deck

Before a stable release, with the Flatpak from `scripts/build.sh`. Note in the release pull request what you skipped.

## Gaming Mode

- [ ] The app fills the screen, and text is sharp and not cut.
- [ ] Buttons, D-pad and stick work, and each press counts once.
- [ ] A Bluetooth or USB controller works, also when connected while the app is open.
- [ ] Holding a direction scrolls smoothly in a big library while covers load.
- [ ] Touchpad and touchscreen work. An arrow press brings the focused cover back.
- [ ] Steam's keyboard (Steam + X) types once per press.
- [ ] After sleep, a paused film goes on with picture and sound.
- [ ] Quit goes back to Steam.

## Desktop Mode

- [ ] Started from Steam: the Deck's controls and another controller work. The problem report says `desktop (xcb)`.
- [ ] Started from the application menu: keyboard, mouse and touchpad work.

## Playback

For each: picture and sound, jump, pause and go on. The problem report says `video decoding`: `hardware` or `software`.

- [ ] H.264
- [ ] HEVC 8-bit
- [ ] HEVC 10-bit, HDR
- [ ] VP9
- [ ] AV1 (software on the Deck)
- [ ] DVD or Blu-ray, folder or image
- [ ] A film in two parts, over the join
- [ ] Audio track and subtitles are remembered next time.
- [ ] Trailers from YouTube and Vimeo play with sound.
- [ ] A film stopped halfway goes on from the same place.

## Sleep

With a short screen timeout in Steam's Settings, Power.

- [ ] A playing film keeps the screen on for two timeouts, on battery and plugged in.
- [ ] Paused, or in the library, the Deck sleeps as usual.

## Drives and the TV

- [ ] Pulling out a drive hides its titles. Back in, they return with their watch state.
- [ ] Docking and undocking while the app is open fits the picture to each screen.
- [ ] On a TV with Game Resolution at Native, text and video are sharp.
- [ ] The TV remote works (HDMI-CEC), if the dock and the TV support it.

## Install

- [ ] A fresh install opens setup, and a key can be sent from a phone.
- [ ] An update keeps the library, watch history and settings.
