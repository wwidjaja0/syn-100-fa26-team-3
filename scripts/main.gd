extends Node
## Main: the root of scenes/main.tscn, the game's only scene.
##
## It builds the parts below as child nodes, runs them in a fixed order every frame, and routes
## mouse and keyboard input. Each part is its own script; docs/ARCHITECTURE.md explains how they
## fit together.
##
##   room/room_materials.gd   swaps the room's imported materials for the toon shader
##   room/object_picker.gd    which object is under the cursor (reads the mask render)
##   room/interactions.gd     hover labels and what clicking each object does   <- game rules
##   room/shutters.gd         storm shutters and the heat they let in
##   room/cabinet.gd          supply cabinet doors and interior light
##   room/ambience.gd         storm sky, PA light, lantern glow, battery dock and radio status lights
##   room/weather.gd          the weather outside the window (storm, rain, fog, ...) and its light
##   room/fish_tank.gd        wires up scenes/fish_tank.tscn (the widened cabin is scenes/room_left.tscn)
##   room/leak.gd             the hole under the window, its sandbag, and the puddle when it's open
##   room/water_filter.gd     the UV purifier and its rain catcher: when it runs, the jerrycan it fills
##   room/cabin_climate.gd    the cabin's temperature and humidity, and the gauges above the workbench
##   room/salt_bag.gd         the open sack of reef salt mix, and how it cakes
##   room/pendant.gd          the hanging lamp's pull chain: lights out, on to the next day
##   room/supplies.gd         what's on the supply cabinet's shelves
##   room/room_camera.gd      panning, pixel snapping, hand-over to close-ups
##   room/post_process.gd     feeds the post shader
##   views/crafting_view.gd   close-up: straight down onto the workbench's cutting mat
##   views/radio_view.gd      close-up: the ham radio's front panel
##   views/tank_view.gd       close-up: the reef tank, with its panel beside it
##   views/cabinet_view.gd    close-up: the supply cabinet, doors open, its shelves
##   crafting/crafting.gd     what lies on the cutting mat, the recipes, crafting   <- crafting rules
##   radio/radio_repair.gd    the radio close-up's slots for its missing speaker and battery
##   tank/tank_panel.gd       the tank close-up's live readings and item slots
##   tank/tank_water.gd       the tank's water: warming, evaporation, top-offs and water changes
##   tank/reef_fixes.gd       the heat and oxygen behind the reef's trouble, and the player's fixes
##   tank/fish_health.gd      the fish: worn down by hot, airless water, dead in three days if left
##   radio/fix_reports.gd     reporting fixes to the other cabins, and their answers
##   audio/soundscape.gd      the room's sounds: rain, the purifier, the tank, the radio, one-shots
##   audio/music.gd           the music: the title theme, the cabin's pieces, night and morning
##   ui/overlay.gd            the pixel UI (its own node, UI/Overlay)
##   ui/start_menu.gd         the title screen (its own node, UI/StartMenu); calls start_game()
##   ui/pause_menu.gd         the pause / settings menu (its own node, UI/PauseMenu)
##   dev/debug_menu.gd        the F9 menu
##   dev/demo.gd              the scripted screenshot walkthrough (--demo)
##
## Time is counted in "frames" of a 24 fps clock (`clock`), the frame rate of the story video the
## game grew out of, so animation timings carry over from pipeline/scene/build_story.py.

const W := 480                          # the game's canvas, before the integer upscale
const H := 270
const TICK := 24.0                      # clock frames per second

const RoomMaterials := preload("res://scripts/room/room_materials.gd")
const ObjectPicker := preload("res://scripts/room/object_picker.gd")
const Interactions := preload("res://scripts/room/interactions.gd")
const Shutters := preload("res://scripts/room/shutters.gd")
const Cabinet := preload("res://scripts/room/cabinet.gd")
const Ambience := preload("res://scripts/room/ambience.gd")
const Weather := preload("res://scripts/room/weather.gd")
const RoomCamera := preload("res://scripts/room/room_camera.gd")
const PostProcess := preload("res://scripts/room/post_process.gd")
const CraftingView := preload("res://scripts/views/crafting_view.gd")
const RadioView := preload("res://scripts/views/radio_view.gd")
const Crafting := preload("res://scripts/crafting/crafting.gd")
const RadioRepair := preload("res://scripts/radio/radio_repair.gd")
const TankView := preload("res://scripts/views/tank_view.gd")
const TankPanel := preload("res://scripts/tank/tank_panel.gd")
const FishTank := preload("res://scripts/room/fish_tank.gd")
const Leak := preload("res://scripts/room/leak.gd")
const WaterFilter := preload("res://scripts/room/water_filter.gd")
const CabinClimate := preload("res://scripts/room/cabin_climate.gd")
const SaltBag := preload("res://scripts/room/salt_bag.gd")
const Pendant := preload("res://scripts/room/pendant.gd")
const TankWater := preload("res://scripts/tank/tank_water.gd")
const ReefFixes := preload("res://scripts/tank/reef_fixes.gd")
const FishHealth := preload("res://scripts/tank/fish_health.gd")
const FixReports := preload("res://scripts/radio/fix_reports.gd")
const Supplies := preload("res://scripts/room/supplies.gd")
const CabinetView := preload("res://scripts/views/cabinet_view.gd")
const Soundscape := preload("res://scripts/audio/soundscape.gd")
const Music := preload("res://scripts/audio/music.gd")
const Intro := preload("res://scripts/intro/intro.gd")
const Crafting_ := preload("res://scripts/crafting/crafting.gd")
## props still in assets/shelter.glb that the game has dropped: the jar of dried mushrooms and the
## rolling papers on the workbench. main.gd takes them out of the room at start-up.
const REMOVED_PROPS := ["jar", "papers"]
const DebugMenu := preload("res://scripts/dev/debug_menu.gd")
const Demo := preload("res://scripts/dev/demo.gd")

@onready var world_vp: SubViewport = $WorldVP
@onready var mask_vp: SubViewport = $MaskVP
@onready var room: Node3D = $WorldVP/Room
@onready var camera: Camera3D = $WorldVP/Camera
@onready var mask_cam: Camera3D = $MaskVP/MaskCam
@onready var screen: TextureRect = $Screen
@onready var ui: Control = $UI/Overlay
@onready var pause_menu: Control = $UI/PauseMenu
@onready var start_menu: Control = $UI/StartMenu

## the room's description, written by pipeline/godot/export_glb.py: object groups, materials,
## lights, camera, and points of interest
var meta: Dictionary
## true on the Compatibility renderer (web build, OpenGL fallback), which handles colour differently
var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"

var clock := 0.0                        # 24 fps frames since the game started
var cursor := Vector2(W / 2.0, H / 2.0) # the mouse on the 480x270 canvas, clamped to it
var cursor_override = null              # a Vector2 while the demo drives the cursor
var beyond := Vector2.ZERO              # -1/0/+1 per axis: the pointer is past that edge of the game
										# area (e.g. in the black borders around the scaled picture)
var mouse_seen := false                 # no edge-panning until the mouse has really moved (the web
										# build starts with the pointer at 0,0)
var landing_active := true              # the title screen is up: ambience runs, gameplay input does not
var click_at := -1e9                    # clock of the last click (the cursor sinks in briefly)

# story & dialogue trigger tracking
var game_started_at := -1e9
var intro_triggered := false
var scanned_left := false
var scanned_right := false
var radio_hint_triggered := false
var suppress_auto_dialogue := false
var skip_intro_help := false           # the screenshot demo starts straight in the room
var _radio_was_fixed := false
var _web_frame := 0
var _mask_wait := false                 # web: a MaskVP render is waiting to be read back by picker
var _mask_cam_xform := Transform3D()
var _mask_cam_size := -1.0
var _shutter_seen := -1.0
var _cabinet_seen := -1.0
var _bag_seen := -1.0
var _mask_vis_seen := -1

# the parts (see the list above)
var materials: RoomMaterials
var picker: ObjectPicker
var interactions: Interactions
var shutters: Shutters
var cabinet: Cabinet
var ambience: Ambience
var weather: Weather
var room_camera: RoomCamera
var post: PostProcess
var crafting: CraftingView
var radio_view: RadioView
var tank_view: TankView
var workbench: Crafting                 # the crafting rules (crafting is the camera view)
var radio_repair: RadioRepair
var tank_panel: TankPanel
var fish_tank: FishTank
var leak: Leak
var water_filter: WaterFilter
var climate: CabinClimate
var salt_bag: SaltBag
var pendant: Pendant
var tank_water: TankWater
var reef_fixes: ReefFixes
var fish_health: FishHealth
var fix_reports: FixReports
var supplies: Supplies
var cabinet_view: CabinetView
var sounds: Soundscape
var music: Music
var intro: Intro
var views: Array[Node] = []             # every close-up view
var debug_menu: DebugMenu
var demo: Demo


func _ready() -> void:
	meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/scene_meta.json"))
	for n in meta.start_hidden:          # parts that appear later in the story (e.g. the radio's grill)
		var node := room.find_child(n, true, false)
		if node:
			node.visible = false
	fish_tank = FishTank.new()
	_add(fish_tank, "FishTank")
	fish_tank.build(self, room, meta, $WorldVP/Lights)   # adds its groups to meta.groups, so before the picker
	intro = Intro.new()                  # the opening's 3D scenes: their materials too, before the styling
	_add(intro, "Intro")
	intro.setup(self, room, meta)

	interactions = Interactions.new()
	_add(interactions, "Interactions")
	interactions.setup(self)
	picker = ObjectPicker.new()
	_add(picker, "ObjectPicker")
	picker.setup(self, meta, room, mask_vp, camera)
	picker.prepare_targets(room)         # window frame joins the shutters, before materials number groups
	for g: String in REMOVED_PROPS:      # still in the Blender export, no longer in the game
		var n: Node = picker.groups.get(g)
		if n != null:
			n.get_parent().remove_child(n)
			n.free()
		picker.groups.erase(g)
	materials = RoomMaterials.new()
	_add(materials, "RoomMaterials")
	materials.setup(room, meta, picker.group_of, compat)
	shutters = Shutters.new()
	_add(shutters, "Shutters")
	shutters.setup(self, room)
	cabinet = Cabinet.new()
	_add(cabinet, "Cabinet")
	cabinet.setup(self, room, $WorldVP/Lights/cabinet_interior)
	ambience = Ambience.new()
	_add(ambience, "Ambience")
	ambience.setup(self, $WorldVP/Lights, materials, $WorldVP/Lights/lantern_glow, compat)
	weather = Weather.new()              # after ambience: it reads the window lights as ambience left them
	_add(weather, "Weather")
	weather.setup(self, $WorldVP/Lights, materials)
	leak = Leak.new()
	_add(leak, "Leak")
	leak.setup(self, room)
	water_filter = WaterFilter.new()
	_add(water_filter, "WaterFilter")
	water_filter.setup(self, room, materials)
	reef_fixes = ReefFixes.new()         # before the climate: it reads the lantern's heat
	_add(reef_fixes, "ReefFixes")
	reef_fixes.setup(self, room)
	fix_reports = FixReports.new()
	_add(fix_reports, "FixReports")
	fix_reports.setup(self)
	climate = CabinClimate.new()
	_add(climate, "CabinClimate")
	climate.setup(self, room)
	salt_bag = SaltBag.new()
	_add(salt_bag, "SaltBag")
	salt_bag.setup(self, room)
	pendant = Pendant.new()              # after ambience: it keeps the lamp's light as ambience left it
	_add(pendant, "Pendant")
	pendant.setup(self, $WorldVP/Lights, materials, room)
	crafting = CraftingView.new()
	_add(crafting, "CraftingView")
	crafting.setup(meta, W, H)
	radio_view = RadioView.new()
	_add(radio_view, "RadioView")
	radio_view.setup(meta, camera)
	radio_view.entered.connect(_on_radio_view_entered)
	tank_view = TankView.new()
	_add(tank_view, "TankView")
	tank_view.setup()
	tank_view.entered.connect(interactions.inspect_tank)
	crafting.entered.connect(interactions.inspect_workbench)
	cabinet_view = CabinetView.new()
	_add(cabinet_view, "CabinetView")
	cabinet_view.setup(self, camera)
	cabinet_view.entered.connect(interactions.inspect_cabinet)
	supplies = Supplies.new()
	_add(supplies, "Supplies")
	supplies.setup(self)
	views = [crafting, radio_view, tank_view, cabinet_view]
	workbench = Crafting.new()
	_add(workbench, "Workbench")
	workbench.setup(self)
	radio_repair = RadioRepair.new()
	_add(radio_repair, "RadioRepair")
	radio_repair.setup(self)
	tank_panel = TankPanel.new()
	_add(tank_panel, "TankPanel")
	tank_panel.setup(self)
	tank_water = TankWater.new()
	_add(tank_water, "TankWater")
	tank_water.setup(self)
	fish_health = FishHealth.new()
	_add(fish_health, "FishHealth")
	fish_health.setup(self)
	room_camera = RoomCamera.new()
	_add(room_camera, "RoomCamera")
	room_camera.setup(self, meta, room, camera, mask_cam)
	post = PostProcess.new()
	_add(post, "PostProcess")
	post.setup(self, meta, screen, world_vp, mask_vp)
	sounds = Soundscape.new()            # after the parts whose objects and state it listens to
	_add(sounds, "Soundscape")
	sounds.setup(self)
	sounds.start()
	music = Music.new()
	_add(music, "Music")
	music.setup(self)
	music.title()
	debug_menu = DebugMenu.new()
	_add(debug_menu, "DebugMenu")
	debug_menu.setup(self)
	demo = Demo.new()
	_add(demo, "Demo")
	if OS.has_feature("web"):
		# The pendant shadow is the only one, and its atlas is the expensive WebGL pass.
		# Half of 2048 is still soft at 480x270, and costs a quarter of the shadow fill.
		world_vp.positional_shadow_atlas_size = 1024
		world_vp.msaa_3d = Viewport.MSAA_DISABLED
		world_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN   # overlay.gd draws a pixel cursor instead
	demo.start_if_asked(self)


func _add(part: Node, name: String) -> void:
	part.name = name
	add_child(part)


func _process(delta: float) -> void:
	var step := delta * TICK
	clock += step
	_read_cursor()
	room_camera.update(delta)                     # pans; moves the close-up views; places the cameras
	intro.update(delta)                           # the opening, while it plays, takes the cameras over
	if ui.panel == "fiche":
		ui.microfiche.update(cursor, delta, _pan_keys())
	shutters.update()
	cabinet.update()
	ui.dialogue.update(clock, step)
	_check_dialogue_triggers()
	interactions.update()
	_drive_web_mask()
	var room_hover: bool = not landing_active and not intro.playing and ui.panel == "" and not ui.over_ui(cursor) and not ui.inventory.flying() \
			and active_view() == null
	picker.update(cursor, step, room_hover)
	ambience.update()
	weather.update(delta, clock)
	if not intro.playing:                         # the cabin's day starts once the player is in it
		leak.update(delta)
		water_filter.update(delta)
		reef_fixes.update(delta)
		climate.update(delta)
		salt_bag.update(delta)
		tank_water.update(delta)
		fish_health.update(delta)
		fix_reports.update()
	pendant.update()
	fish_tank.update()
	sounds.update(delta)
	post.update()
	ui.queue_redraw()


func _read_cursor() -> void:
	var raw: Vector2 = cursor_override if cursor_override != null else ui.get_global_mouse_position()
	beyond = Vector2(-1.0 if raw.x < 0.0 else (1.0 if raw.x >= W else 0.0),
			-1.0 if raw.y < 0.0 else (1.0 if raw.y >= H else 0.0))
	cursor = raw.clamp(Vector2.ZERO, Vector2(W - 1, H - 1))


# ---------------------------------------------------------------- input
## Controls (also in the README):
##   left click         use the UI, else the close-up view, else the room object under the cursor
##   right click        drop the held item; else step back one level (out of a zoom, a panel, a close-up)
##   Esc                drop the held item and go straight back to the room; in the room, pause
##   mouse wheel, - / = zoom the microfiche
##   J or L             open or close the cabin log
##   F9                 the debug menu
func _input(event: InputEvent) -> void:
	if not landing_active and event is InputEventMouseMotion:
		mouse_seen = true


func _unhandled_input(event: InputEvent) -> void:
	if landing_active:                   # start_menu.gd owns input until Start Game
		return
	if intro.playing:                    # the opening: click / Space / Enter for the next line, Esc skips it
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			click_at = clock
			ui.dialogue.skip_or_advance()
		elif event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				ui.dialogue.skip_or_advance()
			elif event.keycode == KEY_ESCAPE:
				intro.skip()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			click()
		else:
			ui.release_click(cursor)
			if ui.inventory.drag_released(cursor):
				click()                  # dropping a dragged item works like clicking with it held
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if debug_menu.open:
			debug_menu.open = false
		elif ui.dialogue.is_active():
			ui.dialogue.close()
		elif ui.inventory.held != null:
			ui.inventory.held = null
			UiSounds.play("back")
		else:
			back(false)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		ui.wheel(event.button_index == MOUSE_BUTTON_WHEEL_UP, cursor)
	elif event is InputEventKey and event.pressed and not event.echo:
		if debug_menu.open:
			debug_menu.key(event.keycode)
			return
		if ui.dialogue.is_active():
			if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				ui.dialogue.skip_or_advance()
				return
			elif event.keycode == KEY_ESCAPE:
				ui.dialogue.close()
				return
		match event.keycode:
			KEY_ESCAPE:
				if ui.inventory.held != null:
					UiSounds.play("back")
				ui.inventory.held = null
				if ui.panel != "" or active_view() != null:
					back(true)
				else:
					pause_menu.open_pause()
			KEY_F9:
				debug_menu.toggle()
			KEY_J, KEY_L:
				_toggle_log()
			KEY_MINUS, KEY_KP_SUBTRACT:
				if ui.panel == "fiche":
					ui.microfiche.zoom_by(-1, cursor)
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				if ui.panel == "fiche":
					ui.microfiche.zoom_by(1, cursor)


## Leave the title screen (called by start_menu.gd). The cabin behind it is already live, so
## nothing reloads: the UI appears and input starts reaching the game.
func start_game() -> void:
	landing_active = false
	game_started_at = clock
	ui.visible = true
	screen.material.set_shader_parameter("landing_amount", 0.0)
	mouse_seen = false
	room_camera.hold_edge()
	picker.hover = ""
	picker.hover_t = 0.0
	if not skip_intro_help and not suppress_auto_dialogue and intro.start():
		return                           # music, the how-to card and the day wait for intro_done()
	music.start_game()
	if not skip_intro_help and not suppress_auto_dialogue:
		pause_menu.open_intro_help()


## the opening has ended (intro/intro.gd): into the cabin, as start_game() would have gone
func intro_done() -> void:
	game_started_at = clock
	music.start_game()
	room_camera.hold_edge()
	pause_menu.open_intro_help()


## J or L, from the room or a close-up. A map or another panel keeps the key; Esc leaves that first.
func _toggle_log() -> void:
	if ui.panel == "journal":
		ui.close_panel()
	elif ui.panel == "":
		ui.open_panel("journal", clock)
		UiSounds.play("click")


## On the web, re-render MaskVP whenever the camera, doors, or room visibility change so
## post.gdshader's toon-band mask (m.b) never goes stale in close-ups or during sweeps.
## CPU readback (picker.refresh_mask) is throttled to every other frame and skipped when room hover
## is inactive to avoid WebGL pipeline stalls.
func _drive_web_mask() -> void:
	if not OS.has_feature("web"):
		picker.refresh_mask = true
		return
	_web_frame += 1
	var looking: bool = not landing_active and ui.panel == "" and active_view() == null and not ui.dialogue.is_active() and not pendant.busy()
	if _mask_wait and looking and _web_frame % 2 == 0:
		picker.refresh_mask = true
		_mask_wait = false
	else:
		picker.refresh_mask = false

	var vis := _room_vis_mask()
	var bag_pose: float = leak._bag_pose()
	var left_edge := camera.position.x - camera.size * 0.5
	var right_edge := camera.position.x + camera.size * 0.5
	var window_in_view := left_edge < 0.5 and right_edge > -3.8
	var animating := (window_in_view and ((leak.leaking() and weather.rain() > 0.05) \
			or (water_filter.running() and water_filter.jug_here and water_filter.fill < 1.0))) \
			or pendant.busy() or left_edge < -4.5
	var dirty := not camera.transform.is_equal_approx(_mask_cam_xform) or not is_equal_approx(camera.size, _mask_cam_size)
	dirty = dirty or not is_equal_approx(shutters.value, _shutter_seen) or not is_equal_approx(cabinet.value, _cabinet_seen)
	dirty = dirty or not is_equal_approx(bag_pose, _bag_seen) or vis != _mask_vis_seen or animating
	if dirty:
		_mask_cam_xform = camera.transform
		_mask_cam_size = camera.size
		_shutter_seen = shutters.value
		_cabinet_seen = cabinet.value
		_bag_seen = bag_pose
		_mask_vis_seen = vis
		mask_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_mask_wait = true
	else:
		mask_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _room_vis_mask() -> int:
	var mask := 1 if GameState.flag("radio_fixed") else 0
	mask |= (1 << 1) if water_filter.running() else 0
	mask |= (1 << 2) if leak.level > 0.02 else 0
	mask |= (1 << 3) if water_filter.fill > 0.02 else 0
	mask |= mini(int(salt_bag.cake / 0.25), 3) << 4
	var bit := 1 << 6
	for g in picker.groups.values():
		if g and g.visible:
			mask |= bit
		bit <<= 1
	return mask


func _on_radio_view_entered() -> void:
	if not GameState.flag("radio_fixed"):
		interactions.inspect_broken_radio()      # its monologue; the repair slots show meanwhile


func _apply_radio_mesh_state(fixed: bool) -> void:
	for n in meta.start_hidden:
		var node := room.find_child(n, true, false)
		if node:
			node.visible = fixed
	for broken_part in ["radio_speaker_hole", "radio_wire_red", "radio_wire_yel"]:
		var node := room.find_child(broken_part, true, false)
		if node:
			node.visible = not fixed


func _check_dialogue_triggers() -> void:
	var radio_fixed := GameState.flag("radio_fixed")
	if radio_fixed != _radio_was_fixed:
		_radio_was_fixed = radio_fixed
		_apply_radio_mesh_state(radio_fixed)
		if radio_fixed:
			ui.dialogue.arm_radio_chatter(clock, true)
			if not landing_active and not suppress_auto_dialogue and not ui.dialogue.is_active():
				ui.dialogue.start("radio_repaired")

	if landing_active or suppress_auto_dialogue or intro.playing:
		return

	# 1. Intro dialogue shortly after starting
	if not intro_triggered and clock - game_started_at >= 12.0:
		intro_triggered = true
		ui.dialogue.start("intro_wake")

	# 2. Water running in under the window: once the waking thoughts are done, point it out
	#    (a red ! then marks the sandbags until the bag is back in the hole)
	if intro_triggered and leak.leaking() and not GameState.flag("dlg_leak_seen") and clock - game_started_at >= 36.0 \
			and not ui.dialogue.is_active() and ui.panel == "" and active_view() == null:
		ui.dialogue.start("leak_noticed")

	# 2b. The first thing picked up that goes into a recipe: point the player at the workbench
	if not GameState.flag("dlg_craft_hint_seen") and _holding_ingredient() and not ui.dialogue.is_active() \
			and ui.panel == "" and active_view() == null and not ui.inventory.flying() and not pendant.busy():
		ui.dialogue.start("craft_hint")

	# 3. The tutorial's wrap-up, once every stop is done and the player is back in the room
	if not GameState.flag("dlg_tutorial_complete_seen") and interactions.tutorial_done() \
			and not ui.dialogue.is_active() and ui.panel == "" and active_view() == null:
		ui.dialogue.start("tutorial_complete")

	# 4. Room scan tracking: visiting left wall and right wall
	if not radio_hint_triggered:
		if room_camera.x <= room_camera.CAM_MIN + 0.6:
			scanned_left = true
		if room_camera.x >= room_camera.CAM_MAX - 0.6:
			scanned_right = true

		var can_trigger_hint: bool = scanned_left and scanned_right and not ui.dialogue.is_active() \
				and ui.panel == "" and active_view() == null
		if can_trigger_hint:
			radio_hint_triggered = true
			if not GameState.flag("radio_fixed") and not GameState.flag("inspected_radio"):
				ui.dialogue.start("hint_use_radio")


## the inventory has something the workbench can craft with (an ingredient in crafting.gd's RECIPES)
func _holding_ingredient() -> bool:
	for it: ItemData in InventoryManager.inventory.items:
		for need: Array in Crafting_.RECIPES.values():
			if it.id in need:
				return true
	return false


## a left click: the UI gets it first, then an open close-up view, then the room
func click() -> void:
	click_at = clock
	ui.ripple(cursor, clock)
	if ui.handle_click(cursor):
		return
	if active_view() != null:
		active_view().click(cursor, ui.inventory.held)   # the view's listeners decide what a click does
		return
	if pendant.busy():                                   # lights out: the night is running
		return
	var held: ItemData = ui.inventory.held
	if held != null:
		ui.inventory.held = null                         # back to its slot unless the use consumes it
		if picker.hover != "":
			interactions.use_item(held, picker.hover)
		return
	interactions.click(picker.hover)


## Esc / right-click / BACK: close the panel, or leave the close-up view. Right-click (full = false)
## only steps back one level, e.g. out of a zoomed microfiche; Esc (full = true) closes it outright.
func back(full := true) -> void:
	if ui.dialogue.is_active():
		ui.dialogue.close()
	elif ui.panel == "fiche" and not full and ui.microfiche.zoomed():
		ui.microfiche.leave_detail()
		UiSounds.play("tick")
	elif ui.panel == "journal" and not full and ui.journal.can_step_back():
		ui.journal.step_back()
		UiSounds.play("tick")
	elif ui.panel != "":
		ui.close_panel()
	else:
		for v in views:                  # silent: leaving a close-up is the room, not UI
			v.exit(clock)


## the close-up view that owns the screen (opening, open or closing), or null in the room
func active_view() -> Node:
	for v in views:                      # one being opened wins over one still easing out
		if v.open:
			return v
	for v in views:
		if v.active():
			return v
	return null


## true for a moment after a click (the cursor sinks in, the hover outline thickens)
func clicking() -> bool:
	return clock - click_at < 4.0


## WASD / arrows as a direction, for panning inside panels
func _pan_keys() -> Vector2:
	var k := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		k.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		k.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		k.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		k.y += 1
	return k
