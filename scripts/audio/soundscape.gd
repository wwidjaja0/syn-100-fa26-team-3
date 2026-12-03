extends Node
## The room's sounds: what's running makes a steady loop, and things the player does make a one-shot.
## The files are audio/*.ogg, synthesized by pipeline/audio/make_audio.py (its functions say what each
## sound is made of). Everything plays on the SFX bus, so the settings' SFX slider covers it.
##
##   LOOPS (update() sets each one's volume from the game every frame, easing toward it)
##     rain          the window, while it rains (weather.rain()). Through shut shutters it's quieter
##                   and muffled (a low-pass on its bus); open, it's the full hiss and patter.
##     wind          the window, with the storm (the weather's `storm`), muffled the same way
##     leak          the hole under the window, while it's open and it rains
##     filter_hum    the UV purifier, while it runs
##     aquarium      the reef tank's pump and water, always
##     bubbles       the tank, while the battery aerator runs
##     lantern       the pressure lantern's hiss, until it's put out
##     radio_static  the ham radio's open channel, under a transmission
##   ONE-SHOTS (play(), from the parts that do the thing)
##     thunder1/2    a lightning strike (weather.gd's `struck`), a moment after the flash
##     drip          a drop from the purifier into the jerrycan (water_filter.gd's `dripped`); higher
##                   as the can fills, as a filling bottle sounds
##     squelch_tail  a transmission ends (the squelch opening is UiSounds' "radio_in")
##     shutters, sandbag, chain, cabinet_open / cabinet_close, pour, plop, clunk, scoop
##
## Where a sound is matters: each source sits at an object in the room, and its loudness and pan
## follow where that object is on screen. Off to one side it pans that way and fades the further off
## it is; in a close-up it is louder (the camera is closer). Each source has its own bus (made here,
## sending to SFX) with a panner on it. The web build plays sounds without bus effects, so there they
## don't pan or muffle, but the volumes still follow.

const SOURCES := {                      # name -> [object it sits at, loudness in dB at full]
	"rain": ["window", -1.0],
	"wind": ["window", -6.0],
	"leak": ["sandbags", -8.0],
	"filter_hum": ["filter", -17.0],
	"aquarium": ["tank", -14.0],
	"bubbles": ["tank", -10.0],
	"lantern": ["lantern", -18.0],
	"radio_static": ["radio", -24.0],
}
const ONE_SHOTS := {                    # name -> loudness in dB
	"thunder1": -5.0, "thunder2": -5.0, "drip": -16.0, "squelch_tail": -12.0,
	"shutters": -8.0, "sandbag": -6.0, "chain": -10.0, "cabinet_open": -9.0, "cabinet_close": -9.0,
	"pour": -9.0, "plop": -9.0, "clunk": -8.0, "scoop": -10.0,
}
const EASE := 3.0                       # per second: how fast a loop's volume follows its target
const MUFFLED_HZ := 700.0               # the window's low-pass with the shutters shut...
const OPEN_HZ := 14000.0                # ... and open
const SHUT_LEVEL := 0.45                # the rain and wind through shut shutters
const TITLE_LEVEL := 0.6                # the room behind the title screen
const NIGHT_LEVEL := 0.35               # everything but the weather, while the screen is black
const ONE_SHOT_BUSES := 4               # one-shots round-robin over this many panned buses
const OFF_SCREEN_FADE := 0.8            # loudness lost per screen-width a source is off screen
const MIN_FAR := 0.2                    # ... down to this
const CLOSE_MAX := 1.8                  # loudness gain at most, in a close-up

var levels := {}                        # name -> its current linear volume (0..1), for the demo log

var _main: Node
var _players := {}                      # loop name -> AudioStreamPlayer
var _buses := {}                        # loop name -> bus index
var _streams := {}                      # one-shot name -> AudioStream
var _shot_players: Array[AudioStreamPlayer] = []
var _shot_buses: Array[int] = []
var _next_shot := 0
var _points := {}                       # object name -> its world position
var _window_lowpass: AudioEffectLowPassFilter
var _radio_was_talking := false
var _thunder_at := -1.0                 # seconds on the clock when a heard strike's thunder arrives
var _thunder_gain := 1.0
var _seconds := 0.0


func setup(main: Node) -> void:
	_main = main
	process_mode = Node.PROCESS_MODE_ALWAYS             # loops carry on under the pause menu
	for name: String in SOURCES:
		var bus := _make_bus("Room " + name)
		if SOURCES[name][0] == "window":
			if _window_lowpass == null:
				_window_lowpass = AudioEffectLowPassFilter.new()
				_window_lowpass.cutoff_hz = MUFFLED_HZ
			AudioServer.add_bus_effect(bus, _window_lowpass)
		var p := AudioStreamPlayer.new()
		var stream: AudioStream = load("res://audio/%s.ogg" % name)
		stream.loop = true
		p.stream = stream
		p.bus = AudioServer.get_bus_name(bus)
		p.volume_db = -80.0
		add_child(p)
		_players[name] = p
		_buses[name] = bus
		levels[name] = 0.0
	for name: String in ONE_SHOTS:
		_streams[name] = load("res://audio/%s.ogg" % name)
	for i in ONE_SHOT_BUSES:
		var bus := _make_bus("Room shot %d" % i)
		var p := AudioStreamPlayer.new()
		p.bus = AudioServer.get_bus_name(bus)
		add_child(p)
		_shot_players.append(p)
		_shot_buses.append(bus)
	_find_points()
	main.weather.struck.connect(_on_struck)
	main.water_filter.dripped.connect(_on_dripped)


## start the loops (main.gd, once the room is set up). They run all the time, silent when idle, so
## a sound coming back picks up mid-loop instead of restarting.
func start() -> void:
	for p: AudioStreamPlayer in _players.values():
		p.play(randf() * p.stream.get_length())


## a one-shot at an object in the room (an object group's name, or "" for no place). pitch 1 as made.
func play(name: String, at := "", pitch := 1.0, gain := 1.0) -> void:
	if not _streams.has(name):
		return
	var i := _next_shot
	_next_shot = (_next_shot + 1) % ONE_SHOT_BUSES
	var p := _shot_players[i]
	var where := _where(at) if at != "" else Vector2(1.0, 0.0)
	_pan(_shot_buses[i], where.y)
	p.stream = _streams[name]
	p.pitch_scale = pitch
	p.volume_db = ONE_SHOTS[name] + linear_to_db(maxf(where.x * gain, 0.001))
	p.play()


## per frame, from main.gd. delta in seconds (real time: it eases the volumes).
func update(delta: float) -> void:
	_seconds += delta
	var m := _main
	var weather = m.weather
	var open: float = clampf(m.shutters.value, 0.0, 1.0)
	var rain: float = weather.rain()
	var storm: float = weather._now.get("storm", 0.0)
	var through := lerpf(SHUT_LEVEL, 1.0, open)
	if _window_lowpass:
		_window_lowpass.cutoff_hz = MUFFLED_HZ * pow(OPEN_HZ / MUFFLED_HZ, open * open)
	var radio_talking: bool = m.ui.dialogue != null and m.ui.dialogue.is_radio_talking()
	var target := {
		"rain": pow(rain, 0.7) * through,
		"wind": clampf(storm * 0.9 + rain * 0.15, 0.0, 1.0) * through,
		"leak": sqrt(rain) if m.leak.leaking() and rain > 0.05 else 0.0,
		"filter_hum": 1.0 if m.water_filter.running() else 0.0,
		"aquarium": 1.0,
		"bubbles": 1.0 if m.reef_fixes.aerator == "running" else 0.0,
		"lantern": 1.0 if m.reef_fixes.lantern_lit else 0.0,
		"radio_static": 1.0 if radio_talking else 0.0,
	}
	var room_level := TITLE_LEVEL if m.landing_active else 1.0
	var night: float = 1.0 - (1.0 - NIGHT_LEVEL) * m.pendant.blackout()
	var k := 1.0 - exp(-EASE * delta)
	var intro: bool = m.intro.playing
	if intro:                                    # the opening: its scene's weather, not the room
		var outside: Dictionary = m.intro.sound_levels()
		for name: String in target:
			target[name] = outside.get(name, 0.0)
		room_level = 1.0
		night = 1.0
		if _window_lowpass:
			_window_lowpass.cutoff_hz = OPEN_HZ
	for name: String in SOURCES:
		var where := Vector2(1.0, 0.0) if intro else _where(SOURCES[name][0])
		var goal: float = target[name] * where.x * room_level
		if SOURCES[name][0] != "window":
			goal *= night
		levels[name] = lerpf(levels[name], goal, k)
		_players[name].volume_db = SOURCES[name][1] + linear_to_db(maxf(levels[name], 0.0001))
		_pan(_buses[name], where.y)
	if radio_talking != _radio_was_talking:
		if not radio_talking:
			play("squelch_tail", "radio")
		_radio_was_talking = radio_talking
	if _thunder_at >= 0.0 and _seconds >= _thunder_at:
		_thunder_at = -1.0
		play("thunder1" if randf() < 0.5 else "thunder2", "window", randf_range(0.85, 1.1), _thunder_gain * through)


## lightning: its thunder comes a moment later, the further off the quieter (weather.gd)
func _on_struck() -> void:
	var distance := randf()
	_thunder_at = _seconds + lerpf(0.3, 2.5, distance)
	_thunder_gain = lerpf(1.0, 0.45, distance)


## a drop from the purifier into the jerrycan (water_filter.gd), higher as it fills
func _on_dripped(fill: float) -> void:
	play("drip", "jug", lerpf(0.9, 1.6, fill) * randf_range(0.97, 1.03))


## [loudness 0..CLOSE_MAX, pan -1..1] for a sound at an object, from where it is on screen
func _where(at: String) -> Vector2:
	var cam: Camera3D = _main.camera
	if not _points.has(at):
		return Vector2(1.0, 0.0)
	var p := cam.unproject_position(_points[at])
	var dx: float = (p.x - _main.W * 0.5) / (_main.W * 0.5)        # -1..1 across the screen
	var off := maxf(absf(dx) - 1.0, 0.0) / 2.0                   # screen widths off the edge
	var loud := maxf(1.0 - OFF_SCREEN_FADE * off, MIN_FAR)
	if off == 0.0:                                               # in view: louder the closer the camera
		loud *= clampf(sqrt(_main.room_camera._size / maxf(cam.size, 0.01)), 1.0, CLOSE_MAX)
	return Vector2(loud, clampf(dx * 0.5, -0.75, 0.75))


func _pan(bus: int, pan: float) -> void:
	var fx := AudioServer.get_bus_effect(bus, 0) as AudioEffectPanner
	if fx:
		fx.pan = pan


func _make_bus(name: String) -> int:
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, name)
	AudioServer.set_bus_send(bus, &"SFX")
	AudioServer.add_bus_effect(bus, AudioEffectPanner.new(), 0)
	return bus


## where each source sits: the middle of its object group (the window: the shutters'; the lantern:
## its light)
func _find_points() -> void:
	var groups: Dictionary = _main.picker.groups
	for at: String in ["sandbags", "filter", "tank", "radio", "jug", "shutters", "cabinet", "pendant", "salt",
			"battery", "battery2", "bench", "lantern"]:
		var g: Node3D = groups.get(at)
		if g == null:
			continue
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			var b := mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		if not first:
			_points[at] = box.get_center()
	if _points.has("shutters"):
		_points["window"] = _points["shutters"]
