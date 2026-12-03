extends Node
## Autoload UiSounds: every UI sound (menus, inventory, map, BACK), on the SFX bus.
##
##     UiSounds.play("click")
##
## PLACEHOLDERS. There are no sound files yet, so each sound is built here at start-up: a few
## notes on a stepped triangle wave (the soft, hollow voice of an 8-bit console's triangle
## channel), faded in and out. To use real sounds, load them into `_streams` under the
## same names instead (e.g. `"click": preload("res://audio/ui_click.wav")`); nothing else changes.
##
## Only UI makes these sounds, and only when something is clicked or backed out of. Hovering is
## silent, and so is clicking an object in the room.
##
##   click   a button was pressed
##   back    a menu or the map closed, or a held item was put back (the X, Esc, right-click).
##           Leaving a close-up view (BACK) is silent, like entering one.
##   pick    an item was taken out of an inventory slot
##   tick    a slider moved a notch; the map zoomed a step
##   start   Start Game
##   radio_in  a radio transmission starts: the squelch opens (audio/squelch.ogg)
##   radio_static  a call comes in and waits to be answered: a squelch break (the same file)
## The room's own sounds (rain, the tank, the radio's hiss under a transmission, ...) are
## audio/soundscape.gd's, and the music is audio/music.gd's.
##
## Speech: syllables of made-up babble standing in for voice acting. Each character in
## data/dialogue.json has a "voice" (see add_voice), and the dialogue box calls speak(id) as
## letters appear (the radio's stations; the player keeps the typewriter's type_mono / type_radio).
## A "formant" voice is a buzzing glottal pulse at the voice's pitch through three vowel
## resonances, so each syllable sounds like a voiced vowel, sometimes led by a consonant hiss,
## gliding in pitch the way that speaker talks, then squeezed through a radio's band.
## Voices share one player, so each syllable cuts off the last.

const RATE := 22050
const VOICES := 4                       # sounds that can overlap
const TRIANGLE_STEPS := 8.0             # levels each side of zero in the triangle wave
const SMOOTHING := 0.35                 # 0..1: lower is duller (a one-pole low-pass)
const ATTACK := 90.0                    # samples to fade in over (~4 ms)
const RELEASE := 220.0                  # samples to fade out over (~10 ms)

var _streams := {}
var _volume_db := {}                    # sound -> dB, for the ones not made here (the blips are 0)
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _voices := {}                       # character id -> [AudioStreamWAV, ...], one per pitch step (and vowel)
var _consonant := {}                    # character id -> share of syllables led by a consonant
var _speech: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # the pause menu plays these while the game is paused
	_streams = {                                     # [[Hz, seconds], ...], loudness 0..1
		"click": _blip([[440.0, 0.035], [587.0, 0.06]], 0.45),
		"back": _blip([[523.0, 0.035], [392.0, 0.07]], 0.45),
		"pick": _blip([[587.0, 0.03], [784.0, 0.07]], 0.42),
		"tick": _blip([[659.0, 0.025]], 0.26),
		"start": _blip([[392.0, 0.07], [523.0, 0.07], [659.0, 0.07], [784.0, 0.18]], 0.45),
		"type_mono": _blip([[330.0, 0.018]], 0.42),
		"type_radio": _blip([[740.0, 0.014], [880.0, 0.014]], 0.40),
		"radio_in": _blip([[980.0, 0.025], [620.0, 0.03], [840.0, 0.04]], 0.30),
		"radio_static": _blip([[392.0, 0.04], [494.0, 0.05], [587.0, 0.09]], 0.18),
	}
	# the radio's squelch, made in pipeline/audio/make_audio.py: it opens as a transmission starts,
	# and breaks once as a call comes in and waits (the red ! on the radio)
	_streams["radio_in"] = load("res://audio/squelch.ogg")
	_streams["radio_static"] = load("res://audio/squelch.ogg")
	_volume_db = {"radio_in": -11.0, "radio_static": -13.0}
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_players.append(p)
	_speech = AudioStreamPlayer.new()
	_speech.bus = &"SFX"
	add_child(_speech)


func play(sound: String) -> void:
	if not _streams.has(sound):
		push_warning("UiSounds: no sound named '%s'" % sound)
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.volume_db = _volume_db.get(sound, 0.0)
	p.play()


## the vowels' first three resonances (Hz) for an adult man's voice; "formants" shifts them
const VOWELS := {
	"a": [730.0, 1090.0, 2440.0], "e": [530.0, 1840.0, 2480.0], "i": [270.0, 2290.0, 3010.0],
	"o": [570.0, 840.0, 2410.0], "u": [300.0, 870.0, 2240.0], "ae": [660.0, 1720.0, 2410.0],
	"uh": [520.0, 1190.0, 2390.0], "er": [490.0, 1350.0, 1690.0],
}


## build a character's speech blip. v (all optional):
##   pitch     Hz of the blip (default 220), the voice's middle
##   jitter    semitones the pitch may wander either way, picked per blip (0: one fixed note)
##   wave      "square", "triangle", "saw", or "formant" (speech-like, below)
##   every     letters per blip (dialogue_box.gd reads it)
##   duty      a square wave's high fraction: 0.5 round and full, 0.125 thin and nasal
##   length    seconds per blip
##   noise     0..1 hiss mixed in (radio static)
##   crush     hold every sample this many times: lower fidelity, a crunchy radio speaker
##   loudness  0..1
## "formant" voices also take:
##   vowels     which of VOWELS it says (a syllable each, picked at random)
##   formants   scales the resonances: under 1 a bigger, darker throat; over 1 a younger, brighter one
##   glide      semitones the pitch moves across a syllable (- settles down, measured; + lifts, uptalk)
##   vibrato    semitones of wobble, at 5.5 Hz
##   breath     0..1 air mixed into the buzz
##   consonant  0..1 share of syllables that start with a short hiss (s, t, sh)
##   radio      band-limit and roughen it like a transmission
##   grit       how hard the radio's speaker is driven (default 2.2): low is a clean line, high a crackly one
func add_voice(id: String, v: Dictionary) -> void:
	var jitter := int(v.get("jitter", 0))
	var pitch: float = v.get("pitch", 220.0)
	var steps: Array[AudioStreamWAV] = []
	for semis in range(-jitter, jitter + 1):
		var f := pitch * pow(2.0, semis / 12.0)
		if v.get("wave", "") == "formant":
			for vowel: String in v.get("vowels", ["a", "e", "o"]):
				steps.append(_formant_blip(f, vowel, v, false))
				if float(v.get("consonant", 0.0)) > 0.0:
					steps.append(_formant_blip(f, vowel, v, true))
		else:
			steps.append(_voice_blip(f, v))
	_voices[id] = steps
	_consonant[id] = float(v.get("consonant", 0.0))


func has_voice(id: String) -> bool:
	return _voices.has(id)


## one blip of a character's voice
func speak(id: String) -> void:
	if not _voices.has(id):
		return
	var steps: Array = _voices[id]
	var share: float = _consonant.get(id, 0.0)
	if share > 0.0:                      # formant voices alternate plain / consonant-led variants
		var want := 1 if randf() < share else 0
		steps = range(want, steps.size(), 2).map(func(i): return steps[i])
	_speech.stream = steps.pick_random()
	_speech.play()


## one syllable of a "formant" voice: a glottal buzz at freq through the vowel's resonances
func _formant_blip(freq: float, vowel: String, v: Dictionary, consonant: bool) -> AudioStreamWAV:
	var length: float = v.get("length", 0.12)
	var glide: float = v.get("glide", 0.0)
	var vibrato: float = v.get("vibrato", 0.0)
	var breath: float = v.get("breath", 0.05)
	var shift: float = v.get("formants", 1.0)
	var radio: bool = v.get("radio", false)
	var grit: float = v.get("grit", 2.2)
	var lead := 0.035 if consonant else 0.0               # the hiss before the vowel
	var count := int((length + lead) * RATE)
	var res: Array = []                                    # per formant: [a1, a2, gain, y1, y2]
	var gains := [1.0, 0.55, 0.25]
	var fs: Array = VOWELS.get(vowel, VOWELS.a)
	for k in 3:
		var f: float = fs[k] * shift
		var bw := 60.0 + 0.06 * f
		var r := exp(-PI * bw / RATE)
		res.append([2.0 * r * cos(TAU * f / RATE), -r * r, gains[k] * (1.0 - r), 0.0, 0.0])
	var hiss_f := 4200.0 if randf() < 0.5 else 2600.0       # s or sh
	var hr := exp(-PI * 1800.0 / RATE)
	var h1 := 0.0
	var h2 := 0.0
	var out := PackedFloat32Array()
	out.resize(count)
	var phase := 0.0
	var hp_in := 0.0
	var hp_out := 0.0
	var lp := 0.0
	var peak := 1e-6
	var lead_n := int(lead * RATE)
	for i in count:
		var s := 0.0
		if i < lead_n:                                     # the consonant: band of noise
			var x := randf_range(-1.0, 1.0)
			var y := (1.0 - hr) * x + 2.0 * hr * cos(TAU * hiss_f / RATE) * h1 - hr * hr * h2
			h2 = h1
			h1 = y
			s = y * 1.6 * sin(PI * float(i) / lead_n)
		else:
			var t := float(i - lead_n) / maxf(count - lead_n, 1)
			var semis := glide * t + vibrato * sin(TAU * 5.5 * (i - lead_n) / RATE)
			phase += freq * pow(2.0, semis / 12.0) / RATE
			if phase >= 1.0:
				phase -= 1.0
			# glottal pulse: a quick open-and-close each period, rich in harmonics, plus air
			var g := pow(sin(PI * minf(phase / 0.6, 1.0)), 2.0) if phase < 0.6 else 0.0
			var src := (g - 0.3) + breath * randf_range(-1.0, 1.0)
			for f in res:
				var y: float = f[2] * src + f[0] * f[3] + f[1] * f[4]
				f[4] = f[3]
				f[3] = y
				s += y
			# a syllable swells and falls away, not a click
			s *= minf(t / 0.12, 1.0) * minf((1.0 - t) / 0.3, 1.0)
		if radio:                                          # the transmission: no lows, no highs, a bit of grit
			hp_out = 0.93 * (hp_out + s - hp_in)
			hp_in = s
			lp += 0.45 * (hp_out - lp)
			s = tanh(lp * grit) + 0.006 * grit * randf_range(-1.0, 1.0)
		out[i] = s
		peak = maxf(peak, absf(s))
	var loudness: float = v.get("loudness", 0.3)
	var data := PackedByteArray()
	data.resize(count * 2)
	var fade := mini(int(0.004 * RATE), count / 4)
	for i in count:
		var e := minf(1.0, minf(float(i) / maxi(fade, 1), float(count - 1 - i) / maxi(fade, 1)))
		data.encode_s16(i * 2, int(clampf(out[i] / peak * loudness * e, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


func _voice_blip(freq: float, v: Dictionary) -> AudioStreamWAV:
	var wave: String = v.get("wave", "square")
	var duty: float = v.get("duty", 0.5)
	var noise: float = v.get("noise", 0.0)
	var crush := maxi(int(v.get("crush", 1)), 1)
	var loudness: float = v.get("loudness", 0.2)
	var count := int(float(v.get("length", 0.04)) * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var smooth := 0.0
	var held := 0.0
	for i in count:
		phase = fmod(phase + freq / RATE, 1.0)
		var s: float
		match wave:
			"triangle":
				s = roundf((1.0 - 4.0 * absf(phase - 0.5)) * TRIANGLE_STEPS) / TRIANGLE_STEPS
			"saw":
				s = 2.0 * phase - 1.0
			_:
				s = 1.0 if phase < duty else -1.0
		s = lerpf(s, randf_range(-1.0, 1.0), noise)
		smooth = lerpf(smooth, s, 0.5)
		if i % crush == 0:
			held = smooth
		var t := float(i) / count
		var envelope := minf(i / ATTACK, 1.0) * (1.0 - 0.5 * t) * minf((count - i) / RELEASE, 1.0)
		data.encode_s16(i * 2, int(held * loudness * envelope * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


## a run of notes that fades out, as a 16-bit mono stream. The voice is a triangle wave in
## TRIANGLE_STEPS levels, lightly smoothed: still chiptune, without a square wave's buzz.
func _blip(notes: Array, loudness: float) -> AudioStreamWAV:
	var total := 0.0
	for n in notes:
		total += n[1]
	var count := int(total * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var i := 0
	var phase := 0.25                                # carried across notes, so they join without a click
	var smooth := 0.0
	for n in notes:
		for k in int(n[1] * RATE):
			if i >= count:
				break
			phase = fmod(phase + n[0] / RATE, 1.0)
			var tri := 1.0 - 4.0 * absf(phase - 0.5)                 # -1..1
			tri = roundf(tri * TRIANGLE_STEPS) / TRIANGLE_STEPS
			smooth = lerpf(smooth, tri, SMOOTHING)                   # round the steps' edges off
			var t := float(i) / count
			var envelope := minf(i / ATTACK, 1.0) * exp(-3.0 * t) * minf((count - i) / RELEASE, 1.0)
			data.encode_s16(i * 2, int(smooth * loudness * envelope * 32767.0))
			i += 1
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
