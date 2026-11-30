# Steam Machine light bar as a movie progress bar

An idea under consideration, not built. Show the playing movie's progress on the light bar on the front of the
Steam Machine, behind its own setting (Settings → SteamOS integration → **Light bar progress**).

## The hardware

SteamOS's `leds-valve` kernel driver exposes the light bar as 17 RGB LEDs:
`/sys/class/leds/valve-leds0` … `valve-leds16`. Per LED:

| Attribute | What it does |
|---|---|
| `multi_intensity` | the colour, `"R G B"` (channel order given by `multi_index`) |
| `brightness`, `max_brightness` | LED class brightness (0–255) |
| `effect` | `manual` for static per-LED colours; also `normal`, `breath`, `patrol`, `rainbow`, `off` |
| `enabled`, `delay` | on/off, animation speed |
| `multi_intensity_startup`, `brightness_startup` | power-on look, stored in the light bar's **flash** (every write wears it) |

There's no official Valve API; every existing tool (LightBar, OpenRGB, steam-machine-ledctl) writes these files.

A progress bar: set every LED to `effect=manual`, light the first ⌈progress × 17⌉ in amber and the rest dim.
Update about every 30 s and on seek. Never touch the `_startup` attributes.

## Why the app can't do it alone

1. **The sandbox:** inside the Flatpak, `/sys` is mounted read-only (checked: `/sys/class` is `ro` in the app's
   mountinfo, with `devices=all` granted). No Flatpak permission makes it writable.
2. **Root only:** the driver lets only root write those files. LightBar installs a udev rule (one `sudo`) to
   open them up:

   ```
   ACTION=="add|change", SUBSYSTEM=="leds", KERNEL=="valve-leds*", RUN+="/usr/bin/chmod -f 0666 /sys%p/brightness /sys%p/multi_intensity /sys%p/effect /sys%p/enabled /sys%p/delay …"
   ```

## Ways to do it

- **A. Small host helper (recommended).** A one-time setup in Desktop Mode, with `sudo` (like LightBar's
  installer), adds the udev rule and a tiny user service outside the sandbox. The app sends it the progress over
  D-Bus; it writes the LEDs. When playback stops or the app closes, it restores what Steam was showing (read the
  state first, write it back afterwards).
- **B. Through OpenRGB.** OpenRGB has merged Steam Machine support (experimental build). With OpenRGB running as
  an SDK server (TCP, localhost:6742), the app can drive the LEDs over the network with no setup of ours, but the
  user must install and run OpenRGB experimental.
- **C. Run host commands from the app** (`flatpak-spawn --host`, talk to `org.freedesktop.Flatpak`). This
  escapes the sandbox entirely and still needs the udev rule. Avoid.

## Things to know

- **Steam** uses the bar itself as a download progress bar, so a download during a film would compete. During
  playback ours would win, re-applied every few seconds (LightBar does the same).
- **Other tools** (LightBar, OpenRGB, SteamLED) would also compete for the bar.
- **Testing** needs a real Steam Machine; the Deck has no light bar. Show the setting only when
  `/sys/class/leds/valve-leds0` exists.

## Sources

- [LightBar](https://github.com/Zinthin1994/LightBar): driver interface, udev rule, restoring Steam's state
- [steam-machine-ledctl](https://github.com/lfuelling/steam-machine-ledctl)
- [SteamLED Decky plugin](https://github.com/thesirms/SteamLED)
- [Steam Machine LED support merged into OpenRGB](https://r.nf/post/9841678)
- [Steam Machine light bar discussion](https://steamcommunity.com/app/4165910/discussions/0/573795849686059287/)
- [Linux LED class documentation](https://docs.kernel.org/leds/leds-class.html)
