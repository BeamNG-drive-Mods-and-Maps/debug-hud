#!/bin/sh
# Packs the mod into dist/debug_hud_fredjt.zip, ready for the game's "mods" folder.
cd "$(dirname "$0")" && mkdir -p dist && rm -f dist/debug_hud_fredjt.zip && cd mod && zip -q -r -X ../dist/debug_hud_fredjt.zip . && echo "dist/debug_hud_fredjt.zip"
