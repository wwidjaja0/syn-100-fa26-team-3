extends Node
## The music, on the Music bus (the settings' Music slider). The tracks are audio/music_*.ogg,
## composed in pipeline/audio/make_audio.py (title_theme(), cabin_a(), ...):
##
##   music_title     "Ouroboros", the title screen: D minor going round on itself. Loops.
##   music_cabin_a   "Tide Log" and "Low Water", in the cabin. One plays through, then a quiet gap
##   music_cabin_b   (GAP_MIN..GAP_MAX seconds) lets the rain and the tank be heard, then the other.
##   music_night     lights out (the pendant's pull chain: room/pendant.gd calls night())
##   music_morning   the next morning fading in (morning())
##
## While anyone is talking (the dialogue box is up) the music dips by DUCK_DB. It keeps playing
## under the pause menu.

const TITLE_DB := -3.0
const CABIN_DB := -5.0
const STING_DB := -3.0
const DUCK_DB := -5.0
const FADE_IN := 2.5                    # seconds
const FADE_OUT := 3.0
const FIRST_GAP := 8.0                  # from the title fading out to the first cabin piece
const GAP_MIN := 40.0
const GAP_MAX := 90.0
const AFTER_MORNING := 25.0             # from the morning sting to the next piece
const CABIN := ["music_cabin_a", "music_cabin_b"]

var playing := ""                       # the track on _track ("" none), for the demo log

var _main: Node
var _track: AudioStreamPlayer
var _sting: AudioStreamPlayer
var _streams := {}
var _level := 0.0                       # the track's fade, 0..1
var _fade := 0.0                        # per second, + in / - out
var _base_db := CABIN_DB
var _next_at := -1.0                    # seconds: when the next cabin piece starts (-1: not waiting)
var _piece := 0
var _duck := 0.0
var _seconds := 0.0


func setup(main: Node) -> void:
	_main = main
	process_mode = Node.PROCESS_MODE_ALWAYS
	for name: String in ["music_title", "music_night", "music_morning"] + CABIN:
		_streams[name] = load("res://audio/%s.ogg" % name)
	(_streams.music_title as AudioStreamOggVorbis).loop = true
	_track = AudioStreamPlayer.new()
	_track.bus = &"Music"
	add_child(_track)
	_sting = AudioStreamPlayer.new()
	_sting.bus = &"Music"
	_sting.volume_db = STING_DB
	add_child(_sting)
	_track.finished.connect(_on_finished)
	_piece = randi() % CABIN.size()


## the title screen's theme (main.gd, at start-up)
func title() -> void:
	_play("music_title", TITLE_DB)


## the game has started: the title fades out, and the cabin's music begins after a pause
func start_game() -> void:
	_fade_out()
	_next_at = _seconds + FADE_OUT + FIRST_GAP


## lights out: whatever is playing fades, and the night's figure plays
func night() -> void:
	_fade_out(1.5)
	_next_at = -1.0
	_sting.stream = _streams.music_night
	_sting.play()


## the morning fades in
func morning() -> void:
	_sting.stream = _streams.music_morning
	_sting.play()
	_next_at = _seconds + AFTER_MORNING


func _process(delta: float) -> void:
	_seconds += delta
	_level = clampf(_level + _fade * delta, 0.0, 1.0)
	if _level <= 0.0 and _fade < 0.0 and _track.playing:
		_track.stop()
		playing = ""
	var talking: bool = _main != null and _main.ui.dialogue != null and _main.ui.dialogue.is_active()
	_duck = lerpf(_duck, 1.0 if talking else 0.0, 1.0 - exp(-4.0 * delta))
	_track.volume_db = _base_db + DUCK_DB * _duck + linear_to_db(maxf(_level, 0.0001))
	_sting.volume_db = STING_DB + DUCK_DB * _duck
	if _next_at >= 0.0 and _seconds >= _next_at and not _track.playing and not _main.landing_active:
		_next_at = -1.0
		_play(CABIN[_piece], CABIN_DB)
		_piece = (_piece + 1) % CABIN.size()


func _play(name: String, db: float) -> void:
	_track.stream = _streams[name]
	_base_db = db
	_level = 0.0
	_fade = 1.0 / FADE_IN
	_track.play()
	playing = name


func _fade_out(seconds := FADE_OUT) -> void:
	_fade = -1.0 / seconds


## a cabin piece ended on its own: wait a while, then the next
func _on_finished() -> void:
	playing = ""
	if not _main.landing_active and not _main.pendant.busy():
		_next_at = _seconds + randf_range(GAP_MIN, GAP_MAX)
