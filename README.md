# Debug HUD for BeamNG.drive
Live graphs and numbers for what the car and the game are doing, in one HUD you can arrange yourself. It is made for test driving and mod testing, and works without any UI apps.

![The Driving layout](docs/driving.jpg)

Tested with BeamNG.drive 0.41 (Linux version).

## What it does
- **Everything the game's own freeroam HUD shows**, in the Driving layout: a large tachometer with speed, gear, fuel, coolant, boost and warning lights, the map, damage, ignition and drivetrain buttons, messages, tasks and key hints.
- **When to shift:** the red zone and the limiter come from the car itself. Shift lights fill up on the way there, and flash at the shift point. Electric cars show power and charging instead.
- **Graphs, lists, big numbers, dials, wheel tiles, tables**, a g-force plot, the engine's torque and power curve, acceleration and braking times, and game messages.
- **Any panel, any style:** every panel can show its values as a graph, list, big numbers, dials, tiles, table, or one value against another (right-click while arranging, then "Shows as"). Special looks, such as the tachometer or the map, are offered on the panels made for them.
- **Layouts:** Driving, Engine, Brakes and tires, Suspension, Drivetrain and Testing are included. Change them, or make your own.
- **Find a value:** pick from common values in plain names, or search everything readable in the vehicle's and the game's Lua. Anything you find can become a graph, number, or dial. The browser only reads.
- **AI driver:** start and stop the game's AI, and set everything the game's own AI app can (mode, speed, aggression, avoiding cars, debug drawing), so that it can drive while you watch the numbers.
- **Units** follow the game's options, and can be changed for each kind of value.
- **True coolant temperature:** shown apart from the dash gauge, which some cars fake on purpose.

It works on any vehicle. What a vehicle doesn't have shows as `--`.

## Install
1. Download `debug_hud.zip` from the [latest release](https://github.com/BeamNG-drive-Mods-and-Maps/debug-hud/releases/latest). Don't unpack it.
2. In the BeamNG launcher, choose **Manage User Folder** and open the folder. Put the zip into `mods`.
3. Start the game, or restart it if it was running. Once you are in a car, press **Ctrl+H** or click the small **Debug HUD** button at the top.

To update, replace the zip with the new one. If you have an unpacked copy in `mods/unpacked/debug_hud_fredjt`, delete that first, so the mod isn't there twice.

To try the newest code instead, download this repository and copy its `mod` folder to `mods/unpacked/debug_hud_fredjt`, or run `./build.sh` to make the zip.

To remove the mod, delete that folder or zip. Your layouts are in `settings/debughudfredjt` in the user folder.

## Keys
| Key | |
|---|---|
| Ctrl+H | Show or hide the HUD. The small **Debug HUD** button at the top does the same. |
| Ctrl+J | Arrange: drag a title to move a panel, drag an edge to resize it, right-click for its settings. Press again to lock. |

Both can be changed under **Options > Controls**, where you can also set a key for the next layout. Look for "Debug HUD".

## Good to know
- **Sliders:** drag them, or click one to type an exact number. Enter or a click elsewhere takes it, Esc keeps the old one.
- While the HUD is on, the game's own UI apps are hidden. They come back when you turn it off, and there is a setting to keep them.
- The HUD hides itself while one of the game's menus is open.
- Bars and dials end at the car's own limit where it has one. Otherwise they start from a usual range and grow to the next round number when a value passes the end, so nothing runs off. The small figures beside a name say how far its bar reaches.
- Drift, drag race and multiplayer scoreboards are not in this HUD. To see them, turn off "Hide the game's own UI apps" in its settings.
- If you have changed a layout, updates leave it alone. Press **Arrange**, then **Undo my changes to this layout** to get the new one.
- Graphs take one reading per frame, so shorter spikes can be missed.
- The game alone hardly warms tires. If a tire wear mod that works out tread heat is running (extension `progressiveTireWear`), its temperatures are shown instead.
- Panels snap to each other and to the edges of the screen, but don't dock into tabs.
- Not tested on Windows or in VR.

## How it is built
| File in `mod/lua` | What it does |
|---|---|
| `ge/extensions/debugHudFredjt.lua` | windows, layouts, settings |
| `ge/debugHudFredjt/data.lua` | values, their history, asking the vehicle |
| `ge/debugHudFredjt/catalog.lua` | names, units, usual ranges, warning limits |
| `ge/debugHudFredjt/panels.lua`, `view.lua` | what each kind of panel draws |
| `ge/debugHudFredjt/drive.lua` | instrument cluster, map, damage, buttons, messages |
| `ge/debugHudFredjt/browser.lua`, `presets.lua` | Find a value; the included layouts |
| `vehicle/extensions/debugHudFredjtProbe.lua` | runs in the vehicle, only while something is on show |
| `common/debugHudFredjtPaths.lua` | reads a value by its path, without calling or changing anything |

To add a plain-named value: one line in the probe (`C(...)` for the car, `W(...)` for each wheel) and one in `catalog.lua`.

Tests, which need LuaJIT but not the game: `luajit tests/test_offline.lua` and `luajit tests/test_panels.lua [width height]`.

### Traps in 0.41
- `ui_imgui.GetFont()` fails, and so does `AddPolyline`. Text goes through `SetWindowFontScale` and `AddText1`, curves through `PathLineTo`.
- An error in an extension's `onUpdate` stops all extensions after it, so everything runs protected here.
- `TextColored`, `TextWrapped` and `TextDisabled` read `%` as a code.
- The drawing library sees no keyboard during play. Keys are ordinary bindings in `settings/inputmaps/keyboard_*.json`; the game merges all files named like that.
- The game's screenshots leave these windows out.

## Author and contact
Trent Tanchin, beamng@tanchin.org

## License
MIT, see [LICENSE](LICENSE). This mod is not made or endorsed by BeamNG.
