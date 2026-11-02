#pragma once

// Copies Kinazala's library artwork (capsule, wide capsule, hero, logo) into
// Steam's grid folder for every Steam "non-Steam game" shortcut that runs it:
// the shortcut it was launched from (SteamGameId) and any listed in Steam's
// shortcuts.vdf (read on the first start of each installed build). Images
// already there (including ones the user set) are left alone. Steam shows new
// images after its library refreshes, at the latest after a restart.
namespace SteamArtwork {
void installForShortcut();
}
