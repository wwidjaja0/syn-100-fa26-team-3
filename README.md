# Ouroboros' Cabin

A first-person point-and-click game set in a climate shelter cabin, drawn as low-res toon pixel art.
It's made with Godot 4.7. There are desktop builds for Windows, macOS and Linux (Ubuntu), plus a WebGL build that
runs in the browser (see "Play in the browser").

## Where to start

| You want to... | Read |
|---|---|
| Play it or run it from the editor | [Quick start](#quick-start) and [Controls](#controls) below |
| Every problem and its fix, printable (spoilers) | [`docs/FIX_GUIDE.pdf`](docs/FIX_GUIDE.pdf), built by `pipeline/docs/make_fix_guide.py` (needs reportlab) |
| A website background: the intro's places round the cabin | `pipeline/docs/make_collage.py` (needs Pillow) on the demo's `--plates` frames; see the script's top |
| Understand how the game code fits together | [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) |
| Add something: an interactable object, an item, a station, a prop, a close-up view | [`docs/HOW_TO.md`](docs/HOW_TO.md) |
| Make art, props or UI graphics | [`ASSET_GUIDE.md`](ASSET_GUIDE.md) (the look's rules and hard numbers) |
| Rebuild the room, props, map or UI art from source | [`docs/PIPELINE.md`](docs/PIPELINE.md) |
| Ship a build | [Exporting](#exporting) below |

Every script starts with a comment that says what it does and how it connects to the rest. When the docs and a
script's header disagree, the script is right, and the docs need fixing.

## Quick start

1. Install **Godot 4.7.2** (the standard build; you don't need .NET).
2. Open `project.godot` in it. The first import takes a minute.
3. Press **F5**.

You don't need Blender or Python unless you change the room, the props or the generated art
(see [`docs/PIPELINE.md`](docs/PIPELINE.md)). Their outputs (`assets/`, `ui/`) are committed.

## Controls

| Input | What it does |
|---|---|
| Title screen | Start Game, Settings and How to Play. Use the mouse, or Up / Down and Enter. |
| Mouse | Point. The cursor turns into a hand over anything you can click, and a label names it. |
| Left click | Use the UI if the cursor is on it; otherwise act on the object under the cursor. |
| Cursor at the left / right edge, or A / D, ← / → | Look around (pan the room). Taking the mouse right off the window's side pans at full speed. |
| Click an inventory slot | Hold that item on the cursor. Then click something in the room to use the item on it. |
| Drag from an inventory slot | The same in one move: let go over the target (a room object, a crafting slot, a radio slot). |
| Right click | Put the held item back. Otherwise step back one level (out of a map zoom, then out of the map or a close-up). |
| Esc | Put the held item back, then go straight back to the room. From the room, open the pause / settings menu. |
| J or L | Open or close the cabin log (everything heard or looked into so far). |
| PAUSE button (top right) | Open the pause / settings menu from any view. It also has Quit to Title (a new game; nothing is saved yet). |
| X (top right of a menu), or Esc | Close the menu: settings, pause, how to play. |
| Mouse wheel, - / =, the map's - / + buttons | Zoom the microfiche map. |
| Drag, or WASD / arrows | Pan the microfiche map while it's open. |
| F9 | The debug menu (see below). |

What's in the room so far:
- **Storm shutters:** open and close. Heat creeps in round the edges of the screen (a warm shimmer), more while
  they're open, and how much depends on the weather: hardly any in rain, most under wildfire smoke. Behind them, the view from the cabin's
  summit: the Oregon coast from Neahkahnie Mountain (real terrain, `make_window_view.py`), under changing weather
  (`scripts/room/weather.gd`): storm, rain, overcast, the coast's marine fog filling the valleys below, clear
  skies, and wildfire smoke. The weather is random: each holds a couple of minutes, then fades into another, and
  every new day starts on a new one. Day 1, the tutorial, starts in the storm and stays rainy (storm or rain).
  The window's light into the room follows it. F9's WORLD page steps through them or picks one.
- **The leak under the window:** the game starts in the storm with one sandbag thrown up on top of the pile, and
  the hole in the wall behind it open: water spills out over the bottom row and a puddle spreads across the floor
  (`scripts/room/leak.gd`). Once the cabin points it out, a red ! marks the sandbags; click them to drop the bag
  back in. You can't end the day until you do.
- **UV purifier:** under the window's left end, fed by a rain catcher hung on the sill: with the shutters open the
  storm blows in across the sill and runs off into it. It runs while they're open and it's raining (its UV window
  glows), filtering the rain (sediment, carbon, UV-C) into a jerrycan beside it (`scripts/room/water_filter.gd`).
  Click the full jerrycan to take PURE WATER.
- **Reef salt:** an open sack right of the supply cabinet; click it for a scoop of REEF SALT (one scoop out at a time;
  use the scoop on the sack to put it back). It cakes in damp, warm
  air (`scripts/room/salt_bag.gd`); the gauges above the workbench show the cabin's humidity and temperature
  (`scripts/room/cabin_climate.gd`, hover them for the numbers). Caked salt still works but dissolves slowly.
- **The reef's water** (`scripts/tank/tank_water.gd`): it evaporates, faster when warm and dry, so the level drops
  and the salinity climbs, and the pH and oxygen drift back toward where the cabin's air holds them. In the tank's
  slots, PURE WATER tops the level back up (what doesn't fit stays in the jerrycan; a full tank hands
  it back); SALTWATER (pure water + reef salt on the workbench) is a water change
  that brings the pH and oxygen up, for a while. A warmer cabin (shutters open in hot weather) warms the tank.
- **Day and temperature** (top left): the day, and the temperature outside with the weather (orange when it's
  hotter outside than the tank, so an open window will warm it).
- **Hanging lamp:** its pull chain is lights out: the room goes dark, the next day's card shows, and the morning
  comes back (`scripts/room/pendant.gd`, `GameState.advance_day()`). What a new day brings is still to come.
- **Supply cabinet:** click it for a close-up of its shelves, doors open (`scripts/views/cabinet_view.gd`,
  `scripts/room/supplies.gd`): an AIR PUMP, SEA LETTUCE, two ICE PACKS and two PLASTIC BOTTLES, with how many are left.
  Click one to take it; click its shelf holding it (or use it on the cabinet) to put it back.
- **The reef's heat and oxygen** (`scripts/tank/reef_fixes.gd`): each has a quick fix that works in this tank only
  and fails, and a fix at the source that lasts and carries over to the ocean.
  - Heat: the PRESSURE LANTERN on the crates by the tank burns hot and bright all day (about 700 W in a sealed
    cabin). Look at it, then click again to put it out for good: the cabin settles 3 C cooler and the tank follows
    (the source fix: stop burning fuel). Quick fix: ICE PACK + PLASTIC BOTTLE = ICE BOTTLE in a tank slot cools the
    water 1.5 C as it melts, over a third of a day.
  - Oxygen: the AUTO-FEEDER on the tank's hood feeds four times a day; the leftovers rot on the sand and use up
    the oxygen. Look at it, then click again to turn it down to once a day: the rot clears over a day or two and
    the oxygen climbs back (the source fix, like cutting fertilizer runoff). Quick fix: AIR PUMP + AIRLINE TUBE
    (coiled on the tank stand's door) = AERATOR, + the SPARE BATTERY from the charging dock = BATTERY
    AERATOR in a tank slot: bubbles, and oxygen, until the battery runs flat after about a day.
  - The kelp is a cold-water seaweed dying in the heat and rotting. SEA LETTUCE in a tank slot replaces it: it
    lifts the pH and takes up some of the rot while it grows, then falls apart two days later (a local fix).
- **Reporting fixes** (`scripts/radio/fix_reports.gd`): once the radio works, a red ! marks it after each fix;
  click it to tell the other cabins. Quick fixes get a reply the next morning saying why they won't scale; source
  fixes get silence the next day and good news the day after.
- **PA speaker, battery:** click to pick them up into the inventory (the speaker
  gets a line of thought first, then goes into the inventory once it closes). The battery is one of two lead-acid
  batteries standing in a charging dock on a crate, left of the power station (the other is the spare, for the
  aerator): the dock's light blinks green while they charge and stays green once they're full. The ham radio has a red light: dark while it's broken, red once it
  has power, blinking while a call waits.
- **Workbench:** the first time you pick up something that goes into a recipe, the player says the workbench could
  make something of it and the view pans over to it. The crafting view, looking straight down on the cutting mat. Crafting is one plus one: put two
  things in the two slots (hold one and click a slot, or drag it); click a slot again to take it back. When the two
  make something, it appears in the big slot right of the mat; click it to make it. PURE WATER + REEF SALT make
  SALTWATER; AIR PUMP + AIRLINE TUBE make an AERATOR, and that + a BATTERY a BATTERY AERATOR; ICE PACK + PLASTIC
  BOTTLE make an ICE BOTTLE. Made with caked salt, the saltwater sits in the inventory with a progress bar until it has dissolved
  (`RECIPES` in `scripts/crafting/crafting.gd`).
- **Ham radio:** while it's broken, clicking it opens a close-up of the rig. The player's thoughts on it play and the
  close-up shows two square slots, SPEAKER (over the empty speaker hole) and BATTERY (over the power supply). Drag
  the PA speaker and the battery into them (or hold one and click its slot); click a filled slot to take the part
  back. Filling both fixes the radio. Using either part on the radio in the room opens the close-up. Once it's fixed,
  a click answers an incoming call if the radio is showing a red !, otherwise it opens the cabin log. J or L opens
  that log any time. The log keeps every monologue and radio call.
- **Reef tank** (far left; the cabin was extended for it): a small reef gone bone white from heat stress, a few fish,
  and a dead chiller. Clicking it (or the gauge board above it) opens a close-up: the tank on the left, and a panel
  with its live readings (water temperature, pH, dissolved oxygen, each with its safe band, all out of range) and three
  item slots that take anything for now. The first visit plays the player's thoughts on what's happening to the
  ocean. The tank is `scenes/fish_tank.tscn` (`scripts/room/fish_tank.gd`, `scripts/views/tank_view.gd`, `scripts/tank/tank_panel.gd`).
  The fish suffer in the hot, oxygen-poor water: left alone they get stressed, then sick, then die one by one, all
  of them within 3 days. Fixing the heat and the oxygen brings them back (`scripts/tank/fish_health.gd`); the
  panel's title row says how they are.
- **Microfiche map** (on the wall, left of the bench; it idles on a turning globe): a world map that starts blank
  except around the shelter (the Pacific Northwest). The other cabins are marked in grey; a station that calls you
  over the radio (San Diego, London) gets a red blip and its area printed in, and the map centres on it next time;
  hover a mark to read that station's problems. Zoom goes 1/4, 1/2, full scale, then 4x, which is a printed area's
  detail map (more towns, every river, named peaks). Clicking a printed area jumps straight to its detail map.

**The opening.** Start Game first plays a short 3D sequence of the world outside while the opening monologue runs:
a living ocean and reef, a smoking harbour city, the reef bleaching, the city drowning in a storm under Project
Rebirth's ouroboros, the cabins on the peaks, the radio network round the globe, and this cabin on its summit
until dawn. Esc skips it. Then the cabin, where the player's first thoughts pan the view to the cabinets
(`scripts/intro/intro.gd`, `intro_world.gd`).

**Menus.** The title screen, the pause / settings menu and the how-to-play page share one look
(`scripts/ui/menu_draw.gd`, `scripts/ui/how_to_play.gd`). Starting a game opens how to play first; the pause
menu can open it again. UI sounds (menus, inventory, map, BACK) are synthesised in `scripts/ui/ui_sounds.gd`.

**Sound and music.** The room sounds like what's going on in it: rain on the roof and window, muffled with the
shutters shut, wind and thunder in the storm, water running in through the leak, the purifier's hum and drips into
the jerrycan, the tank's pump and the aerator's bubbles, the lantern's hiss until it's put out, and the radio's
squelch and hiss when a call comes in. Each sound pans and swells with where its object is on screen. The music is
a title theme, two quiet pieces in the cabin with gaps between, and a figure for lights out and the morning. On the radio, the other stations
talk in made-up babble with their own voices: London deep and measured, San Diego high-pitched surfer uptalk
(`voice` in `data/dialogue.json`'s characters; `--demo <dir> --voices` renders a sample of each). All of
it is synthesized by `pipeline/audio/make_audio.py` into `audio/` (`scripts/audio/soundscape.gd`, `music.gd`); the
settings' Music and SFX sliders set their volumes.
Fullscreen can't switch while the game runs embedded in the editor's Game tab; turn off "Embed Game on Next Play"
there, or run an exported build.

**Debug menu (F9).** Seven pages; LEFT / RIGHT (or A / D, Tab) or a click on a tab changes page, and a line runs
on its key (1-9, 0, then Q W E R T Y U I O P) or a click. The right-hand column shows the game's state live: frame
rate and time speed, the day and weather, the cabin, the tank's readings and fixes, the fish, the radio, the items.

| Page | What it does |
|---|---|
| STORY | replay or skip the intro, open/plug the leak, fix/break the radio, finish the tutorial, next day (instant or lights out), time speed x1/x4/x16, auto monologues on/off, forget seen dialogue, new game |
| RADIO | contact the next or every station, reveal/reset the map, San Diego's or London's call now, random chatter, answer the waiting call, report fixes, bring due answers in now, open the map or the log |
| REEF | each fix on and off (lantern, feeder, aerator, ice, sea lettuce), undo every fix, water all safe or as at the start, water change, top-off, nudge temperature, oxygen, pH and level |
| FISH | healthy, stressed or sick; a day at the worst water; kill one or all; revive; freeze their clock |
| ITEMS | give all or any one item, clear the bar, fill the jerrycan, restock the cabinet, cake/loosen the salt, charge the batteries |
| WORLD | next weather or any weather, a lightning strike, shutters, cabinet, jump the camera to the tank, bench or speaker corner |
| SOUND | play any dialogue or radio call, music track, sound effect, or a station's voice |

Set `ENABLED` in `scripts/dev/debug_menu.gd` to `false` for a release.

## Repository map

```
project.godot, export_presets.cfg   the Godot project (it lives at the repo root)
scenes/
  main.tscn                         the game's only scene: viewports, camera, lights, UI layer
  prototypes/                       an early Control-based inventory bar, not used by the game
scripts/
  main.gd                           the root node: builds the parts below, runs them each frame, routes input
  game_state.gd                     autoload GameState: day, story flags, radio stations reached, map reveals
  room/                             the 3D room: materials, hover picking, interactions, shutters, cabinet,
                                    ambience, weather, the leak, the UV purifier, the salt, the cabin's
                                    air and its gauges, the hanging lamp,
                                    camera, post-processing
  views/                            close-up camera views: the crafting table and the ham radio
  crafting/                         the crafting rules: one plus one, the recipes, making things
  radio/                            fixing the radio: the close-up's speaker and battery slots
  tank/                             the reef tank close-up's panel (live readings, item slots) and what the
                                    tank's water: warming, evaporation, top-offs and water changes
  ui/                               the pixel UI: overlay, inventory bar, drawing helpers
    microfiche/                     the microfiche map panel and its sheets/zoom maths
  inventory/                        autoload InventoryManager and the ItemData / InventoryData resources
  dev/                              the F9 debug menu and the scripted screenshot demo
shaders/
  toon.gdshader                     every 3D surface, plus the object-id mask pass
  post.gdshader                     toon banding, dither, 42-colour palette, hover outline, heat
items/                              one ItemData .tres per item (speaker, battery, pure_water, salt,
                                    saltwater, the reef fixes and their parts)
data/stations.json                  radio stations and the map areas printed at the start (placeholders)
assets/                             shelter.glb (the room), scene_meta.json, palette.json   [generated]
ui/                                 font, cursors, item icons, microfiche sheets            [generated]
pipeline/                           sources and build scripts for everything marked [generated]
  props/                            procedural low-poly props (Python + trimesh)
  scene/                            Blender scene builders, the pixel UI kit, map and mat generators
  godot/                            exporters from Blender/Python into this Godot project
docs/                               architecture, pipeline and how-to guides
.github/workflows/build.yml         CI: exports all platforms; deploys the web build to GitHub Pages
```

`pipeline/` has a `.gdignore`, so Godot never imports it. Don't hand-edit files marked [generated]. Change the
source in `pipeline/` and re-run it ([`docs/PIPELINE.md`](docs/PIPELINE.md)).

## Renderers

| Platform | Renderer | Setting |
|---|---|---|
| Windows | Forward+ on Vulkan | `rendering_device/driver.windows` |
| macOS | Forward+ on Metal | `rendering_device/driver.macos` |
| Linux | Forward+ on Vulkan | Godot default |
| Web | Compatibility (WebGL 2) | `renderer/rendering_method.web`; browsers only support Compatibility |
| Fallback | Compatibility (OpenGL) | Used automatically when a machine can't run Vulkan or Metal |

On Macs that can't use Metal, Godot tries Vulkan (MoltenVK) first, then OpenGL.

Compatibility handles colour differently from Forward+. The shaders compensate, switched by `compat` in
`scripts/main.gd`, so the web build and the fallback look the same as desktop. Read "Rendering rules" in
[`ASSET_GUIDE.md`](ASSET_GUIDE.md) before touching shaders or lights.

## Checking a change

The game has a scripted walkthrough (`scripts/dev/demo.gd`). It clicks through the room and saves 480x270
screenshots, so you can compare them before and after a change:

```sh
godot --path . -- --demo screens                              # walkthrough -> screens/*.png
godot --path . -- --demo screens --raw                        # one unprocessed lit frame + the object-id mask
godot --path . -- --demo screens --intro                      # the opening: two shots of each beat
godot --path . --rendering-driver opengl3 -- --demo screens   # the same through Compatibility (as on the web)
```

`screens/` is git-ignored.

## Exporting

Use Project > Export, or the command line. You need the Godot 4.7.2 export templates
(Editor > Manage Export Templates).

```sh
godot --headless --path . --export-release "Windows Desktop" build/windows/OuroborosCabin.exe
godot --headless --path . --export-release "macOS" build/macos/OuroborosCabin.zip
godot --headless --path . --export-release "Linux" build/linux/OuroborosCabin.x86_64
godot --headless --path . --export-release "Web" build/web/index.html
```

- **Windows:** one `.exe` with the game data embedded.
- **macOS:** a zipped universal `.app` (Intel and Apple Silicon). It's ad-hoc signed and **not notarized**, so
  macOS warns that "Apple cannot check it for malicious software". To open it the first time, run
  `xattr -cr "Ouroboros' Cabin.app"` in Terminal, or click Open Anyway in System Settings > Privacy & Security.
  Control-click > Open also works on macOS 14 and earlier, but not on 15.
  `application/bundle_identifier` in `export_presets.cfg` is a placeholder.
- **Linux:** one x86_64 executable with the game data embedded, built for Ubuntu (any distro from the last
  few years works). Run it with `chmod +x OuroborosCabin.x86_64 && ./OuroborosCabin.x86_64`. It needs Vulkan
  drivers (Mesa, or NVIDIA's own driver). On Wayland desktops such as Ubuntu's, it runs through XWayland.
- **Web:** `build/web/` (~40 MB, WebGL 2, single-threaded, so the server needs no special headers). Serve it over
  http, for example with `python3 -m http.server` in `build/web`; opening `index.html` as a file won't work. Zipped,
  it's an HTML5 upload for itch.io.

### CI builds

`.github/workflows/build.yml` runs on every push to any branch. It exports all four platforms with Godot
4.7.2, and you can download them from the run's page under **Artifacts**
(`OuroborosCabin-windows`, `-macos`, `-linux-x86_64`, `-web`). Pushing a tag such as `v0.1` also attaches them to a
GitHub release. When the team moves to a new Godot version, change `GODOT_VERSION` in the workflow.

### Play in the browser (GitHub Pages)

The workflow can publish the web build to **https://wwidjaja0.github.io/syn-100-fa26-team-3/**.
- Pushes to `main` deploy automatically.
- To put **any branch** online, go to Actions > Build > **Run workflow**, pick the branch, and leave "Deploy the web
  build to GitHub Pages" ticked. From a terminal: `gh workflow run build.yml --ref <branch>`. The site always shows
  the last build deployed.

One-time setup by a repo admin: Settings > Pages > Source: **GitHub Actions**. Then, under Settings > Environments >
`github-pages` > Deployment branches, allow the branches you want to deploy from. By default only `main` may deploy.

## Troubleshooting

- **Errors about missing scripts or old paths (e.g. `res://InventoryManager.gd`) after pulling.** Godot's cache
  in `.godot/` is out of date. Close the editor, delete the `.godot/` folder and reopen the project. It's git-ignored
  and rebuilt on import.
- **The room is missing or pink.** `assets/shelter.glb` didn't import. Check the Output panel, then try
  Project > Reload Current Project.
- **Hovering highlights the wrong object.** The object-group ids are out of step. See "Object groups and the mask" in
  [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).
- **Godot rewrote `project.godot` and stripped settings.** Opening the project in a different Godot version can do
  this. Use 4.7.2 and revert the file.
- **`generate_assets.py` output won't import into Blender.** Check you're on trimesh 4.5.3
  (`pip install -r pipeline/props/requirements.txt`).
