# Security Policy

## Reporting a problem

Don't open a public issue. Use the repository's **Security** tab, **Report a vulnerability**. Only the latest release
gets fixes.

## What Vaata connects to

No account, no tracking, no server of our own.

| Address | When | What it gets |
|---|---|---|
| `api.themoviedb.org` | Matching titles, opening details, people or artwork | Your TMDB key, titles and years from file and folder names |
| `image.tmdb.org` | Downloading pictures | The picture's address |
| `api.opensubtitles.com` | Checking your key, finding subtitles | Your key, your account if you added one, the title, a fingerprint of the file |
| `www.youtube.com`, `player.vimeo.com` | Playing a trailer (through yt-dlp) | The trailer's ID |
| `figachit.github.io` | Looking for a new version at the start (a switch in Settings, About), allowing or installing updates | Nothing more |

Subtitles and trailers come from the addresses these services give. Each request shows your IP address.

**Key from your phone:** while the QR code is on screen, the app listens on your home network (TCP port 27480, or the
next free one). Only the random address in the code opens the page. It is not encrypted, so someone on your network
could read the key. Typing it in the app avoids that.

## What Vaata can touch

| Flatpak permission | Why |
|---|---|
| `--filesystem=home`, `--filesystem=/run/media`, `--filesystem=/media`, `--filesystem=/mnt` | Your library can be in any of these. Also Steam's artwork folder |
| `--filesystem=~/.var/app/org.kinazala.Kinazala:ro` | Moves the library over from the app's old name |
| `--device=all` | Controllers, TV remotes (HDMI-CEC), hardware video decoding |
| `--share=network` | The addresses above and the phone page |
| `--share=ipc`, `--socket=x11`, `--socket=wayland`, `--socket=pulseaudio` | The window and the sound |
| `--talk-name=org.freedesktop.ScreenSaver` | Keeps the screen on during a film |

- **Your media folders** change only when you delete a title with its files or save subtitles (never over a file).
- **Its own files** are in `~/.var/app/io.github.figachit.Vaata/`. Keys and the OpenSubtitles password are plain text
  there. Backups and problem reports leave them out.
- **Steam:** started from Steam, it adds artwork for its own shortcut in `userdata/<id>/config/grid`.
- **Logs** stay on the device. A problem report hides keys, web and e-mail addresses and file names, but read it before
  you share it.

## Files from others

- Films, subtitles and audio files can't send the app to a web address.
- mpv and FFmpeg decode films without a sandbox of their own. A flaw there could reach whatever the app can.
