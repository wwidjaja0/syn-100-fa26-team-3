extends Node
## The opening: the world outside, in 3D, while the monologue tells how it came to this. main.gd
## creates it as `main.intro`; start_game() plays it (unless the demo or a test skips it), and the
## game proper (the how-to card, then the cabin's own thoughts) starts when it ends.
##
## BEATS is the timeline. Each beat is a shot in one of intro_world.gd's scenes: where the camera
## moves from and to, the light, the weather, and the story's changes (the reef bleaching, the city
## drowning, the dawn). A beat may carry one line of data/dialogue.json's "intro_story", shown in the
## usual dialogue box; it lasts until that line has been read (it moves on by itself, or on a click /
## Space / Enter) and at least its "hold" seconds. A beat without a line is a silent shot of "hold"
## seconds. Going to another scene dips to black; in the same scene the camera glides on. Esc skips
## the whole intro. The cabin log gets the monologue whole when the intro starts.
##
## While the intro plays, both cameras (the picture and the object mask) switch to a perspective
## lens out at the scene, the room's directional light is off, the world environment's background
## and ambient light are the beat's, the soundscape plays the scene's weather instead of the room,
## and the cabin's simulations and monologues wait (main.gd), so the day doesn't start until the
## player is inside.

const IntroWorld := preload("res://scripts/intro/intro_world.gd")
const Px := preload("res://scripts/ui/pixel_draw.gd")

const STORY := "intro_story"
const STORY_FLAG := "dlg_intro_story_seen"   # its once_flag: played this game
const FADE_OUT := 0.45                  # seconds to black between scenes...
const FADE_IN := 0.7                    # ... and back
const GLIDE := 2.0                      # seconds to glide onto the next shot in the same scene
const MOVE := 10.0                      # seconds a shot's camera move takes (a silent one: its hold)
const READ_HOLD := 1.6                  # seconds a typed-out line stays before moving on...
const READ_PER_CHAR := 0.025            # ... plus this per character
const END_HOLD := 0.6                   # after the last beat, before the dip into the cabin
const FAR := 420.0

# shared looks
const OCEAN_LIGHT := {"light": Vector3(0, -0.45, 1), "light_col": Color(1.0, 0.8, 0.55), "energy": 2.2,
		"ambient": Color(0.4, 0.34, 0.36), "bg": Color(0.25, 0.3, 0.38), "sound": {"wind": 0.25}}
const REEF_LIGHT := {"light": Vector3(0.2, -1, -0.3), "light_col": Color(0.75, 0.95, 1.0), "energy": 2.2,
		"ambient": Color(0.2, 0.4, 0.48), "bg": Color(0.02, 0.08, 0.18), "sound": {"bubbles": 0.6, "aquarium": 0.5}}
const STORM_LIGHT := {"light": Vector3(0.3, -0.8, -0.5), "light_col": Color(0.55, 0.65, 0.85), "energy": 0.9,
		"ambient": Color(0.14, 0.17, 0.26), "bg": Color(0.05, 0.06, 0.1), "rain": true, "storm": true,
		"sound": {"rain": 0.9, "wind": 0.8}}
const NIGHT_LIGHT := {"light": Vector3(0.3, -0.5, -0.8), "light_col": Color(0.6, 0.72, 1.0), "energy": 1.2,
		"ambient": Color(0.14, 0.15, 0.26), "bg": Color(0.02, 0.02, 0.05), "rain": true,
		"sound": {"rain": 0.7, "wind": 0.6}}
const DAWN_LIGHT := {"light": Vector3(-0.26, -0.2, 0.95), "light_col": Color(1.0, 0.75, 0.5), "energy": 2.2,
		"ambient": Color(0.38, 0.33, 0.36), "bg": Color(0.3, 0.25, 0.25), "sound": {"wind": 0.25}}

## the timeline. Positions are in the scene's own space (intro_world.gd), "light" the direction the
## light shines, colours linear. A key ending in _to is where that value ends up over the shot.
## "look" (the camera's target) eases to look_to; light/ambient/etc. come from the shared looks
## above ("set") unless the beat overrides them. line: an intro_story line; hold: seconds at least.
## bleach / drown / dawn: seconds those changes take; drowned / dawned: already happened.
const BEATS := [
	{"set": OCEAN_LIGHT, "scene": "ocean", "hold": 4.5, "from": Vector3(-3, 0.9, 12), "to": Vector3(-1.5, 1.2, 8.5),
		"look": Vector3(-2, 2.5, -60), "look_to": Vector3(0, 3, -60), "fov": 52.0},
	{"set": OCEAN_LIGHT, "scene": "ocean", "line": 0, "from": Vector3(-1.5, 1.2, 8.5), "to": Vector3(1, 2.0, 3),
		"look": Vector3(0, 3, -60), "fov": 52.0},
	{"set": REEF_LIGHT, "scene": "reef", "line": 1, "from": Vector3(-8, 2.8, 7.5), "to": Vector3(3, 2.3, 6),
		"look": Vector3(-4, 1.0, -3), "look_to": Vector3(4, 1.0, -3), "fov": 55.0},
	{"scene": "city", "line": 2, "from": Vector3(-15, 2.5, 25), "to": Vector3(-6, 3.5, 21), "look": Vector3(-3, 6, -6),
		"look_to": Vector3(2, 6.5, -6), "fov": 52.0,
		"light": Vector3(0.45, -0.5, -0.75), "light_col": Color(1.0, 0.78, 0.55), "energy": 2.2,
		"ambient": Color(0.36, 0.3, 0.3), "bg": Color(0.2, 0.15, 0.13), "sound": {"wind": 0.35}},
	{"set": REEF_LIGHT, "scene": "reef", "line": 3, "hold": 7.0, "bleach": 7.0, "from": Vector3(3, 2.1, 5.5),
		"to": Vector3(0, 3.4, 9.5), "look": Vector3(2, 1.0, -3), "look_to": Vector3(0, 1.2, -3), "fov": 55.0,
		"energy_to": 1.3, "ambient_to": Color(0.28, 0.3, 0.22), "sound": {"bubbles": 0.25, "aquarium": 0.4}},
	{"set": STORM_LIGHT, "scene": "city", "hold": 6.0, "drown": 5.0, "from": Vector3(-6, 6, 28), "to": Vector3(-1, 6.3, 23),
		"look": Vector3(-2, 4, -4), "look_to": Vector3(0, 4.5, -4), "fov": 52.0},
	{"set": STORM_LIGHT, "scene": "city", "line": 4, "drowned": true, "snake_at": 0.8, "from": Vector3(-1, 6.3, 23),
		"to": Vector3(0, 6, 15.5), "look": Vector3(0, 4.5, -4), "look_to": Vector3(0, 5.8, 7), "fov": 52.0},
	{"set": NIGHT_LIGHT, "scene": "cabins", "line": 5, "from": Vector3(-9, 9, 15), "to": Vector3(4, 8, 12),
		"look": Vector3(-2, 6, -30), "look_to": Vector3(2, 5, -30), "fov": 55.0, "light": Vector3(0.3, -0.35, 0.9)},
	{"scene": "globe", "line": 6, "from": Vector3(0, 0.5, 17), "to": Vector3(0, 0.8, 13.5), "look": Vector3(0, -0.9, 0),
		"fov": 45.0, "light": Vector3(-0.55, -0.25, -0.8), "light_col": Color(1.0, 0.95, 0.85), "energy": 2.0,
		"ambient": Color(0.16, 0.16, 0.24), "bg": Color(0.01, 0.01, 0.03), "sound": {"radio_static": 0.35}},
	{"set": NIGHT_LIGHT, "scene": "summit", "hold": 4.0, "storm": true, "from": Vector3(22, 9, 32), "to": Vector3(16, 8, 24),
		"look": Vector3(0, 5.6, 0), "fov": 50.0, "sound": {"rain": 0.85, "wind": 0.75}},
	{"set": NIGHT_LIGHT, "scene": "summit", "line": 7, "storm": true, "from": Vector3(16, 8, 24), "to": Vector3(11, 8.5, 19),
		"look": Vector3(0, 5.6, 0), "fov": 50.0},
	{"set": NIGHT_LIGHT, "scene": "summit", "line": 8, "from": Vector3(5.5, 7.4, 8.5), "to": Vector3(3.4, 7.1, 6.4),
		"look": Vector3(0, 6.7, 0), "fov": 50.0, "sound": {"rain": 0.5, "wind": 0.4}},
	{"set": DAWN_LIGHT, "scene": "summit", "line": 9, "hold": 7.0, "dawn": 7.0, "from": Vector3(7, 7.6, 11),
		"to": Vector3(13, 9.5, 19), "look": Vector3(0, 6.6, 0), "look_to": Vector3(8, 5, -30), "fov": 50.0,
		"energy": 0.8, "energy_to": 2.2, "ambient": Color(0.14, 0.15, 0.26), "ambient_to": Color(0.38, 0.33, 0.36)},
	{"set": DAWN_LIGHT, "scene": "summit", "hold": 3.5, "dawned": true, "from": Vector3(13, 9.5, 19), "to": Vector3(17, 10.5, 25),
		"look": Vector3(8, 5, -30), "look_to": Vector3(12, 4, -60), "fov": 50.0},
]

var playing := false
var auto_advance := true                # the demo turns it off to hold each line
var world: Node                         # intro_world.gd
var fade := 0.0                         # 0..1 to black, for the post shader

var _main: Node
var _light: DirectionalLight3D
var _env: Environment
var _saved_env := {}
var _hidden_lights: Array = []
var _lines: Array = []                  # intro_story's lines
var _entry := {}                        # intro_story itself
var _beat := -1                         # the beat on screen
var _beat_t := 0.0                      # seconds into it
var _said := false                      # its line has been put up
var _read_t := 0.0
var _seconds := 0.0
var _state := ""                        # "in", "show", "out" (to the next scene), "end" (to the cabin)
var _state_t := 0.0
var _glide_from := Transform3D()
var _cam := Transform3D()               # where the intro put the cameras last frame (room_camera.gd moves them first)
var _glide_t := 1.0
var _next_strike := 0.0


## build the scenes before room_materials.gd styles the room (main.gd's _ready)
func setup(main: Node, room: Node3D, meta: Dictionary) -> void:
	_main = main
	world = IntroWorld.new()
	world.name = "IntroWorld"
	add_child(world)
	world.setup(main, room, meta)
	_light = DirectionalLight3D.new()
	_light.name = "IntroLight"
	_light.shadow_enabled = false
	_light.visible = false
	world.root.add_child(_light)
	_env = main.world_vp.get_node("WorldEnvironment").environment


## a beat's value: its own, else its shared look's, else the default
func _val(b: Dictionary, key: String, default: Variant = null) -> Variant:
	if b.has(key):
		return b[key]
	return (b.get("set", {}) as Dictionary).get(key, default)


## start it (main.start_game). False if it has been seen this game.
func start() -> bool:
	_entry = _main.ui.dialogue.entry(STORY)
	var seen: String = _entry.get("once_flag", "dlg_seen_" + STORY)
	if _entry.is_empty() or GameState.flag(seen):
		return false
	GameState.set_flag(seen)
	var logged := _entry.duplicate()
	logged["id"] = STORY
	GameState.add_log(logged)            # the whole monologue goes in the cabin log at once
	_lines = _entry.get("lines", [])
	playing = true
	world.root.visible = true
	world.full_light()
	_light.visible = true
	_saved_env = {"bg": _env.background_color, "ambient": _env.ambient_light_color, "energy": _env.ambient_light_energy}
	_hidden_lights.clear()
	for l in _main.get_node("WorldVP/Lights").get_children():
		if l is DirectionalLight3D and l.visible:
			l.visible = false
			_hidden_lights.append(l)
	for cam: Camera3D in [_main.camera, _main.mask_cam]:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.far = FAR
	_seconds = 0.0
	_glide_t = 1.0
	_show_beat(0)
	_state = "in"
	_state_t = 0.0
	fade = 1.0
	return true


## Esc: straight to the cabin
func skip() -> void:
	if not playing or _state == "end":
		return
	_main.ui.dialogue.close()
	_state = "end"
	_state_t = 0.0


## per frame, after room_camera.gd has placed the cameras for the room (main.gd)
func update(delta: float) -> void:
	if not playing:
		return
	_seconds += delta
	_beat_t += delta
	_state_t += delta
	var box = _main.ui.dialogue
	if auto_advance and box.is_active() and box.line_typed():   # a read line moves on by itself
		_read_t += delta
		if _read_t >= READ_HOLD + READ_PER_CHAR * String(box.lines[box.current_line_idx]).length():
			_read_t = 0.0
			box.skip_or_advance()
	match _state:
		"in":
			fade = 1.0 - clampf(_state_t / FADE_IN, 0.0, 1.0)
			if _state_t >= FADE_IN:
				_state = "show"
		"show":
			fade = 0.0
			_say()
			if beat_done():
				if _beat + 1 >= BEATS.size():
					if _state_t >= END_HOLD:     # (_state_t counts from the last beat being done)
						_state = "end"
						_state_t = 0.0
				elif BEATS[_beat + 1].scene == BEATS[_beat].scene:
					_glide_from = _cam
					_glide_t = 0.0
					_show_beat(_beat + 1)
				else:
					_state = "out"
					_state_t = 0.0
			else:
				_state_t = 0.0
		"out":
			fade = clampf(_state_t / FADE_OUT, 0.0, 1.0)
			if _state_t >= FADE_OUT:
				_show_beat(_beat + 1)
				_state = "in"
				_state_t = 0.0
		"end":
			fade = maxf(fade, clampf(_state_t / FADE_OUT, 0.0, 1.0))
			if _state_t >= FADE_OUT:
				_finish()
				return
	_place_camera(delta)
	_animate(delta)


## the beat on screen has had its line read and its hold
func beat_done() -> bool:
	var b: Dictionary = BEATS[_beat]
	if _beat_t < b.get("hold", 0.0):
		return false
	return not b.has("line") or (_said and not _main.ui.dialogue.is_active())


## put the beat's line up, once the picture is there
func _say() -> void:
	var b: Dictionary = BEATS[_beat]
	if _said or not b.has("line"):
		return
	_said = true
	_read_t = 0.0
	_main.ui.dialogue.start_entry({"style": "monologue", "speaker": _entry.get("speaker", "INTERNAL MONOLOGUE"),
			"lines": [_lines[b.line]], "no_log": true})


func _show_beat(i: int) -> void:
	_beat = i
	_beat_t = 0.0
	_said = false
	var b: Dictionary = BEATS[i]
	for name: String in world.scenes:
		world.scenes[name].visible = name == b.scene
	world.rain_on = _val(b, "rain", false)
	world.show_snake(false)
	if b.scene == "reef":
		world.bleach(0.0)
	if b.scene == "city":
		world.drown(1.0 if b.get("drowned", false) else 0.0)
	if b.scene == "summit":
		world.dawn(1.0 if b.get("dawned", false) else 0.0)
	_next_strike = randf_range(1.0, 3.0)


func _place_camera(delta: float) -> void:
	var b: Dictionary = BEATS[_beat]
	var move: float = MOVE if b.has("line") else maxf(b.get("hold", MOVE), 0.1)
	var u := smoothstep(0.0, 1.0, clampf(_beat_t / move, 0.0, 1.0))
	if not b.has("line"):
		u = clampf(_beat_t / move, 0.0, 1.0)            # silent shots run on into the next at speed
	var pos: Vector3 = world.at(b.scene, (b.from as Vector3).lerp(b.to, u))
	var look: Vector3 = world.at(b.scene, (b.look as Vector3).lerp(b.get("look_to", b.look), u))
	var t := Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
	if _glide_t < 1.0:
		_glide_t = minf(_glide_t + delta / GLIDE, 1.0)
		t = _glide_from.interpolate_with(t, smoothstep(0.0, 1.0, _glide_t))
	_cam = t
	for cam: Camera3D in [_main.camera, _main.mask_cam]:
		cam.global_transform = t
		cam.fov = b.fov


## the light, the sky's ambient, the story's changes, the weather and the sound
func _animate(delta: float) -> void:
	var b: Dictionary = BEATS[_beat]
	var u := clampf(_beat_t / MOVE, 0.0, 1.0)
	if b.has("bleach"):
		world.bleach(_beat_t / b.bleach)
	if b.has("drown"):
		world.drown(smoothstep(0.0, 1.0, clampf(_beat_t / b.drown, 0.0, 1.0)))
	if b.has("snake_at"):
		world.show_snake(_beat_t >= b.snake_at)
	if b.has("dawn"):
		u = smoothstep(0.0, 1.0, clampf(_beat_t / b.dawn, 0.0, 1.0))
		world.dawn(u)
	if _val(b, "storm", false):
		_next_strike -= delta
		if _next_strike <= 0.0:
			_next_strike = randf_range(2.5, 5.0)
			world.strike()
			_main.sounds.play("thunder1" if randf() < 0.5 else "thunder2", "", randf_range(0.85, 1.1), 0.8)
	var flash: float = world.lightning
	var dir: Vector3 = (_val(b, "light") as Vector3).normalized()
	_light.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD),
			_light.global_position)
	_light.light_color = (_val(b, "light_col") as Color).lerp(Color(0.85, 0.9, 1.0), flash)
	var energy: float = _val(b, "energy")
	_light.light_energy = lerpf(energy, _val(b, "energy_to", energy), u) + flash * 3.0
	var ambient: Color = _val(b, "ambient")
	_env.ambient_light_color = ambient.lerp(_val(b, "ambient_to", ambient), u).lerp(Color(0.6, 0.65, 0.8), flash * 0.6)
	_env.ambient_light_energy = 1.0
	_env.background_color = _val(b, "bg")
	world.update(_seconds, delta, _cam.origin)


## the soundscape's loops while the intro shows (soundscape.gd), 0..1 each; the rest are silent
func sound_levels() -> Dictionary:
	if _beat < 0:
		return {}
	var levels: Dictionary = (_val(BEATS[_beat], "sound", {}) as Dictionary).duplicate()
	var quiet := 1.0 - fade
	for k in levels:
		levels[k] *= quiet
	return levels


## the overlay's part (overlay.gd draws it first): black bars top and bottom, the skip hint
func draw(canvas: CanvasItem) -> void:
	var w: float = _main.W
	var h: float = _main.H
	canvas.draw_rect(Rect2(0, 0, w, 18), Color.BLACK)
	canvas.draw_rect(Rect2(0, h - 18, w, 18), Color.BLACK)
	var hint := "ESC  SKIP"
	Px.text(canvas, hint, Vector2(w - 8 - Px.text_width(hint), 6), Px.GREY, Px.INK)


func _finish() -> void:
	playing = false
	world.root.visible = false
	world.rain_on = false
	_light.visible = false
	for l in _hidden_lights:
		l.visible = true
	_hidden_lights.clear()
	_env.background_color = _saved_env.bg
	_env.ambient_light_color = _saved_env.ambient
	_env.ambient_light_energy = _saved_env.energy
	for cam: Camera3D in [_main.camera, _main.mask_cam]:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.far = 40.0
	_state = ""
	fade = 0.0
	_main.intro_done()
