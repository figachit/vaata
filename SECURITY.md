# Security Policy

## Reporting a problem

Do not report security problems in public issues. Open the repository's
**Security** tab and choose **Report a vulnerability** to send a private report.

Only the latest release receives fixes.

## What Vaata connects to

There is no account, no tracking and no server of our own.

| Address | When | What it gets |
|---|---|---|
| `api.themoviedb.org` | Titles are matched, or their details, people or artwork are opened | Your TMDB key, and titles and years read from file and folder names |
| `image.tmdb.org` | Covers, backdrops and other pictures are downloaded | Nothing more than the picture's address |
| `api.opensubtitles.com` | You check your key, or search for or download subtitles | Your key, your account if you added one, the title, and a fingerprint of the file |
| `www.youtube.com`, `player.vimeo.com` | You play a trailer (through yt-dlp) | The trailer's ID |
| `figachit.github.io` | The app starts and looks for a new version (a switch in Settings, About), or you allow or install updates | Nothing more than the address |

Subtitles and trailers are then downloaded from the addresses these services give. Like any web request, each one shows
your IP address.

**Entering a key from your phone:** while the QR code is on screen, the app listens on your home network (TCP port 27480,
or another if it is taken). The address in the code is random and is needed to open the page. The page is not encrypted
(`http`), so someone already on your network could read the key as it is sent. Typing it in the app avoids that.

## What Vaata can touch

The Flatpak permissions, and why they are there:

| Permission | Why |
|---|---|
| `--filesystem=home`, `--filesystem=/run/media`, `--filesystem=/media`, `--filesystem=/mnt` | Your library can be in any of these. Also Steam's artwork folder (below) |
| `--filesystem=~/.var/app/org.kinazala.Kinazala:ro` | Moves the library over from the app's old name, read only |
| `--device=all` | Controllers, HDMI-CEC (TV remotes) and hardware video decoding |
| `--share=network` | The addresses above, and the phone page |
| `--share=ipc`, `--socket=x11`, `--socket=wayland`, `--socket=pulseaudio` | The window and the sound |
| `--talk-name=org.freedesktop.ScreenSaver` | Keeps the screen on while something plays |

**It changes your media folders only when you ask:** to delete a title with its files, or to save downloaded subtitles
beside a film (never over an existing file).

**Its own files** are in `~/.var/app/io.github.figachit.Vaata/`: settings, the library, pictures and logs. Keys and the
OpenSubtitles password are saved there as plain text. Backups and problem reports leave them out.

**Steam:** when started from Steam, it adds its artwork for its own shortcut in Steam's `userdata/<id>/config/grid`.

**Logs** stay on the device. A problem report hides keys, web addresses, e-mail addresses and the names of library files,
but read it before you share it.

## Files from others

Downloaded films and subtitles can be made to do harm.

- A film can't send the app to a web address. Only discs, films in several parts and trailers may open other files.
- Subtitle and audio files can't either: beside a disc or a film in several parts, each is checked before it is used.
- Films are decoded by mpv and FFmpeg inside the Flatpak, without a further sandbox. A flaw there could reach whatever the
  app can.
