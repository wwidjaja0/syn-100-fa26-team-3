extends Node
## The intro's 3D scenes: the world outside the cabin, as the opening monologue tells it. Built in
## code from primitives (like room/fish_tank.gd), under the room so room_materials.gd gives them the
## same toon materials, outlines and palette as everything else. intro/intro.gd decides which one
## the camera is looking at; this builds them and animates what moves in them.
##
## Each scene sits far off to the side of the cabin (SPACING apart along x, from ORIGIN_X), out of the
## room camera's sight, and the whole lot is hidden unless the intro is playing.
##
##   ocean    a calm sea at sunrise: dolphins leaping, gulls, the sun's path on the water
##   reef     a coral reef in full colour, schools of fish. bleach() turns it: the corals go white,
##            the fish thin out and the dead ones sink, rubbish drifts in, the water clouds
##   city     a harbour of smokestacks, a refinery flare, a tanker. drown() raises the sea over it
##            in a storm
##   emblem   Project Rebirth's ring: a snake eating its own tail (the ouroboros), turning
##   cabins   peaks standing out of the flood at night, a lit cabin on each, rain
##   globe    the world turning, the cabins on it, radio pulses running between them
##   summit   this cabin on its summit above the sea, at night in the rain. dawn() brings the morning
##
## Materials are named "intro_<key>" and registered in meta before room_materials.gd runs (setup()),
## so set_param("intro_<key>", ...) changes them later (the bleaching, the dawn).

const ORIGIN_X := 600.0
const SPACING := 200.0
const SCENES := ["ocean", "reef", "city", "cabins", "globe", "summit"]
const HULL := 0.03                      # outline shell thickness for the larger props
const HOME_FACING := -0.98              # the globe's turn that puts this cabin (124W) facing the camera
const GLOBE_TEX := preload("res://ui/globe_equirect.png")

## the corals' colours alive, and bleached (linear colours are made from these sRGB ones)
## the city's smoggy evening sky, and the storm that drowns it (drown() blends them)
const CITY_HAZE := [Color8(68, 83, 99), Color8(119, 115, 127), Color8(126, 86, 78), Color8(181, 127, 109)]
const CITY_STORM := [Color8(14, 5, 5), Color8(27, 17, 18), Color8(35, 52, 90), Color8(68, 83, 99)]

## the summit's sky at night and at dawn, top band first (dawn() blends them)
const SUMMIT_NIGHT := [Color8(14, 5, 5), Color8(27, 17, 18), Color8(35, 52, 90), Color8(20, 53, 80)]
const SUMMIT_DAWN := [Color8(25, 79, 122), Color8(76, 131, 150), Color8(239, 180, 94), Color8(245, 168, 49)]

const CORALS := {
	"coral_flame": [Color8(235, 100, 23), Color8(249, 228, 177)],
	"coral_orange": [Color8(238, 139, 33), Color8(240, 205, 143)],
	"coral_pink": [Color8(181, 127, 109), Color8(170, 170, 178)],
	"coral_red": [Color8(236, 40, 44), Color8(249, 228, 177)],
	"coral_gold": [Color8(245, 168, 49), Color8(239, 220, 190)],
	"coral_sage": [Color8(153, 194, 182), Color8(200, 200, 196)],
	"anemone": [Color8(239, 180, 94), Color8(230, 225, 215)],
}

var root: Node3D
var scenes := {}                        # name -> Node3D
var rain_on := false
var lightning := 0.0                    # 0..1, a flash fading (intro.gd lights the scene by it)

var _main: Node
var _meta: Dictionary
var _mats := {}
var _rng := RandomNumberGenerator.new()
# what moves, per scene
var _dolphins: Array = []               # [Node3D, x0, z, phase, period]
var _gulls: Array = []                  # [Node3D, centre, radius, height, phase, wing L, wing R]
var _glints: Array = []                 # MeshInstance3D
var _swells: Array = []                 # MeshInstance3D
var _swell_x: Array = []
var _fish: Array = []                   # [Node3D, centre, radius x, radius z, height, speed, phase, tail]
var _sinkers: Array = []                # dead fish: [Node3D, start pos]
var _trash: Array = []                  # [Node3D, start pos, phase]
var _bubbles: Array = []                # [Node3D, x, z, phase]
var _weeds: Array = []                  # [Node3D, phase]
var _puffs: Array = []                  # [Node3D, stack top (local), phase]
var _flare: Node3D
var _haze_sun: Node3D
var _tanker: Node3D
var _city_water: Node3D
var _snake: Node3D
var _pulses: Array = []                 # [Node3D, phase]
var _arcs: Array = []                   # [[MeshInstance3D, ...], start]
var _globe: Node3D
var _mast_light: MeshInstance3D
var _sun: Node3D
var _rain: Node3D
var _drops: Array = []                  # [MeshInstance3D, offset]
var _bleach := 0.0
var _drown := 0.0
var _dawn := 0.0


## build every scene and register its materials, before room_materials.gd runs
func setup(main: Node, room: Node3D, meta: Dictionary) -> void:
	_main = main
	_meta = meta
	_rng.seed = 2026
	root = Node3D.new()
	root.name = "Intro"
	room.add_child(root)
	for i in SCENES.size():
		var s := Node3D.new()
		s.name = "Intro_" + SCENES[i]
		root.add_child(s)
		s.position = Vector3(ORIGIN_X + i * SPACING, 0, 0)
		scenes[SCENES[i]] = s
	_build_ocean(scenes.ocean)
	_build_reef(scenes.reef)
	_build_city(scenes.city)
	_build_snake(scenes.city)
	_build_cabins(scenes.cabins)
	_build_globe(scenes.globe)
	_build_summit(scenes.summit)
	_build_rain()
	_register()
	root.visible = false


## where a scene's local point is in the world
func at(scene: String, local: Vector3) -> Vector3:
	return (scenes[scene] as Node3D).to_global(local)


# ---------------------------------------------------------------- the story's changes
## 0..1: the reef dies (corals white, fish gone, rubbish, murk)
func bleach(k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	if is_equal_approx(k, _bleach):
		return
	_bleach = k
	for key: String in CORALS:
		var c: Color = (CORALS[key][0] as Color).lerp(CORALS[key][1], k).srgb_to_linear()
		_main.materials.set_param("intro_" + key, "albedo", Vector3(c.r, c.g, c.b))
	var w := Color8(36, 100, 119).lerp(Color8(99, 68, 50), k).srgb_to_linear()
	_main.materials.set_param("intro_reef_weed", "albedo", Vector3(w.r, w.g, w.b))
	for t in _trash:
		t[0].visible = k > 0.15


## 0..1: the sea rises over the city, its smoke and lights die
func drown(k: float) -> void:
	_drown = clampf(k, 0.0, 1.0)
	_main.materials.set_param("intro_window_lit", "emission_energy", lerpf(2.0, 0.35, _drown))
	var storm := clampf(_drown * 2.0, 0.0, 1.0)              # the storm closes in first, then the sea rises
	for i in CITY_HAZE.size():
		var c: Color = (CITY_HAZE[i] as Color).lerp(CITY_STORM[i], storm).srgb_to_linear()
		_main.materials.set_param("intro_city_sky_" + str(i), "emission", Vector3(c.r, c.g, c.b))
	_haze_sun.visible = storm < 0.5


## 0..1: night to morning on the summit
func dawn(k: float) -> void:
	_dawn = clampf(k, 0.0, 1.0)
	_main.materials.set_param("intro_cabin_window", "emission_energy", lerpf(3.0, 0.6, _dawn))
	for i in SUMMIT_NIGHT.size():
		var c: Color = (SUMMIT_NIGHT[i] as Color).lerp(SUMMIT_DAWN[i], _dawn).srgb_to_linear()
		_main.materials.set_param("intro_summit_sky_" + str(i), "emission", Vector3(c.r, c.g, c.b))
	var sea := Color8(22, 49, 64).lerp(Color8(35, 113, 148), _dawn).srgb_to_linear()
	_main.materials.set_param("intro_night_sea", "albedo", Vector3(sea.r, sea.g, sea.b))


## room_materials.gd dims the direct light on outlined props (they sit in the cabin's lamplight);
## out here the sun and moon light them in full
func full_light() -> void:
	for name: String in _mats:
		if name != "toon_outline":
			_main.materials.set_param(name, "direct_light", 1.0)


func show_snake(on: bool) -> void:
	_snake.visible = on


## per frame while the intro shows. t: seconds of real time; cam: the camera's world position.
func update(t: float, delta: float, cam: Vector3) -> void:
	_animate_ocean(t)
	_animate_reef(t)
	_animate_city(t)
	_animate_globe(t)
	_snake.rotation.y = t * 0.35
	_snake.position.y = 6.0 + 0.08 * sin(t * 0.9)
	_mast_light.visible = fmod(t, 1.4) < 0.7
	_sun.position.y = lerpf(-4.0, 4.0, _dawn)
	lightning = maxf(lightning - delta * 3.0, 0.0)
	_rain.visible = rain_on
	if rain_on:
		_rain.global_position = cam + Vector3(0, 0, -3)
		for d in _drops:
			var mi: MeshInstance3D = d[0]
			var o: Vector3 = d[1]
			mi.position = Vector3(o.x, fposmod(o.y - t * 9.0, 8.0) - 4.0, o.z)


## a lightning strike: intro.gd brightens the scene by `lightning` and plays thunder
func strike() -> void:
	lightning = 1.0


# ---------------------------------------------------------------- ocean
func _build_ocean(s: Node3D) -> void:
	var sea := _mat("sea", Color8(35, 113, 148))
	_part(s, "box", Vector3(500, 0.2, 500), Vector3(0, -0.1, -150), sea)
	_sky(s, [Color8(20, 53, 80), Color8(25, 79, 122), Color8(35, 113, 148), Color8(181, 127, 109),
			Color8(239, 180, 94), Color8(245, 168, 49)], -230.0, 90.0)
	var sun := _part(s, "sphere", Vector3(26, 26, 26), Vector3(0, 3, -155), _mat("sun", Color8(245, 168, 49), "emit", 2.2))
	sun.name = "OceanSun"
	for x in [-90.0, -60.0, 70.0, 110.0]:                                     # headlands, far off
		_part(s, "cone", Vector3(0, 6 + absf(x) * 0.04, 40), Vector3(x, 2.5, -130), _mat("headland", Color8(23, 53, 71)))
	var glint := _mat("glint", Color8(239, 180, 94), "emit", 1.6)
	for i in 70:                                                               # the sun's path on the water
		var z := -_rng.randf_range(6.0, 140.0)
		var x := _rng.randf_range(-1.0, 1.0) * (2.0 + -z * 0.09)
		var g := _part(s, "box", Vector3(_rng.randf_range(0.4, 1.4) * (1.0 - z * 0.01), 0.02, 0.12), Vector3(x, 0.02, z), glint)
		_glints.append(g)
	var swell := _mat("swell", Color8(99, 161, 173))
	for i in 40:
		var g := _part(s, "box", Vector3(_rng.randf_range(2.0, 6.0), 0.02, 0.08), Vector3(_rng.randf_range(-30, 30), 0.03, -_rng.randf_range(2, 80)), swell)
		_swells.append(g)
		_swell_x.append(g.position.x)
	var grey := _mat("dolphin", Color8(76, 131, 150))
	var belly := _mat("dolphin_belly", Color8(165, 221, 214))
	for i in 3:
		var d := Node3D.new()
		s.add_child(d)
		_part(d, "sphere", Vector3(1.0, 0.32, 0.32), Vector3.ZERO, grey, Vector3.ZERO, HULL * 0.6)
		_part(d, "sphere", Vector3(0.7, 0.16, 0.24), Vector3(0.05, -0.08, 0), belly)
		_part(d, "box", Vector3(0.18, 0.22, 0.04), Vector3(0.0, 0.2, 0), grey, Vector3(0, 0, -25))
		_part(d, "box", Vector3(0.12, 0.04, 0.4), Vector3(-0.52, 0.02, 0), grey)
		_part(d, "cone", Vector3(0, 0.18, 0.12), Vector3(0.56, 0, 0), grey, Vector3(0, 0, -90))
		_dolphins.append([d, -6.0 + i * 3.5, -10.0 - i * 4.0, i * 1.3, 3.2 + i * 0.4])
	var bird := _mat("gull", Color8(249, 228, 177))
	for i in 6:
		var g := Node3D.new()
		s.add_child(g)
		_part(g, "box", Vector3(0.14, 0.08, 0.1), Vector3.ZERO, bird)
		var wl := Node3D.new()
		var wr := Node3D.new()
		g.add_child(wl)
		g.add_child(wr)
		_part(wl, "box", Vector3(0.08, 0.02, 0.45), Vector3(0, 0, 0.22), bird)
		_part(wr, "box", Vector3(0.08, 0.02, 0.45), Vector3(0, 0, -0.22), bird)
		_gulls.append([g, Vector3(_rng.randf_range(-8, 8), 0, -_rng.randf_range(12, 30)), _rng.randf_range(2.0, 5.0),
				_rng.randf_range(4.0, 8.0), _rng.randf() * TAU, wl, wr])


func _animate_ocean(t: float) -> void:
	if not scenes.ocean.visible:
		return
	for d in _dolphins:
		var node: Node3D = d[0]
		var period: float = d[4]
		var k := fposmod(t + d[3], period) / period          # one leap per period, the first 45 % of it
		var jump := k / 0.45
		node.visible = jump < 1.0
		var x: float = d[1] + jump * 3.0
		var y := 1.6 * jump * (1.0 - jump) * 2.0 - 0.15
		node.position = Vector3(x, y, d[2])
		node.rotation.z = atan2(1.6 * 2.0 * (1.0 - 2.0 * jump), 3.0) * 0.9
	for g in _gulls:
		var a: float = t * 0.35 + g[4]
		var node: Node3D = g[0]
		node.position = g[1] + Vector3(cos(a) * g[2], g[3] + 0.3 * sin(a * 2.0), sin(a) * g[2])
		node.rotation.y = -a
		var flap := 0.5 * sin(t * 7.0 + g[4])
		g[5].rotation.x = flap
		g[6].rotation.x = -flap
	for i in _glints.size():
		_glints[i].visible = fmod(t * 3.0 + i * 0.37, 1.0) < 0.6
	for i in _swells.size():
		var sw: MeshInstance3D = _swells[i]
		sw.position.x = _swell_x[i] + 0.6 * sin(t * 0.3 + i)


# ---------------------------------------------------------------- reef
func _build_reef(s: Node3D) -> void:
	var sand := _mat("sand", Color8(240, 205, 143))
	_heightfield(s, 40.0, 24.0, 40, 24, func(x: float, z: float) -> float:
			return 0.25 * sin(x * 0.5) * cos(z * 0.6) + 0.15 * sin(x * 1.7 + z), sand, Vector3(0, 0, -4))
	_part(s, "box", Vector3(120, 0.1, 120), Vector3(0, 8.5, -10), _mat("surface", Color8(165, 221, 214), "emit", 0.9))
	_sky(s, [Color8(20, 53, 80), Color8(25, 79, 122), Color8(35, 113, 148), Color8(121, 183, 196)], -30.0, 9.0, true)
	var rock := _mat("rock", Color8(99, 68, 50))
	for i in 9:
		var x := -12.0 + i * 3.0 + _rng.randf_range(-0.8, 0.8)
		var z := -_rng.randf_range(0.5, 6.0)
		var r := _rng.randf_range(1.0, 2.2)
		_part(s, "sphere", Vector3(r * 2.0, r * 1.1, r * 1.6), Vector3(x, 0.1, z), rock, Vector3(0, _rng.randf() * 90, 0), HULL)
	var keys := CORALS.keys()
	for i in 34:                                                              # the corals
		var x := _rng.randf_range(-13.0, 13.0)
		var z := -_rng.randf_range(-1.0, 7.0)
		var y := 0.25 * sin(x * 0.5) * cos((z + 4.0) * 0.6) + 0.3
		var kind := i % 6
		match kind:
			0, 1:
				_branch(s, Vector3(x, y, z), _rng.randf_range(0.6, 1.1), _coral(["coral_flame", "coral_orange"][kind]), 0)
			2:
				_part(s, "sphere", Vector3(1.0, 0.6, 1.0) * _rng.randf_range(0.7, 1.3), Vector3(x, y, z), _coral("coral_pink"), Vector3.ZERO, HULL)
			3:
				var fan := _part(s, "cyl", Vector3(1.6, 0.04, 1.6) * _rng.randf_range(0.7, 1.1), Vector3(x, y + 0.7, z), _coral("coral_red"), Vector3(90, _rng.randf_range(-30, 30), 0), HULL * 0.6)
				fan.scale = Vector3(1, 1, 0.9)
			4:
				for k in 5:
					var h := _rng.randf_range(0.4, 0.9)
					_part(s, "cyl", Vector3(0.16, h, 0.16), Vector3(x + _rng.randf_range(-0.25, 0.25), y + h / 2.0, z + _rng.randf_range(-0.25, 0.25)), _coral("coral_gold"), Vector3.ZERO, HULL * 0.5)
			5:
				_part(s, "sphere", Vector3(0.5, 0.3, 0.5), Vector3(x, y, z), _coral("coral_sage"))
				for k in 10:
					var a := TAU * k / 10.0
					_part(s, "cyl", Vector3(0.05, 0.45, 0.05), Vector3(x + cos(a) * 0.15, y + 0.3, z + sin(a) * 0.15), _coral("anemone"), Vector3(sin(a) * 25, 0, cos(a) * 25))
	var weed := _mat("reef_weed", Color8(36, 100, 119))
	for i in 18:
		var w := Node3D.new()
		s.add_child(w)
		w.position = Vector3(_rng.randf_range(-14, 14), 0.2, -_rng.randf_range(4, 9))
		var h := _rng.randf_range(1.2, 2.6)
		_part(w, "box", Vector3(0.12, h, 0.04), Vector3(0, h / 2.0, 0), weed)
		_weeds.append([w, _rng.randf() * TAU])
	var fish_cols := [Color8(238, 139, 33), Color8(245, 168, 49), Color8(35, 113, 148), Color8(165, 221, 214), Color8(236, 40, 44)]
	for i in 46:                                                              # schools of fish
		var f := Node3D.new()
		s.add_child(f)
		var col := _mat("fish_%d" % (i % fish_cols.size()), fish_cols[i % fish_cols.size()])
		var size := 0.22 if i % 9 else 0.4
		_part(f, "box", Vector3(size, size * 0.5, size * 0.22), Vector3.ZERO, col, Vector3.ZERO, HULL * 0.4 if size > 0.3 else 0.0)
		var tail := Node3D.new()
		f.add_child(tail)
		tail.position = Vector3(-size * 0.5, 0, 0)
		_part(tail, "box", Vector3(size * 0.3, size * 0.4, size * 0.08), Vector3(-size * 0.12, 0, 0), col)
		var school := i % 4
		var centre := Vector3([-6.0, 0.0, 5.0, -2.0][school], 0, [-2.0, -4.5, -1.5, 1.0][school])
		_fish.append([f, centre + Vector3(_rng.randf_range(-0.8, 0.8), 0, _rng.randf_range(-0.6, 0.6)),
				_rng.randf_range(2.0, 4.0), _rng.randf_range(0.8, 1.6), _rng.randf_range(0.8, 2.2), _rng.randf_range(0.25, 0.45) * (1 if school % 2 else -1),
				_rng.randf() * 0.6 + school * 1.7, tail])
	var bag := _mat("trash_bag", Color8(239, 220, 190))
	var bottle := _mat("trash_bottle", Color8(121, 183, 196))
	for i in 10:
		var tr := Node3D.new()
		s.add_child(tr)
		var p := Vector3(_rng.randf_range(-10, 10), _rng.randf_range(1.0, 4.5), -_rng.randf_range(-1, 5))
		tr.position = p
		if i % 3 == 0:
			_part(tr, "cyl", Vector3(0.14, 0.4, 0.14), Vector3.ZERO, bottle, Vector3(0, 0, 70))
		else:
			_part(tr, "box", Vector3(0.6, 0.02, 0.45), Vector3.ZERO, bag, Vector3(_rng.randf() * 40, 0, _rng.randf() * 40))
		tr.visible = false
		_trash.append([tr, p, _rng.randf() * TAU])
	var bub := _mat("bubble", Color8(165, 221, 214), "emit", 1.0)
	for i in 14:
		var b := _part(s, "sphere", Vector3(0.08, 0.08, 0.08), Vector3.ZERO, bub)
		_bubbles.append([b, _rng.randf_range(-10, 10), -_rng.randf_range(0, 5), _rng.randf()])


func _coral(key: String) -> StandardMaterial3D:
	return _mat(key, CORALS[key][0])


## branching coral: a forking stem
func _branch(parent: Node3D, base: Vector3, length: float, mat: StandardMaterial3D, depth: int, dir := Vector3.UP) -> void:
	var tip := base + dir * length
	var mid := (base + tip) / 2.0
	var m := _part(parent, "cyl", Vector3(0.12 - depth * 0.025, length, 0.14 - depth * 0.025), mid, mat, Vector3.ZERO, HULL * 0.4)
	m.basis = Basis(_perp(dir), dir, _perp(dir).cross(dir)).orthonormalized()
	if depth < 2:
		for k in 2:
			var nd := (dir + Vector3(_rng.randf_range(-0.6, 0.6), 0.1, _rng.randf_range(-0.6, 0.6))).normalized()
			_branch(parent, tip, length * 0.7, mat, depth + 1, nd)


static func _perp(v: Vector3) -> Vector3:
	return (Vector3.FORWARD if absf(v.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).cross(v).normalized()


func _animate_reef(t: float) -> void:
	if not scenes.reef.visible:
		return
	for i in _fish.size():
		var f: Array = _fish[i]
		var node: Node3D = f[0]
		var gone := _bleach * _fish.size() > i                # one by one, the fish go
		var a: float = t * f[5] + f[6]
		var c: Vector3 = f[1]
		if gone and i % 3 == 0:                                 # a few sink, belly up
			var k := clampf((_bleach * _fish.size() - i) / 6.0, 0.0, 1.0)
			node.visible = true
			node.position = c + Vector3(cos(a) * f[2], lerpf(f[4], 0.5, k), sin(a) * f[3])
			node.rotation = Vector3(PI * k, node.rotation.y, 0)
			continue
		node.visible = not gone
		node.position = c + Vector3(cos(a) * f[2], f[4] + 0.15 * sin(a * 3.0), sin(a) * f[3])
		node.rotation = Vector3(0, -a + (PI if f[5] > 0 else 0.0), 0)
		f[7].rotation.y = 0.5 * sin(t * 8.0 + i)
	for w in _weeds:
		w[0].rotation.z = 0.15 * sin(t * 0.8 + w[1])
	for b in _bubbles:
		var k := fposmod(t * 0.15 + b[3], 1.0)
		b[0].position = Vector3(b[1] + 0.1 * sin(t + b[3] * 9.0), 0.3 + k * 8.0, b[2])
	for tr in _trash:
		var p: Vector3 = tr[1]
		tr[0].position = p + Vector3(0.4 * sin(t * 0.3 + tr[2]), 0.25 * sin(t * 0.5 + tr[2]), 0)
		tr[0].rotation.y = t * 0.2 + tr[2]


# ---------------------------------------------------------------- city
func _build_city(s: Node3D) -> void:
	_sky(s, CITY_HAZE, -60.0, 30.0, false, "city_sky_")
	_haze_sun = _part(s, "sphere", Vector3(5, 5, 5), Vector3(14, 14, -58), _mat("haze_sun", Color8(239, 180, 94), "emit", 1.2))
	var quay := _mat("quay", Color8(32, 30, 33))
	_part(s, "box", Vector3(120, 1.0, 40), Vector3(0, -0.5, -24), quay)
	_city_water = _part(s, "box", Vector3(160, 0.4, 90), Vector3(0, -0.6, 5), _mat("city_water", Color8(30, 80, 102)))
	var walls := [_mat("building_a", Color8(69, 63, 76)), _mat("building_b", Color8(64, 45, 50)), _mat("building_c", Color8(68, 83, 99))]
	var lit := _mat("window_lit", Color8(245, 168, 49), "emit", 2.0)
	for i in 46:
		var x := -26.0 + i * 1.15 + _rng.randf_range(-0.3, 0.3)
		var z := -_rng.randf_range(6.0, 22.0)
		var w := _rng.randf_range(1.4, 3.0)
		var h := _rng.randf_range(1.5, 7.0)
		_part(s, "box", Vector3(w, h, w), Vector3(x, h / 2.0, z), walls[i % 3], Vector3.ZERO, HULL)
		for row in range(1, int(h / 1.1)):
			if _rng.randf() < 0.45:
				_part(s, "box", Vector3(w * 0.7, 0.18, 0.02), Vector3(x, row * 1.1, z + w / 2.0 + 0.01), lit)
	var brick := _mat("stack_brick", Color8(131, 63, 34))
	var band := _mat("stack_band", Color8(249, 228, 177))
	var smoke := [_mat("smoke", Color8(68, 83, 99)), _mat("smoke_light", Color8(119, 115, 127))]
	for sx in [-14.0, -10.5, 9.0, 13.0]:
		var h := 8.0 + absf(sx) * 0.2
		_part(s, "cyl", Vector3(1.1, h, 1.3), Vector3(sx, h / 2.0, -4.0), brick, Vector3.ZERO, HULL)
		for b in 2:
			_part(s, "cyl", Vector3(1.12, 0.5, 1.12), Vector3(sx, h - 1.2 - b * 1.6, -4.0), band)
		for k in 7:
			var p := _part(s, "sphere", Vector3(1.0, 0.8, 1.0), Vector3.ZERO, smoke[k % 2])
			_puffs.append([p, Vector3(sx, h, -4.0), k / 7.0 + _rng.randf() * 0.05])
	var steel := _mat("refinery", Color8(68, 83, 99))
	for tx in [-3.0, 0.0, 3.0]:
		_part(s, "cyl", Vector3(2.4, 2.2, 2.4), Vector3(tx, 1.1, -2.0), steel, Vector3.ZERO, HULL)
	_part(s, "cyl", Vector3(0.3, 8.0, 0.3), Vector3(5.2, 4.0, -2.0), steel)
	_flare = _part(s, "sphere", Vector3(0.7, 1.2, 0.7), Vector3(5.2, 8.5, -2.0), _mat("flare", Color8(238, 139, 33), "emit", 3.0))
	_tanker = Node3D.new()
	s.add_child(_tanker)
	_part(_tanker, "box", Vector3(9.0, 1.4, 1.8), Vector3(0, 0.2, 0), _mat("tanker", Color8(131, 63, 34)), Vector3.ZERO, HULL)
	_part(_tanker, "box", Vector3(9.0, 0.3, 1.82), Vector3(0, 0.95, 0), _mat("tanker_deck", Color8(32, 30, 33)))
	_part(_tanker, "box", Vector3(1.6, 1.6, 1.4), Vector3(-3.4, 1.9, 0), _mat("tanker_bridge", Color8(249, 228, 177)), Vector3.ZERO, HULL)


func _animate_city(t: float) -> void:
	if not scenes.city.visible:
		return
	for p in _puffs:
		var k := fposmod(t * 0.12 + p[2], 1.0)
		var node: Node3D = p[0]
		node.visible = _drown < 0.5
		var top: Vector3 = p[1]
		node.position = top + Vector3(k * k * 6.0 + 0.3 * sin(t + p[2] * 9.0), 0.3 + k * 3.5, -k * 1.5)
		node.scale = Vector3.ONE * (0.5 + k * 1.8)
	_flare.scale = Vector3.ONE * (1.0 + 0.25 * sin(t * 13.0) + 0.15 * sin(t * 29.0)) * (1.0 - _drown)
	_tanker.position = Vector3(-30.0 + fposmod(t * 1.2, 60.0), -0.2 + _drown * 5.5, 6.0)
	_tanker.rotation.z = _drown * 0.15 * sin(t * 1.3)
	_city_water.position.y = -0.6 + _drown * 5.5


# ---------------------------------------------------------------- the emblem (in the city scene)
func _build_snake(s: Node3D) -> void:
	_snake = Node3D.new()
	_snake.name = "Ouroboros"
	s.add_child(_snake)
	_snake.position = Vector3(0, 6.0, 7.0)
	_snake.scale = Vector3.ONE * 1.4
	var body := _mat("snake", Color8(36, 100, 119))
	var scale_mat := _mat("snake_scales", Color8(153, 194, 182))
	var n := 26
	for i in n:
		var a := TAU * (i + 0.5) / n
		var r := 1.3
		var thick := lerpf(0.34, 0.16, float(i) / n)                       # the tail tapers into the mouth
		_part(_snake, "sphere", Vector3(thick, thick, thick), Vector3(cos(a) * r, sin(a) * r, 0), scale_mat if i % 2 else body, Vector3.ZERO, HULL * 0.5)
	var head := Node3D.new()
	_snake.add_child(head)
	head.position = Vector3(1.3, 0, 0)
	_part(head, "box", Vector3(0.36, 0.42, 0.34), Vector3(0, -0.12, 0), body, Vector3(0, 0, 20), HULL * 0.5)
	_part(head, "box", Vector3(0.08, 0.08, 0.36), Vector3(0.12, -0.05, 0), _mat("snake_eye", Color8(245, 168, 49), "emit", 2.0))
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.55, 0.95, 0.9)
	glow.light_energy = 3.0
	glow.omni_range = 4.0
	_snake.add_child(glow)
	glow.position = Vector3(0, 0, 1.5)
	_snake.visible = false


# ---------------------------------------------------------------- cabins on the peaks
func _build_cabins(s: Node3D) -> void:
	_sky(s, [Color8(14, 5, 5), Color8(27, 17, 18), Color8(35, 52, 90), Color8(20, 53, 80)], -90.0, 45.0)
	var star := _mat("star", Color8(170, 170, 178), "emit", 1.5)
	for i in 70:
		_part(s, "box", Vector3(0.25, 0.25, 0.05), Vector3(_rng.randf_range(-90, 90), _rng.randf_range(18, 44), -88), star)
	_part(s, "sphere", Vector3(5, 5, 5), Vector3(-30, 32, -86), _mat("moon", Color8(249, 228, 177), "emit", 1.6))
	_part(s, "box", Vector3(300, 0.2, 200), Vector3(0, 0, -60), _mat("flood", Color8(22, 49, 64)))
	var rockc := [_mat("peak_a", Color8(35, 52, 90)), _mat("peak_b", Color8(20, 53, 80)), _mat("peak_c", Color8(30, 80, 102))]
	var tops := []
	for i in 22:
		var x := _rng.randf_range(-40, 40)
		var z := -_rng.randf_range(8, 70)
		var h := _rng.randf_range(5, 15)
		var r := h * _rng.randf_range(0.45, 0.7)
		var cone := _part(s, "cone", Vector3(0, h, r * 2.0), Vector3(x, h / 2.0 - 0.5, z), rockc[i % 3], Vector3(0, _rng.randf() * 60, 0), HULL * 2.0)
		cone.scale = Vector3(1.0, 1.0, _rng.randf_range(0.7, 1.2))
		tops.append(Vector3(x, h - 0.5, z))
	tops.sort_custom(func(a, b): return a.y > b.y)
	for i in 6:
		_cabin(s, tops[i] + Vector3(0, -0.15, 0), 0.9, false)
	var fog := _mat("fog_bank", Color8(68, 83, 99))
	for i in 16:
		_part(s, "box", Vector3(_rng.randf_range(10, 30), 0.3, _rng.randf_range(3, 8)), Vector3(_rng.randf_range(-50, 50), 0.4, -_rng.randf_range(5, 70)), fog)


## a cabin standing on `base`: walls, a pitched roof, a lit window, a radio mast
func _cabin(parent: Node3D, base: Vector3, size: float, mast_blink: bool) -> Node3D:
	var c := Node3D.new()
	parent.add_child(c)
	c.position = base
	var wall := _mat("cabin_wall", Color8(126, 86, 78))
	var roof := _mat("cabin_roof", Color8(63, 31, 14))
	var win := _mat("cabin_window", Color8(245, 168, 49), "emit", 3.0)
	_part(c, "box", Vector3(1.6, 1.0, 1.2) * size, Vector3(0, 0.5, 0) * size, wall, Vector3.ZERO, HULL * size)
	var r := _part(c, "box", Vector3(1.25, 1.25, 1.4) * size, Vector3(0, 1.0, 0) * size, roof, Vector3(0, 0, 45), HULL * size)
	r.scale = Vector3(1.0, 0.55, 1.0)
	_part(c, "box", Vector3(0.36, 0.3, 0.04) * size, Vector3(0.35, 0.55, 0.61) * size, win)
	_part(c, "box", Vector3(0.3, 0.6, 0.04) * size, Vector3(-0.4, 0.3, 0.61) * size, _mat("cabin_door", Color8(86, 44, 29)))
	_part(c, "cyl", Vector3(0.05, 2.0, 0.05) * size, Vector3(0.6, 1.8, -0.3) * size, _mat("mast", Color8(119, 115, 127)))
	var tip := _part(c, "sphere", Vector3(0.12, 0.12, 0.12) * size, Vector3(0.6, 2.85, -0.3) * size, _mat("mast_light", Color8(236, 40, 44), "emit", 3.0))
	if mast_blink:
		_mast_light = tip
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.75, 0.4)
	glow.light_energy = 1.5
	glow.omni_range = 2.5 * size
	c.add_child(glow)
	glow.position = Vector3(0.35, 0.6, 1.0) * size
	return c


# ---------------------------------------------------------------- the globe
func _build_globe(s: Node3D) -> void:
	_sky(s, [Color8(14, 5, 5), Color8(27, 17, 18), Color8(21, 40, 53)], -40.0, 30.0)
	var star := _mat("star", Color8(170, 170, 178), "emit", 1.5)
	for i in 60:
		_part(s, "box", Vector3(0.12, 0.12, 0.05), Vector3(_rng.randf_range(-30, 30), _rng.randf_range(-12, 18), -38), star)
	var tilt := Node3D.new()                     # the north tipped towards the camera: home is at 45N
	s.add_child(tilt)
	tilt.rotation.x = 0.4
	_globe = Node3D.new()
	tilt.add_child(_globe)
	var land := _mat("globe", Color.WHITE)
	land.albedo_texture = GLOBE_TEX
	land.set_meta("texture", true)
	var sphere := SphereMesh.new()
	sphere.radius = 3.0
	sphere.height = 6.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sphere.get_mesh_arrays())
	mesh.surface_set_material(0, land)
	var mi := MeshInstance3D.new()
	mi.name = "intro_globe"
	mi.mesh = mesh
	_globe.add_child(mi)
	var dot := _mat("station_dot", Color8(245, 168, 49), "emit", 3.0)
	var story := _mat("story_dot", Color8(236, 40, 44), "emit", 3.0)
	var ring := _mat("pulse", Color8(165, 221, 214), "emit", 2.0)
	var home := Vector2(45.74, -123.94)                                       # this cabin, on Neahkahnie
	var places: Array = [[home, dot]]
	for st: Dictionary in GameState.stations.values():
		places.append([Vector2(st.lat, st.lon), story if st.get("story", false) else dot])
	for i in places.size():
		var ll: Vector2 = places[i][0]
		var p := _on_globe(ll, 3.02)
		var d := _part(_globe, "sphere", Vector3(0.14, 0.14, 0.14), p, places[i][1])
		var pulse := Node3D.new()
		_globe.add_child(pulse)
		pulse.position = p
		pulse.basis = Basis(_perp(p.normalized()), p.normalized(), _perp(p.normalized()).cross(p.normalized())).orthonormalized()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.16
		torus.outer_radius = 0.2
		torus.rings = 16
		torus.ring_segments = 4
		var tm := ArrayMesh.new()
		tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, torus.get_mesh_arrays())
		tm.surface_set_material(0, ring)
		var tmi := MeshInstance3D.new()
		tmi.name = "intro_pulse"
		tmi.mesh = tm
		pulse.add_child(tmi)
		_pulses.append([pulse, i * 0.37])
		if i > 0:                                                             # an arc home -> there
			var arc: Array = []
			for k in range(1, 24):
				var q := _slerp_globe(home, ll, k / 24.0, 3.05 + 0.6 * sin(PI * k / 24.0))
				arc.append(_part(_globe, "box", Vector3(0.06, 0.06, 0.06), q, ring))
			_arcs.append([arc, 1.2 + i * 0.9])


## lat/lon on the globe's surface (SphereMesh's UV: u from -X round through +Z; v from the top)
func _on_globe(ll: Vector2, r: float) -> Vector3:
	var lat := deg_to_rad(ll.x)
	var lon := deg_to_rad(ll.y)
	var a := lon + PI                                    # u = 0 (lon -180) at +Z, u = 0.25 at +X
	return Vector3(sin(a) * cos(lat), sin(lat), cos(a) * cos(lat)) * r


func _slerp_globe(a: Vector2, b: Vector2, k: float, r: float) -> Vector3:
	return _on_globe(a, 1.0).slerp(_on_globe(b, 1.0), k).normalized() * r


func _animate_globe(t: float) -> void:
	if not scenes.globe.visible:
		return
	_globe.rotation.y = HOME_FACING - 0.7 + t * 0.1      # spinning eastward; home turns to face us
	for p in _pulses:
		var k := fposmod(t * 0.6 + p[1], 1.0)
		p[0].scale = Vector3.ONE * (0.4 + k * 2.6)
		p[0].visible = k < 0.85
	for a in _arcs:
		var shown := clampf((t - a[1]) / 1.4, 0.0, 1.0)
		for i in a[0].size():
			a[0][i].visible = float(i) / a[0].size() < shown


# ---------------------------------------------------------------- this cabin's summit
func _build_summit(s: Node3D) -> void:
	_sky(s, SUMMIT_NIGHT, -120.0, 60.0, false, "summit_sky_")
	var hill := _mat("summit", Color8(64, 45, 50))
	_heightfield(s, 60.0, 60.0, 48, 48, func(x: float, z: float) -> float:
			var d := Vector2(x, z * 1.3).length()
			var h := 8.0 * exp(-d * d / 160.0) - 2.0 + 0.5 * sin(x * 0.9) * cos(z * 0.7) + 0.3 * sin(x * 2.3 + z * 1.7)
			return maxf(h, -2.5), hill, Vector3.ZERO)
	_part(s, "box", Vector3(400, 0.2, 400), Vector3(0, -1.6, -100), _mat("night_sea", Color8(22, 49, 64)))
	var pine := _mat("pine", Color8(23, 53, 71))
	for i in 26:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(4.0, 11.0)
		var x := cos(a) * d
		var z := sin(a) * d / 1.3
		var dd := Vector2(x, z * 1.3).length()
		var y := 8.0 * exp(-dd * dd / 160.0) - 2.0
		var h := _rng.randf_range(1.2, 2.4)
		_part(s, "cone", Vector3(0, h, h * 0.55), Vector3(x, y + h / 2.0 - 0.1, z), pine, Vector3.ZERO, HULL)
	_cabin(s, Vector3(0, 5.9, 0), 1.6, true)
	_sun = _part(s, "sphere", Vector3(14, 14, 14), Vector3(30, -4, -110), _mat("dawn_sun", Color8(245, 168, 49), "emit", 2.4))


# ---------------------------------------------------------------- rain
func _build_rain() -> void:
	_rain = Node3D.new()
	_rain.name = "IntroRain"
	root.add_child(_rain)
	var streak := _mat("rain", Color8(121, 183, 196), "emit", 0.8)
	for i in 140:
		var o := Vector3(_rng.randf_range(-6, 6), _rng.randf_range(0, 8), _rng.randf_range(-6, 3))
		var d := _part(_rain, "box", Vector3(0.015, 0.4, 0.015), o, streak, Vector3(0, 0, 8))
		_drops.append([d, o])
	_rain.visible = false


# ---------------------------------------------------------------- helpers
## a backdrop of colour bands (own: a material name prefix, for bands that change colour later)
## bands behind a scene (top colour first), z metres back, reaching up to height
func _sky(s: Node3D, cols: Array, z: float, height: float, flat := false, own := "") -> void:
	var n := cols.size()
	for i in n:
		var c: Color = cols[i]
		var band := height / n
		var key := own + str(i) if own != "" else "sky_%02x%02x%02x" % [c.r8, c.g8, c.b8]
		_part(s, "box", Vector3(-z * 4.0, band + 0.05, 0.2), Vector3(0, height - band * (i + 0.5) + (0.0 if flat else -1.0), z), _mat(key, c, "emit", 1.0))


func _mat(key: String, srgb: Color, kind := "toon", strength := 0.0) -> StandardMaterial3D:
	var name := "intro_" + key
	if not _mats.has(name):
		var m := StandardMaterial3D.new()
		m.resource_name = name
		m.albedo_color = srgb
		m.set_meta("kind", kind)
		m.set_meta("strength", strength)
		_mats[name] = m
	return _mats[name]


func _outline() -> StandardMaterial3D:
	if not _mats.has("toon_outline"):
		var m := StandardMaterial3D.new()
		m.resource_name = "toon_outline"
		m.set_meta("kind", "outline")
		_mats["toon_outline"] = m
	return _mats["toon_outline"]


## one part: a box, cylinder (size.x top diameter, size.y height, size.z bottom diameter), cone
## (size.y height, size.z base diameter) or sphere (size.x across, size.y tall), at a position and
## rotation (degrees). hull > 0 adds an outline shell that thick.
func _part(parent: Node3D, shape: String, size: Vector3, pos: Vector3, mat: StandardMaterial3D,
		rot := Vector3.ZERO, hull := 0.0) -> MeshInstance3D:
	var prim: PrimitiveMesh
	match shape:
		"box":
			var b := BoxMesh.new()
			b.size = size
			prim = b
		"cyl", "cone":
			var c := CylinderMesh.new()
			c.top_radius = 0.0 if shape == "cone" else size.x / 2.0
			c.bottom_radius = size.z / 2.0
			c.height = size.y
			c.radial_segments = 7 if shape == "cone" else 10
			c.rings = 1
			c.cap_top = shape != "cone"
			prim = c
		"sphere":
			var sp := SphereMesh.new()
			sp.radius = size.x / 2.0
			sp.height = size.y
			sp.radial_segments = 12
			sp.rings = 6
			prim = sp
	var arrays := prim.get_mesh_arrays()
	if size.z != size.x and shape == "sphere":
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i].z *= size.z / size.x
		arrays[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	if hull > 0.0:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _hull(arrays, hull))
		mesh.surface_set_material(1, _outline())
	var mi := MeshInstance3D.new()
	mi.name = "intro_part"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi, true)
	mi.position = pos
	mi.rotation_degrees = rot
	return mi


## the outline shell: every vertex pushed out along its normal, faces turned inside out
func _hull(arrays: Array, t: float) -> Array:
	var h := arrays.duplicate(true)
	var verts: PackedVector3Array = h[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = h[Mesh.ARRAY_NORMAL]
	# vertices that share a spot (a box's corners) move together, along their averaged normal
	var sums := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 1e4).round())
		sums[key] = sums.get(key, Vector3.ZERO) + normals[i]
	for i in verts.size():
		var n: Vector3 = sums[Vector3i((verts[i] * 1e4).round())].normalized()
		verts[i] += n * t
	h[Mesh.ARRAY_VERTEX] = verts
	var idx: PackedInt32Array = h[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		var a := idx[i + 1]
		idx[i + 1] = idx[i + 2]
		idx[i + 2] = a
	h[Mesh.ARRAY_INDEX] = idx
	return h


## a grid of w x d metres (nx x nz cells) whose height is height(x, z), centred on pos
func _heightfield(parent: Node3D, w: float, d: float, nx: int, nz: int, height: Callable, mat: StandardMaterial3D, pos: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in nz:
		for ix in nx:
			var x0 := -w / 2.0 + w * ix / nx
			var x1 := -w / 2.0 + w * (ix + 1) / nx
			var z0 := -d / 2.0 + d * iz / nz
			var z1 := -d / 2.0 + d * (iz + 1) / nz
			var a := Vector3(x0, height.call(x0, z0), z0)
			var b := Vector3(x1, height.call(x1, z0), z0)
			var c := Vector3(x1, height.call(x1, z1), z1)
			var e := Vector3(x0, height.call(x0, z1), z1)
			for v in [a, c, b, a, e, c]:
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "intro_ground"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi, true)
	mi.position = pos
	return mi


## put the intro's materials in meta, as fish_tank.gd does, so room_materials.gd styles them
func _register() -> void:
	for name: String in _mats:
		if _meta.materials.has(name):
			continue
		var m: StandardMaterial3D = _mats[name]
		var lin := m.albedo_color.srgb_to_linear()
		var info := {
			"kind": m.get_meta("kind", "toon"),
			"color": [lin.r, lin.g, lin.b],
			"strength": float(m.get_meta("strength", 0.0)),
		}
		if m.get_meta("texture", false):
			info["texture"] = true
		_meta.materials[name] = info
