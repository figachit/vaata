#pragma once

// When Kinazala is started from a Steam "non-Steam game" shortcut, Steam
// sets SteamGameId; its upper 32 bits are the shortcut's app id. We copy our
// library artwork (capsule, wide capsule, hero, logo) into Steam's grid
// folder for that id, so the shortcut looks right without setting each image
// by hand. Images the user already set are left alone. Steam shows them
// after its library refreshes (at the latest after a restart).
namespace SteamArtwork {
void installForShortcut();
}
