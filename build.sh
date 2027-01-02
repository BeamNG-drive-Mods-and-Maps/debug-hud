#!/bin/sh
# Packs the mod into dist/debug_hud.zip, ready for the game's "mods" folder.
cd "$(dirname "$0")" && mkdir -p dist && rm -f dist/debug_hud.zip && cp LICENSE mod/mod_info/DEBUGHUD/LICENSE.txt && cd mod && zip -q -r -X ../dist/debug_hud.zip . && echo "dist/debug_hud.zip"
