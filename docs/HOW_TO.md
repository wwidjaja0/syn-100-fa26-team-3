# How to...

Step-by-step recipes for the common changes. Each one names the files to touch, in order. For background, see
[`ARCHITECTURE.md`](ARCHITECTURE.md) (the code) and [`PIPELINE.md`](PIPELINE.md) (the assets). For the look's
rules, see [`../ASSET_GUIDE.md`](../ASSET_GUIDE.md).

- [Make an object clickable](#make-an-object-clickable)
- [Make something happen when an item is used on an object](#use-an-item-on-an-object)
- [Add an inventory item](#add-an-inventory-item)
- [Add a radio station, or a map area printed from the start](#add-a-radio-station-or-a-starting-map-area)
- [Record story progress](#record-story-progress)
- [Add a prop to the room](#add-a-prop-to-the-room)
- [Add an object that opens and closes](#add-an-object-that-opens-and-closes)
- [Add a close-up view](#add-a-close-up-view)
- [Add a crafting recipe](#add-a-crafting-recipe)
- [Add a part slot to the radio](#add-a-part-slot-to-the-radio)
- [Build on the crafting or radio view](#build-on-the-crafting-or-radio-view)
- [Add a debug menu command](#add-a-debug-menu-command)
- [Add a step to the screenshot demo](#add-a-step-to-the-screenshot-demo)
- [Change the font, an icon or a cursor](#change-the-font-an-icon-or-a-cursor)

---

## Make an object clickable

Every clickable thing is an **object group**: a set of meshes that hover, outline and click together.

1. **Group it.** In `pipeline/godot/export_glb.py`, add an entry to `GROUPS`:
   ```python
   'kettle': kids('15_kettle'),          # every mesh under the imported prop
   # or: 'kettle': named('kettle_'),      # every mesh whose name starts with kettle_
   ```
   A mesh belongs to the first group that lists it. There's room for 21 groups and 19 are used (17 from the room,
   plus the reef tank's two, added in code). To go past that,
   see "Object groups and the mask" in [`ARCHITECTURE.md`](ARCHITECTURE.md).
2. **Re-export** the room (`export_glb.py`, see [`PIPELINE.md`](PIPELINE.md) step 5) and let Godot re-import.
3. **Label it.** In `scripts/room/interactions.gd`, add the hover text to `LABELS`:
   ```gdscript
   "kettle": "KETTLE",
   ```
   Capitals only, using the pixel font's characters: `A–Z 0–9 . , ' - : ? ! ( ) / + = %`. A group with no label
   can't be hovered.
4. **Say what a click does.** Add a branch to `click()` in the same file:
   ```gdscript
   "kettle":
       GameState.set_flag("kettle_on")
   ```
5. **Check it.** Run the game, hover the object and check that only it gets the white outline, in both renderers
   (README, "Checking a change").

## Use an item on an object

The player clicks a slot to hold an item, then clicks an object (or drags the item onto it). That calls
`use_item(item, group)` in `scripts/room/interactions.gd`:

```gdscript
func use_item(item: ItemData, group: String) -> bool:
    if item.id == "bottle" and group == "filter":
        InventoryManager.remove_item(item)     # used up
        GameState.set_flag("bottle_filled")
        return true
    return false
```

The item goes back to its slot unless you remove it. The hover label already says `USE <ITEM> ON <OBJECT>`.

## Add an inventory item

1. **Draw the icon** in `pipeline/scene/pixui.py`: add a 12x12 character grid to `ICONS` under the item's id. Each
   letter is a colour from `ICON_COLORS`, `K` is the ink outline, and `.` is transparent.
2. **Regenerate** the UI art: `python3 pipeline/godot/make_ui_assets.py`. This writes `ui/icon_<id>.png`.
3. **Create the item.** In Godot's FileSystem dock, right-click `items/` > Create New > Resource > **ItemData**, and
   save it as `items/<id>.tres`. Set `id` to the file name, `name` to the label shown in game (capitals), and `icon`
   to `ui/icon_<id>.png`.
4. **Give it to the player**, either:
   - by picking it up from the room: `pick_up("<group>", "<id>")` in `interactions.gd`'s `click()`. This hides the
     group and flies the icon into the bar; or
   - directly: `InventoryManager.add_item(InventoryManager.get_item("<id>"))`. It returns `false` if all 5 slots are full.

`pixui.ITEM_NAMES` only feeds the old Blender video; the game takes names from the `.tres`.

## Add a radio station or a starting map area

Stations live in `data/stations.json` (the current ones are placeholders):

```json
{
  "id": "vk2_sydney",
  "callsign": "VK2SR",
  "name": "SYDNEY RELIEF",
  "lat": -33.9, "lon": 151.2,
  "problems": ["WATER RATIONED", "GRID DOWN"],
  "reveal_deg": 5
}
```

- `"story": true` makes it one of the story's stations: hidden until it's contacted, then a red blip and bold red
  name. Without it the station is background, always shown in grey. A radio entry in `data/dialogue.json` with
  `"station": "<id>"` contacts it when the call plays.
- `lat`/`lon` are in degrees, with north and east positive. `reveal_deg` is the radius printed on the map once the
  station is reached. Text uses the pixel font's characters.
- Areas printed from the start go in `revealed` (`id`, `name`, `lat`, `lon`, `radius_deg`).
- Every id gets its own zoomed detail map. After editing the file, run
  `python3 pipeline/scene/make_fiche.py` and then `python3 pipeline/godot/make_ui_assets.py`.

To reach a station from game code (the radio, once it's built), call `GameState.contact_station("vk2_sydney")`. This
marks it on the map, prints its area and emits `station_contacted`. To print any area without a station, call
`GameState.reveal(lat, lon, radius_deg)`. In-game, F9's RADIO page contacts the next station, for testing.

## Record story progress

Use `GameState` (`scripts/game_state.gd`), an autoload you can reach from any script:

```gdscript
GameState.set_flag("radio_fixed")        # emits GameState.changed
if GameState.flag("radio_fixed"): ...
GameState.advance_day()                  # day += 1, emits GameState.changed (the hanging lamp does this)
```

Name flags as plain facts (`window_opened`, `took_battery`). Things the player carries go through `InventoryManager`, not
flags.

## Add a prop to the room

1. **Model it.** Either:
   - add a function to `pipeline/props/generate_assets.py` (look at the existing ones; parts come from `Model` in
     `model.py` and colours from `PAL`), and add it to `BUILDERS` at the bottom of the file; or
   - model it in Blender to the conventions in [`../ASSET_GUIDE.md`](../ASSET_GUIDE.md) (Z-up, metres, front -Y,
     named parts, flat colours) and export it as `pipeline/props/assets/NN_name.glb`.
2. **Place it.** Room furniture goes in `pipeline/scene/build_pixel_scene.py`:
   `place('15_kettle', x, y_back=WALL_Y - 0.05, on_surface='01_wooden_workbench')`. Story props are built in
   `pipeline/scene/story_parts/story_2_props.py`.
3. **Rebuild** from that step on ([`PIPELINE.md`](PIPELINE.md), "Everything, in order").
4. If it should be clickable, follow [Make an object clickable](#make-an-object-clickable).
5. Check it in a screenshot. Props render darker than their base colour, so you may need to lighten it.

## Add an object that opens and closes

Use the cabinet as the template (`scripts/room/cabinet.gd`).

1. In Blender, give the moving parts a **hinge**: an empty named `<thing>_hinge_L` / `_R` that the parts are
   parented to. The shutter and cabinet rigs are in `pipeline/scene/story_parts/story_3_rigs_and_camera.py`.
2. Copy `cabinet.gd` to `scripts/room/<thing>.gd`. It finds the hinges by name, eases an open value with
   `room/ease.gd`, and rotates the hinges each frame.
3. In `scripts/main.gd`, preload it, create it in `_ready()` like the others, and call its `update()` in `_process`.
4. In `interactions.gd`, add a `click()` branch that calls `_main.<thing>.toggle()`.
5. For parts that should start hidden and appear later, list them in `start_hidden` (`export_glb.py`).

## Add a close-up view

A close-up view swings the camera from the room into a fixed pose (the workbench and the radio work this way).

1. **Export the point to look at.** In `pipeline/godot/export_glb.py`, add a position to `points`, such as
   `'shelf_front': to_godot(...)`, and re-export. Don't hard-code coordinates in the game.
2. **Write the view.** Create `scripts/views/<name>_view.gd`:
   ```gdscript
   extends "res://scripts/views/close_view.gd"
   ## What this close-up shows and what clicking in it does.

   signal clicked(cursor: Vector2, held: ItemData)

   func setup(meta: Dictionary) -> void:
       var f: Array = meta.points.shelf_front
       _focus = Vector3(f[0], f[1], f[2])
       var b := Basis.from_euler(Vector3(-deg_to_rad(6.0), 0, 0))
       _pose = Transform3D(b, _focus + b.z * 1.2)     # 1.2 m in front, looking slightly down
       _size = 0.9                                     # metres across the screen

   func click(cursor: Vector2, held: ItemData) -> void:
       if settled():
           clicked.emit(cursor, held)
   ```
   `radio_view.gd` is a complete small example.
3. **Register it** in `scripts/main.gd`: preload it, create it in `_ready()` (`x = X.new(); _add(x, "ShelfView");
   x.setup(meta)`), and add it to `views`.
4. **Open it** from `interactions.gd`'s `click()`: `_main.shelf_view.enter(_main.clock)`.

Esc, right-click and the BACK button already close any view. Keep the camera
path clear of the pendant lamp (see the asset guide).

## Add a crafting recipe

1. Make sure every ingredient and the result are items (see [Add an inventory item](#add-an-inventory-item)). The
   result needs an icon: it's shown 3x in the result slot.
2. Add a line to `RECIPES` in `scripts/crafting/crafting.gd`, the result's item id → its two ingredients' ids
   (crafting is one plus one; either order works):
   ```gdscript
   "ice_bottle": ["ice_pack", "bottle"],
   ```
   The recipes so far: `saltwater` (pure water + salt), `aerator` (air pump + airline), `battery_aerator`
   (aerator + battery), `ice_bottle` (ice pack + bottle).
   A bigger thing is built a step at a time: make `xy` from `x` and `y`, then `xyz` from `xy` and `z`.
   If the result should take time before it's usable, return the frames from `ready_frames(out)`.
3. To react to it being made, check the flag `crafted_<id>` (`GameState.flag("crafted_cig")`) or connect to
   `main.workbench.crafted`.

F9's ITEMS page gives all items (recipe ingredients first) or any single one, for testing.

## Add a part slot to the radio

The radio close-up's slots are `SLOTS` in `scripts/radio/radio_repair.gd`, slot id → [the item that fits, the radio
mesh it sits over, its label]:

```gdscript
"antenna": ["antenna", "coax_connector", "ANTENNA"],
```

The mesh name is matched as a prefix within the radio's group (names carry Blender's `_0012`-style suffixes). The
radio is fixed once every slot is filled, so adding one makes it a three-part repair.

## Build on the crafting or radio view

Both views stop at "the player clicked here". They emit signals, so the game logic can live in its own script:

| View | Signals |
|---|---|
| `crafting_view.gd` | `clicked(p, held)`: a click anywhere in the settled view (the crafting slots are drawn over the mat) |
| `radio_view.gd` | `clicked(cursor, held)`; `screen_point(world)` maps a 3D point to the screen |

Crafting is built this way: `scripts/crafting/crafting.gd` (`main.workbench`) runs
`main.crafting.clicked.connect(_on_clicked)` in its `setup()`. See "Crafting" in
[`ARCHITECTURE.md`](ARCHITECTURE.md).

## Add a kind of weather

In `scripts/room/weather.gd`, copy a preset in `PRESETS` (every key is needed; colours are linear) and add its
name to `CYCLE`, where it should come in the rotation. Sky, haze, land light, the marine layer, rain and lightning
are all preset values; anything new the window should draw goes in `toon.gdshader`'s `window_view_col()` as another
`w_*` uniform, set in `weather.gd`'s `_apply()`. Check it with the demo's weather shots (`6x_weather_*`), or F9's
WORLD page in the game.

## Add a debug menu command

In `scripts/dev/debug_menu.gd`, add a line to the right page's list in `_page_commands()` (STORY, RADIO, REEF, FISH,
ITEMS, WORLD or SOUND):

```gdscript
["FIX THE RADIO", func(): GameState.set_flag("radio_fixed"); say("RADIO FIXED")],
```

Keys are given out in order (1-9, 0, then Q W E R T Y U I O P), so a page holds up to 20 lines. `say()` shows a
feedback line for 3 seconds. A label can change with the state (it's rebuilt each frame), e.g. "PLUG THE LEAK" /
"REOPEN THE LEAK". Something new worth watching goes in `_readout()`, the right-hand column. A new page is a name in
`PAGES` and a `match` branch.

Check every command still runs with `godot --path . -- --demo screens --debug-all` (it presses each one and prints
what it said; look for script errors), and the layout with `--debug` (a shot of each page).
Set `ENABLED := false` to remove the menu from a release.

## Point the camera at what a monologue is about

Give the entry in `data/dialogue.json` a `"look"` list, one room object group per line (`""` to stay put):
`"look": ["", "cabinet"]`. While that line is up in the room, `room_camera.gd` pans to centre the object.

## Add a step to the screenshot demo

`scripts/dev/demo.gd` runs `STEPS`, a timeline of `[frame, action, args...]` (24 fps frames since start). The actions
are listed in `_do()`. Some examples:

```gdscript
[1100, "hover", "kettle"], [1120, "shot", "33_hover_kettle"], [1121, "click"],
```

Keep `quit` last, with the highest frame number. To add a new action, add a branch to `_do()`.

## Change the font, an icon or a cursor

They're character grids in `pipeline/scene/pixui.py`: `_G` (the 5x7 font), `ICONS` and `ICON_COLORS`, and
`ARROW` / `HAND` with their hotspots in `SPRITES`. Edit them, then run `python3 pipeline/godot/make_ui_assets.py`.
Never edit the files in `ui/` by hand.
