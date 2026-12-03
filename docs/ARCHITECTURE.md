# How the game works

This is a map of the game code: what runs where, in what order, and how the pieces talk to each other. For the
assets and how they're built, see [`PIPELINE.md`](PIPELINE.md). For step-by-step recipes, see
[`HOW_TO.md`](HOW_TO.md).

## The big picture

The whole game is one scene, `scenes/main.tscn`. A pre-built 3D room (`assets/shelter.glb`, exported from Blender)
is rendered twice each frame at 480x270:

1. **WorldVP** renders what you see, with the toon shader on every surface.
2. **MaskVP** renders the same room from the same camera, but each object is painted with a flat id colour for its
   *object group*. That's how the game knows what's under the cursor.

A full-screen `TextureRect` (**Screen**) runs the post shader over WorldVP's image. It adds banding, heat shimmer,
dither, the palette snap and the white hover outline (read from MaskVP). On top of that, a `Control` (**UI/Overlay**)
draws the pixel UI: labels, the inventory bar, the microfiche panel, the cursor. The project's window stretch
settings upscale the 480x270 canvas by a whole number with nearest-neighbour, so pixels stay square.

```
Main (Node, scripts/main.gd)
├── WorldVP (SubViewport 480x270)        the room as seen
│   ├── Room                             assets/shelter.glb (every interactable under a grp_<name> node)
│   ├── Camera                           orthographic, pans left/right (room_camera.gd moves it)
│   ├── WorldEnvironment
│   └── Lights/                          pendant_key (the only shadowed light), lantern_glow, cabinet_interior, ...
├── MaskVP (SubViewport 480x270)         the same room, as flat object-id colours
│   └── MaskCam                          follows Camera exactly; sees render layer 20 (the mask pass)
├── Screen (TextureRect)                 WorldVP's image through shaders/post.gdshader
├── UI (CanvasLayer)
│   └── Overlay (Control, scripts/ui/overlay.gd)   the pixel UI, drawn last
└── (added at run time by main.gd) Interactions, ObjectPicker, RoomMaterials, Shutters, Cabinet,
    Ambience, CraftingView, RadioView, RoomCamera, PostProcess, DebugMenu, Demo
```

WorldVP and MaskVP share the scene's `World3D`, because neither sets a `world_3d` of its own. So one room instance
serves both.

## The scripts

`scripts/main.gd` is the coordinator. It holds almost no logic: it creates each part, calls the parts in a fixed
order every frame, and routes input. Each part is one file with one job.

| Script | Job | Main entry points |
|---|---|---|
| `main.gd` | Builds the parts, runs the frame, routes input | `click()`, `back(full)`, `active_view()`, `clock`, `cursor` |
| `game_state.gd` | **Autoload `GameState`.** Day, story flags, stations reached, revealed map areas | `set_flag`, `flag`, `advance_day()`, `contact_station(id)`, `reveal(lat, lon, deg)`, signals `changed`, `station_contacted` |
| `inventory/inventory_manager.gd` | **Autoload `InventoryManager`.** What the player carries (max 5) | `get_item(id)`, `add_item`, `remove_item`, `has_item`, signal `inventory_updated` |
| `inventory/item_data.gd` | `ItemData` resource: `id`, `name`, `icon` | one `.tres` per item in `items/` |
| `inventory/inventory_data.gd` | `InventoryData` resource: the list of carried items | |
| `room/interactions.gd` | **The game rules:** hover labels and what clicking each object does | `LABELS`, `click(group)`, `use_item(item, group)`, `pick_up(group, item_id, hide)`, `say(id)`, `then_after_dialogue(action)` |
| `room/fish_tank.gd` | Wires up `scenes/fish_tank.tscn` (the reef tank and gauge board) and animates the fish, bubbles, kelp and needles. The cabin's widened left end is `scenes/room_left.tscn` | `build(main, room, meta, lights)`, `update()`, `EXTRA` |
| `room/object_picker.gd` | Reads the mask render: which group is under the cursor | `hover`, `group_at(p)`, `group_of(node)`, `screen_point(group)` |
| `room/room_materials.gd` | Replaces the room's imported materials with the toon shader | `set_param(material, param, value)` |
| `room/shutters.gd` | Storm shutters swing open/shut; how much heat gets in rises and falls | `toggle()`, `is_open`, `heat` |
| `room/cabinet.gd` | Supply cabinet doors and the light inside | `toggle()` |
| `room/supplies.gd` | What's on the supply cabinet's shelves (`main.supplies`): a slot per supply with its stock, take one or put it back | `ORDER`, `stock`, `showing()`, `slot_rect(i)`, `click(p, held)`, `put_back(item)`, `stocks(id)` |
| `room/weather.gd` | The weather outside the window: presets (storm, rain, overcast, marine fog, clear, wildfire smoke) picked at random and cross-faded, a new one each day, day 1 (the tutorial) rainy only; lightning, and the window lights' colour to match; the outside temperature and the rain | `set_weather(name)`, `pick(name)`, `choices()`, `after(name)`, `temperature()`, `rain()`, `heat(open)`, `update(delta, clock)` |
| `room/leak.gd` | The hole under the window: the sandbag that belongs in it (starts thrown up on the pile), the stream and the puddle while it's open | `state()` ("open", "bag", "filter"), `leaking()`, `plug()`, `make_way()`, `level` |
| `room/water_filter.gd` | The UV purifier under the window and the rain catcher on the sill that feeds it: runs while the shutters are open and it rains, fills the jerrycan, taken as PURE WATER | `blocked()`, `running()`, `fill`, `click()`, `click_jug()`, `return_jug()` |
| `room/cabin_climate.gd` | The cabin's temperature and humidity (toward the outside air with the shutters open, back to its own shut), and the gauges above the workbench that show them | `temp`, `humid`, `label()`, `update(delta)` |
| `room/salt_bag.gd` | The open sack of reef salt mix: caking with humidity and warmth, a scoop of REEF SALT per click (carrying its `cake`), one scoop out at a time, put back by using it on the sack | `cake`, `rate()`, `label()`, `scooped()`, `click()`, `put_back()` |
| `room/pendant.gd` | The hanging lamp's pull chain: lights out, a fade, `GameState.advance_day()`, the morning; not while the hole leaks | `pull()`, `busy()`, `blackout()`, `card()` |
| `room/ambience.gd` | Things that move on their own: storm sky, PA status light, lantern, the battery dock's green light (blinks while charging, solid when full, flag `battery_charged`) and the radio's red one | |
| `room/room_camera.gd` | Edge panning, pixel snapping, blending into close-up views; pans to the object a monologue line is about (`"look"` in `data/dialogue.json`) | `x`, `push`, `cam_px` |
| `room/post_process.gd` | Hooks the renders and palette into `post.gdshader`; updates its uniforms | |
| `room/ease.gd` | Easing curves (`smooth`, `out_back`) | static functions |
| `views/close_view.gd` | Base class for close-ups: camera eases from the room to a fixed pose and back | `enter(now)`, `exit(now)`, `settled()`, `active()`, signals `entered`, `exited` |
| `views/crafting_view.gd` | Close-up straight down onto the cutting mat (the backdrop for the crafting slots) | `mat_px`, signal `clicked(p, held)` |
| `views/radio_view.gd` | Close-up of the ham radio's front panel | signal `clicked`, `screen_point(world)` |
| `views/cabinet_view.gd` | Close-up of the supply cabinet, framed from its group's bounds; opens the doors on the way in, shuts them on the way out | `bounds`, `screen_point(world)` |
| `crafting/crafting.gd` | **The crafting rules** (`main.workbench`): one plus one in two slots, `RECIPES`, making the result, results that need time (caked salt dissolving) | `SLOTS`, `slots`, `slot_at(p)`, `result()`, `ready_frames(out)`, `craft(from)`, signals `changed`, `crafted` |
| `views/tank_view.gd` | Close-up of the reef tank, framed left of centre to leave room for its panel; first visit plays `interactions.inspect_tank()` | signal `clicked` |
| `tank/tank_panel.gd` | The tank close-up's panel (`main.tank_panel`): live readings with safe bands, and item slots that take anything | `readings`, `live_value(i)`, `contents`, `click(p, held)`, `slot_rect(i)`, signal `changed` |
| `tank/tank_water.gd` | The saltwater reef's water: it settles toward the cabin's temperature (plus its lamp), and toward `reef_fixes.oxygen_goal()` for oxygen; evaporation drops the level, raises the salinity and lets pH and oxygen drift back; PURE WATER in a slot tops it off, SALTWATER does a water change; either sends the jerrycan back (with what didn't fit); a full tank hands the pure water back | `litres()`, `top_off()`, `water_change()`, `update(delta)` |
| `tank/fish_health.gd` | The tank's fish (`main.fish_health`): hot or oxygen-poor water wears them down over `DAYS` (3) game days until they die one by one; fixing both brings them back. Drives `fish_tank.fish_state` and the tank panel's FISH line | `health`, `dead`, `state()`, `label()`, `severity()`, `update(delta)` |
| `tank/reef_fixes.gd` | The reef's heat and oxygen: the lantern's heat, the feeder's rotting load (`nutrients`), and the fixes (lantern out, feeder down, battery aerator, ice bottle, sea lettuce for the dying kelp); where the water's oxygen and pH are heading | `oxygen_goal(t)`, `exchange()`, `ph_shift()`, `lantern_heat()`, `take_ice_cooling()`, `install(id)`, `click_lantern()`, `click_feeder()` |
| `radio/fix_reports.gd` | Each fix made, reported over the radio, and the other cabins' answers on later mornings (quick fixes: told off the next day; source fixes: good news the day after next); a quick fix's failure monologue | `record(fix)`, `failed(fix)`, `unreported()`, `report()` |
| `radio/radio_repair.gd` | The radio close-up's slots for its missing parts (`main.radio_repair`); filling them all sets `radio_fixed` | `SLOTS`, `filled`, `showing()`, `slot_rect(id)`, `click(p, held)`, signal `changed` |
| `intro/intro.gd` | The opening (`main.intro`): a timeline of 3D shots of the world outside while "intro_story" plays a line per beat (some beats silent); takes over both cameras, the light and the sound, then hands over to the cabin | `start()`, `skip()`, `playing`, `fade`, `BEATS`, `update(delta)` |
| `intro/intro_world.gd` | The opening's 3D scenes, built from primitives under the room so they get the toon look: ocean, reef (bleaches), harbour city (drowns), the Project Rebirth ouroboros, cabins on the peaks, the globe with its radio links, this cabin's summit (dawns) | `scenes`, `at(scene, local)`, `bleach(k)`, `drown(k)`, `dawn(k)`, `strike()` |
| `audio/soundscape.gd` | The room's sounds (`main.sounds`): loops that follow the game (rain and wind at the window, muffled with the shutters shut; the leak; the purifier; the tank's pump and the aerator's bubbles; the lantern's hiss; the radio's hiss under a transmission), panned and levelled by where their object is on screen; one-shots for what the player does; thunder after lightning | `play(name, at_group, pitch, gain)`, `levels`, `update(delta)` |
| `audio/music.gd` | The music (`main.music`): the title theme, then the cabin's two pieces with quiet gaps between, a night figure at lights out and a morning one; dips under dialogue | `title()`, `start_game()`, `night()`, `morning()`, `playing` |
| `ui/ui_sounds.gd` | **Autoload `UiSounds`.** Menu and inventory blips, synthesized at start-up; the radio's squelch; the characters' voices (the stations talk in formant-synthesized babble through a radio band: London low, measured and clean, San Diego high and bright with a surfer's uptalk; the player keeps the typewriter clicks) | `play(name)`, `add_voice(id, v)`, `speak(id)` |
| `ui/overlay.gd` | Draws all UI; gets every click first; owns the open panel | `panel`, `open_panel`, `close_panel`, `handle_click`, `over_ui` |
| `ui/inventory_bar.gd` | The slots along the bottom, the held item, items flying in, dragging | `held`, `fly`, `has_room`, `click`, `drag_released(p)` |
| `ui/dialogue_box.gd` | The bottom dialogue box: speaker portraits (you left, the other speaker right), typewriter text, voice blips, random radio chatter. Text, characters and voices are in `data/dialogue.json`. A radio entry's `station` marks it on the map | `start(id)`, `start_entry(entry)`, `entry(id)`, `speaking()`, `skip_or_advance`, `close`, `is_active`, `line_typed()`, `look_target()` |
| `ui/portraits.gd` | Placeholder pixel-map portraits (idle / talking / blinking / dimmed), or a character's PNG strip | `build(id, image_path, palette)` |
| `ui/pixel_draw.gd` | Drawing helpers: pixel text, frames, rings, palette colours | static functions, `W`, `H`, `INK`, `WHITE` |
| `ui/microfiche/microfiche_panel.gd` | The map panel: layout, mouse, marks, station cards | `update`, `press`, `release`, `wheel`, `draw` |
| `ui/microfiche/microfiche_map.gd` | The map sheets, zoom levels and lat/lon maths (no drawing) | `zoom_by`, `center_on`, `sheet_latlon`, `area_at_latlon` |
| `dev/debug_menu.gd` | The F9 menu: seven pages of commands and a live readout | `_page_commands()`, `_readout()`, `ENABLED` |
| `dev/demo.gd` | Scripted walkthrough that saves screenshots (`--demo`) | `STEPS` |

Parts reach each other through `main`: each one gets `main` in its `setup()` and reads, for example,
`_main.shutters.is_open` or `_main.ui.inventory.held`. Only `main.gd` creates parts.

## One frame

`main.gd`'s `_process` runs the same order every frame:

1. **Clock.** `clock += delta * 24`. Time is counted in frames of a 24 fps clock (the frame rate of the
   story video the game came from), so durations like `SWING_FRAMES := 48` mean "2 seconds".
2. **Cursor.** Read the mouse in 480x270 canvas pixels (`cursor`) and note if it has gone past an edge (`beyond`).
3. **Camera** (`room_camera.update`). Pan from the cursor or keys (or toward the object the monologue's line is
   about), update each close-up view's ease, then place Camera and MaskCam: the room pose, a close-up pose, or a
   blend between them. While the opening plays, `intro.update` then moves both cameras out to its scenes.
4. **Microfiche** (`ui.microfiche.update`), only while the map is open: drag and key panning.
5. **Shutters, cabinet.** Advance the door swings and the heat.
6. **Picker** (`picker.update`). Read the mask pixel under the cursor, unless a panel, a close-up or the UI has
   the cursor. The result is `picker.hover`, a group name or `""`.
7. **Ambience.** Storm sky, lights breathing. Then the simulations (leak, purifier, reef, climate, salt, tank
   water, fish, radio reports), which wait while the opening plays.
8. **Post** (`post.update`). Push the clock, pan, hover id, heat and fades into the post shader.
9. **UI.** `ui.queue_redraw()`, so `overlay.gd` redraws everything on top.

## Input

All input lands in `main.gd`'s `_unhandled_input`. While the opening plays it only takes a click, Space or Enter
(the next line) and Esc (skip to the cabin). Otherwise:

- **Left click** → `main.click()`, which offers it to each layer in turn and stops at the first that takes it:
  1. `ui.handle_click(cursor)`: the F9 menu, the microfiche panel, the BACK button, the inventory slots;
  2. the active close-up view's `click(cursor, held)`, which emits its signals;
  3. holding an item: `interactions.use_item(item, picker.hover)`;
  4. otherwise: `interactions.click(picker.hover)`.
- **Right click** → close the F9 menu, else drop the held item, else `back(false)` (one step back).
- **Esc** → drop the held item, then `back(true)` (all the way back to the room). From the room, open the pause menu.
- **J / L** → open or close the cabin log.
- **Wheel, -/=** → zoom the microfiche when it's open.
- **F9** → toggle the debug menu. While it's open it takes every key.

## Object groups and the mask

An **object group** is a set of meshes that hover, outline and click as one thing ("cabinet", "battery", "radio"...).
Groups are defined in `GROUPS` in `pipeline/godot/export_glb.py`. The exporter puts each group's meshes under a
node called `grp_<name>` and writes the group list, in order, to `assets/scene_meta.json`.

At start-up:
- `object_picker.gd` numbers the groups from 1 in that order (0 means "no group");
- `room_materials.gd` gives every mesh a material with `group_id` set to its group's number.

`toon.gdshader` checks whether the camera drawing it is the mask camera (render layer 20). If so, it writes
`(group_id + 4) * 10 / 255` into red instead of lighting the surface. `object_picker.gd` reads that pixel back and
reverses the formula, and `post.gdshader` does the same to draw the outline. This encoding appears in three places,
which must agree:

| File | Constant |
|---|---|
| `shaders/toon.gdshader` | `ID_OFFSET = 4`, `ID_STEP = 8.0` |
| `shaders/post.gdshader` | `ID_OFFSET = 4`, `ID_STEP = 8.0` |
| `scripts/room/object_picker.gd` | `MASK_ID_OFFSET = 4`, `ID_STEP = 8` |

One 8-bit channel fits `(id + 4) * 8 ≤ 255`, so there's room for **27 groups**. 25 are used: 21 from the room
(the spare battery is the last), plus four added in code at start-up (appending to `meta.groups` before the
picker numbers them): the reef tank, its gauges, its auto-feeder and the airline tube on the stand
(`room/fish_tank.gd`). (The step was 12, room for 17, until the
tank needed more; then 10, room for 21, until the salt bag.) Neighbouring ids are 8 levels apart, so the
picker's rounding still has 4 levels of slack either way, which Compatibility's precision loss near black
(the reason for the offset) stays well inside.

A group is only hoverable if `interactions.hoverable(group)` says so: it needs a label in `LABELS`. The window's
`sky` group is the exception; it can be hovered only while the shutters are open.

## Materials and the look

Blender exports plain glTF materials. `scene_meta.json` records what each one really is, keyed by its Blender
material name: `toon` (lit flat colour, sometimes textured), `emit` (glowing), `outline` (the black inverted-hull
shell round each prop) or `sky` (the animated storm). `room_materials.gd` builds one `ShaderMaterial` per
(material, group, outlined?) combination, so per-object values are plain uniforms. The Compatibility renderer
can't do instance uniforms, which is why there are copies. Scripts that animate a material, such as the PA light
blinking, use `materials.set_param(name, param, value)`.

**Outlines in close-ups.** The hull is baked in Blender at a fixed thickness (3 mm to 1.6 cm), right for the room
view but a thick black slab once a close-up magnifies it. At load, `room_materials.gd` (`_scalable_hull`) moves
every hull vertex back onto its part and stores the push (direction in `NORMAL`, length in `UV2.x`);
`toon.gdshader` redoes the push times `outline_scale`, which `room_camera.gd` sets each frame to the close-up's
zoom (1 in the room, so the room is unchanged), never thinner than a pixel.

**Status lights.** The battery dock's `charge_led` and the radio's `radio_led` glow in the palette's two LED
colours (green, red). Those two palette entries are reserved: the mask pass writes a flag in its green channel
for these materials only (`status_light`), and the post shader only snaps flagged pixels to them, so nothing
else in the room drifts onto pure green or red.

`toon.gdshader` kinds: 0 toon, 1 emissive, 2 outline hull, 3 the window, 4 the microfiche's idle globe.

**The window.** Kind 3 shows `ui/window_view.png`, a real panorama from the cabin's summit
(`pipeline/scene/make_window_view.py`), looked into from the camera's position with the angles scaled up
(`VIEW_ZOOM` in `room_materials.gd`), so panning the room swings the view like a real window. Its sky is
transparent; the sky drawn there, the haze, the marine layer (from `window_view_depth.png`'s heights), the rain
on the glass and lightning all come from the `w_*` uniforms, which `room/weather.gd` blends between presets.

The post shader then does, in order: heat-haze warp round the screen's edges (`heat`, from `weather.heat()`: the
weather's `heat_in` with the shutters shut, up to its `heat` once they've been open a while; the middle stays clear), toon banding, colour punch and warm grade, world-locked Bayer
dither (it moves with `cam_px`, so it doesn't swim when the camera pans), hover shimmer, palette snap to the 42
colours in `assets/palette.json` (40, plus the two LED colours only for status lights), and the hover outline. The UI is drawn *after* this, so UI colours aren't snapped.
`pixel_draw.gd`'s `palette_color()` snaps them by hand.

### Two renderers

The desktop game uses Forward+; the web build (and old machines) use Compatibility. Compatibility treats colour
differently. `main.compat` is `true` on Compatibility, and it switches:
- `toon.gdshader`'s `srgb_io`: colours handed over sRGB-encoded;
- `ambience.gd`: the shadowed pendant light is scaled down (`COMPAT_SHADOW_LIGHT_SCALE`), because Compatibility adds
  shadowed lights in an extra, brighter pass.

Check any visual change in both renderers (see "Checking a change" in the README).

## Close-up views

A close-up view (crafting, radio) extends `views/close_view.gd`. It sets three things in its `setup()`: `_pose` (camera
transform), `_size` (orthographic width in metres) and `_focus` (the point it looks at). Then:
- `enter(now)` and `exit(now)` start the camera move; `t` eases 0 → 1 over `MOVE_FRAMES`.
- `room_camera.gd` asks the active view for `camera_pose(room_pose, room_size)` and uses it for both cameras.
- While a view is active, room hover is off and the
  overlay shows BACK once `settled()`.
- Clicks go to the view's `click(cursor, held)`. The views only *emit signals* (`clicked`).
  `crafting/crafting.gd` listens to the crafting view's `clicked` (see "Crafting" below). The radio's repair slots are UI, so
  `overlay.gd` hands them clicks before the view sees any (see "Fixing the radio" below).

`main.views` lists every view. `main.active_view()` returns the one opening or open, else one still easing out.

## Crafting

Crafting is one plus one: two things make one (x + y = xy), which can go with a third (xy + z = xyz).
`crafting/crafting.gd` (`main.workbench`; `main.crafting` is the camera view) owns two slots drawn over the
cutting mat (`SLOTS`, the mat itself is only the backdrop) and what's in them (`slots`). In the crafting view:
- holding an item and clicking (or dragging onto) an empty slot takes it out of the inventory and puts it there;
- clicking a filled slot with nothing held flies it back into the inventory;
- `result()` is the recipe whose two ingredients are the two slots' items (either order), or `""`;
- `overlay.gd` draws the slots with a + between them, an =, and the result slot (`RESULT`) right of the mat: empty
  until `result()` names something, then that item's icon at 3x. Clicking it calls `craft()`, which uses up both,
  flies the result into the inventory and sets the flag `crafted_<id>`.

A result can need time before it's usable: `ready_frames(out)` says how long, and `craft()` gives the result its
own copy of the ItemData with metas `ready_at` (a clock frame) and `wait`. `inventory_bar.gd` draws such an item
dimmed with a progress bar and won't let it be picked up until then. PURE WATER + REEF SALT = SALTWATER needs
it: salt caked past `CAKED_AT` takes up to `DISSOLVE_SECONDS` to dissolve, loose salt none.

The first time the inventory holds an ingredient of any recipe, back in the room with nothing else up,
`main._check_dialogue_triggers()` plays "craft_hint", whose `look` pans the camera to the workbench.

## Fixing the radio

Clicking the radio while it is broken opens the radio close-up. `main._on_radio_view_entered` calls
`interactions.inspect_broken_radio()` (the "inspect_radio_broken" monologue, flag `inspected_radio`), and
`radio/radio_repair.gd` (`main.radio_repair`) shows one square slot per entry in `SLOTS`: the speaker over the
`radio_speaker_hole` mesh, the battery over `psu_front_panel`. `slot_rect(id)` projects that mesh's centre with
`radio_view.screen_point()`, so the slots follow the rig if it moves. `overlay.gd` draws them and sends clicks on them
to `radio_repair.click(p, held)`:
- the matching item goes in and leaves the inventory; anything else goes back to its slot;
- a filled slot clicked with nothing held flies its part back into the inventory;
- once every slot is filled, `radio_fixed` is set. `main._check_dialogue_triggers()` then swaps in the repaired
  meshes (`start_hidden` grill on, the bare wires off), arms radio chatter and plays "radio_repaired".
  After that, a click answers a waiting call (a red ! above the radio) or opens the cabin log. J and L open
  the log too. Every monologue and call is stored there when its box closes (`GameState.cabin_log`). The !
  also marks the broken radio once the story has pointed at it; the battery and speaker stay unmarked. The !
  is a red sign with a point, drawn right above the top of the radio's case (`picker.screen_top()`, which
  leaves out the coax and cords hanging off it).

## The reef tank

The tank and its gauge board are `scenes/fish_tank.tscn`, and the widened left end of the cabin (stone wall, floor, ceiling) is `scenes/room_left.tscn`. Both are instanced under the room in `scenes/main.tscn`, and the left wall and its stones are shifted there too, so the editor matches the game. `room/fish_tank.gd` registers the tank's groups and materials and animates it (see its header). `scripts/dev/export_fish_tank.gd` rebuilds the tank scene from those builders. Clicking
either opens `views/tank_view.gd`; the first time it settles, `interactions.inspect_tank()` plays "inspect_tank"
then "inspect_tank_gauges" (both `once_flag`). While it's settled, `tank/tank_panel.gd` is up: `overlay.gd` draws its
`readings` (each a value with a bar range and a safe band, wobbling slightly via `live_value(i)`) and its `SLOTS`
item slots, and sends it clicks first. The slots take any item; nothing reads `contents` yet. To make items affect
the tank, connect to `tank_panel.changed` and change a reading's `value`. `tank/tank_water.gd` already does (see
its header). The readings are water temperature, pH, oxygen, salinity and water level. A warmer cabin
(`climate.temp`) warms the water. Evaporation, faster when warm and dry, drops the level and concentrates the salt,
and pulls pH and oxygen back toward where the cabin's air holds them (`PH_CABIN`, `OXYGEN_CABIN`), so a water change
only buys time. PURE WATER in a slot is a top-off (level up, salinity down, nothing for pH); SALTWATER is a water
change, the canon fix (salinity and temperature mixed by volume, pH and oxygen `CHANGE_SHARE` of the way to new
seawater's). Either sends the jerrycan back under the purifier, with whatever didn't fit still
in it; pure water on a tank already full is handed back to the inventory instead. Rates are first guesses, to be balanced with
the rest of the tank's chemistry (issue #35).

## The leak, the purifier, the salt and the day

A hole is knocked through the wall low under the window, behind the left end of the sandbag pile's second row
(`build_pixel_scene.py`'s `wall_hole`). That row's left bag (parts `loose_bag_*`) is built in the hole;
`room/leak.gd` gathers its parts under a pivot and starts it up on top of the pile, so water runs in:
`leak_stream_a_*` / `_b_*` flicker while it's open and raining, and `leak_puddle*` scale with `level`, which
fills with the rain and dries once the hole is sealed. After the waking thoughts main.gd plays "leak_noticed"
(flag `dlg_leak_seen`), and from then `interactions.leak_alert()` puts the red ! over the sandbags. Clicking them
calls `leak.plug()` (flag `hole_plugged`), which seals it for good.

The UV purifier (`07_uv_water_filter`) stands under the window's left end, and a gutter hung on the sill's front
edge (`rain_catcher_*`, built by `build_pixel_scene.py`, part of the `filter` group) feeds it. It runs while the
shutters are open and `weather.rain()` is above `MIN_RAIN`: its `uv_lamp` window and the gutter's water light up,
and it drips (`filter_drip`) into the jerrycan beside it (the `jug` group; `jug_water` is scaled up from its floor
with `fill`). Clicking the full jerrycan picks it up as `items/pure_water.tres`; `return_jug()` puts it back empty.

The sack of reef salt mix (`16_reef_salt_bag`, the `salt` group) right of the supply cabinet cakes while the cabin's
humidity (`climate.humid`) is above `CAKE_FROM`, faster when warm; its `salt_crust_*` lumps show as it goes.
Clicking it gives REEF SALT (or CAKED REEF SALT) carrying meta `cake`. The gauges above the workbench
(`08_wall_weather_instruments`) are live: `cabin_climate.gd` turns the hygrometer's and barometer's pointers
about their hubs and scales the thermometer's column, and the board's hover label gives the numbers.

The hanging lamp, its cord and its pull chain are the `pendant` group. `room/pendant.gd` turns the `pendant_key`
light and the bulb off, `overlay.gd` fades to black (`blackout()`) and shows the DAY card (`card()`), and
`GameState.advance_day()` moves `day` on; the top-left box (`overlay._draw_hud()`) shows the day and
`weather.temperature()`. While the night runs (`busy()`) the room takes no clicks. Not while `leak.leaking()`.

## The reef's heat and oxygen

`tank/reef_fixes.gd` holds what's behind the reef's heat and oxygen and the player's fixes; its header has the
numbers. The cabin is BASE_TEMP 28 C sealed, plus `LANTERN_HEAT` (3 C) while the pressure lantern (the `lantern`
group, now on the crates by the tank) burns; `cabin_climate.gd` adds it and `ambience.lantern_off()` puts its light
out. The tank settles toward the cabin's temperature plus `LAMP_HEAT`, both ways. Oxygen settles toward
saturation at the water's temperature less `DEMAND * nutrients`, divided by `exchange()` (3 with the aerator
running); `nutrients` is the rotting load the auto-feeder (`feeder` group, on the hood) keeps up, plus the dying
kelp's. The night (`NIGHT_SECONDS`) counts as time passing for all of it.

The fixes' parts are built hidden in `fish_tank.gd` (`AeratorGear`, `IceBottle`, `SeaLettuce`, `Mulm`, food
flakes) and shown by `reef_fixes._show()`. Fixes go in the tank panel's slots: `tank_water._on_slots_changed()`
hands them to `reef_fixes.install()`, which hands back what can't be used. The supplies come from the cabinet
(`room/supplies.gd`), the airline tube hanging on the tank stand's door (`airline` group) and the spare battery
from the dock (`battery2` group, `leadacid2_*` parts).

`radio/fix_reports.gd` records each fix (`record()`); while one is unreported the radio's red ! shows and a click
plays `report_<fix>`. The answer `reply_<fix>` is queued (`dialogue_box.queue_radio()`, ahead of chatter) the
next morning for a quick fix (`LOCAL`) and two mornings on for a source fix (`SOURCE`).

## The opening

Start Game (`main.start_game()`) plays `intro/intro.gd` first, once a game (flag `dlg_intro_story_seen`; New Game
resets it); the demo skips it. Its scenes are real 3D, built by `intro/intro_world.gd` from primitives under the
room at x = 600 m and beyond (out of the room camera's sight, hidden otherwise), with materials named
`intro_<key>` registered in `meta.materials` before `room_materials.gd` runs, so they get the same toon shading,
outline shells and palette as the cabin. The reef's corals, the city's sky and the summit's sky change colour
through `materials.set_param`.

`BEATS` is the timeline: per beat, the scene, the camera's move (from/to, look/look_to, fov), the light's
direction, colour and energy, the ambient and background colours, rain and lightning, the soundscape's levels, and
the story's changes (bleach, drown, dawn, the ouroboros appearing). A beat with a `line` shows that line of
"intro_story" in the dialogue box (as its own unlogged entry; the whole monologue goes in the cabin log at the
start) and lasts until it has been read; a beat without one is a silent shot of `hold` seconds. Lines move on
by themselves after `READ_HOLD` plus a little per character. A change of scene dips to black (the post shader's
`fade`); a beat in the same scene glides the camera on.

While it plays: both cameras are perspective with a long far plane, the room's directional light is off and the
intro's own `DirectionalLight3D` is on, the world environment's ambient and background are the beat's,
`overlay.gd` draws only black bars, ESC SKIP and the dialogue, the soundscape plays `intro.sound_levels()`
instead of the room, the title music keeps playing, and the cabin's simulations and auto-monologues wait. At the
end `main.intro_done()` restores the cabin, starts the clock for "intro_wake" (which pans the camera to the
cabinets on its second line) and opens the how-to card.

`godot --path . -- --demo <dir> --intro` plays it and saves two shots per beat.

## The fish

`tank/fish_health.gd` keeps the tank's four fish going or not. Each frame `severity()` reads the tank panel: water
above `HEAT_SAFE` (29 C, worst at 30.5) and oxygen below `OXYGEN_SAFE` (5 mg/L, worst at 4) are half each.
`health` falls by `DROP` (a third) per game day at the worst, so untouched water kills them in 3 days; one problem
fixed halves the rate; both fixed, they recover. A day counts at most `DAY_SECONDS` of play, and whatever is left
of it is spent overnight, so a hurried day costs as much as a slow one. Below `STRESSED_AT` they slow, pale and
hang at the surface; below `SICK_AT` they barely move and sink; each dies (belly up at the surface) as health
passes its `DIES_AT`. The player remarks on each step ("fish_stressed", "fish_sick", "fish_died",
"fish_all_dead", "fish_better", queued by `fix_reports.notice()`, each panning the camera to the tank), and the
tank panel's title row shows FISH OK / STRESSED / SICK or how many have died.

## Sound and music

Every sound and music file is `audio/*.ogg`, synthesized from scratch by `pipeline/audio/make_audio.py` (numpy;
ffmpeg encodes), so nothing needs licensing and any sound can be retuned and rebuilt. Three players use them:

- `ui/ui_sounds.gd` (autoload `UiSounds`): menu and inventory blips, and the radio's squelch (`radio_in` as a
  transmission starts, `radio_static` as a call comes in and waits).
- `audio/soundscape.gd` (`main.sounds`): the room. Each loop sits at an object (`SOURCES`) and every frame gets a
  target volume from the game (`weather.rain()`, `water_filter.running()`, `reef_fixes.aerator`, ...), scaled by
  where that object is on screen (off to one side it pans and fades; in a close-up it's louder) and eased toward.
  Each source has its own bus with a panner, sending to SFX; the window's buses share a low-pass that opens with the
  shutters. Parts call `main.sounds.play(name, group)` for one-shots (shutters, cabinet, sandbag, pull chain,
  pouring, a fix dropped in the tank, the battery, a salt scoop); `weather.struck` brings thunder and
  `water_filter.dripped` a drop that rises in pitch as the jerrycan fills. The radio's hiss runs while
  `dialogue.is_radio_talking()`, and its squelch tail plays when that ends.
- `audio/music.gd` (`main.music`): on the Music bus. The title loop until `start_game()`, then the cabin pieces
  one at a time with `GAP_MIN..GAP_MAX` seconds of quiet between; `pendant.gd` calls `night()` on the pull and
  `morning()` as the lamp comes back on. It dips `DUCK_DB` while the dialogue box is up.

The web build plays sounds without bus effects, so there they don't pan or muffle; their volumes still follow.

## Dragging items

Any press on an inventory slot that picks an item up remembers where it started (`inventory_bar._drag_from`). On
release, `main._unhandled_input` asks `inventory.drag_released(cursor)`: if the cursor moved more than `DRAG_PX`, it
calls `main.click()` there with the item still held. So a drag and drop is exactly a click-to-hold followed by a
click on the target, and every target (room objects, mat cells, the radio's slots, other inventory slots) works
both ways with no extra code.

## The microfiche map

The map is split in two:
- `microfiche_map.gd` is data and maths: which sheet is showing, zoom level, scroll offset, lat/lon ↔ pixel.
  The sheets are images made by `pipeline/scene/make_fiche.py`. `ui/fiche_meta.json` gives each one's projection
  (equirectangular, so x is longitude and y is latitude).
- `microfiche_panel.gd` is the panel on screen: layout, mouse and keys, and drawing.

Stations come in two kinds (`data/stations.json`). The story's stations (`"story": true`: San Diego and London,
the radio calls' senders) are hidden until their call plays (`dialogue_box` calls `GameState.contact_station()` for
an entry's `station`); then a red radar blip pulses out from them, their name is drawn bold in red, the map centres
on them the next time it opens, and their reply's wait in `fix_reports.gd` counts from that call. Every other
station is background: always shown, in plain grey, so the story's ones stand out.

The panel draws the **blank** sheet, then the **printed** sheet clipped to every circle in `GameState.revealed`. That
list starts with `data/stations.json`'s `revealed` (the Pacific Northwest); `GameState.contact_station(id)` adds the
station's own circle. Zoom levels are 1/4 → 1/2 → full → the 4x detail map of a revealed area
(`fiche_detail_<id>.png`, one per area id in `stations.json`).

## Data files

| File | Written by | Read by |
|---|---|---|
| `assets/shelter.glb` | `pipeline/godot/export_glb.py` | `main.tscn` (WorldVP/Room) |
| `assets/scene_meta.json` | `export_glb.py` | `main.gd`: groups, materials, `start_hidden`, camera, `points` (window, radio_front, fiche_screen...), `craft` (mat grid) |
| `assets/palette.json` | `make_ui_assets.py` | `post_process.gd`, `pixel_draw.gd` |
| `ui/*` | `make_ui_assets.py` | `overlay.gd`, the microfiche, items' icons |
| `data/stations.json` | by hand | `game_state.gd`, `make_fiche.py` |
| `items/*.tres` | by hand, in the editor | `InventoryManager.get_item(id)` |

## Conventions

- **Units.** 3D is metres. Godot is Y-up; Blender (and the pipeline) is Z-up with the front facing -Y.
  `export_glb.py` converts. Screen positions are pixels on the 480x270 canvas, before upscaling.
- **Time.** Durations are in 24 fps frames (`main.clock`), named `*_FRAMES`.
- **Text on screen.** Capitals only, from the pixel font's set: `A–Z 0–9 . , ' - : ? ! ( ) / + = %`.
- **Names are load-bearing.** The code finds meshes, groups and materials by their Blender names (`grp_cabinet`,
  `cabinet_hinge_L`, `mat_fiche_screen_*`, `pa_led`). Renaming something in the pipeline means searching for its name
  here.
- **Script headers.** Every script starts with `##` comments: what it does, what it talks to, and how to extend it.
  Keep them current when you change a script.
- **Generated files** (`assets/`, `ui/`) are never edited by hand. See [`PIPELINE.md`](PIPELINE.md).
- **`scenes/prototypes/`** holds a Control-node inventory bar from before the pixel UI. The game doesn't use it;
  it's kept for reference.
