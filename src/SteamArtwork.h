#pragma once

// Copies Kinazala's artwork (capsule, wide capsule, hero, logo) into Steam's grid folder for every non-Steam shortcut that runs it. Existing images, including user-set ones, are kept. Steam shows new images after its library refreshes.
namespace SteamArtwork {
void installForShortcut();
}
