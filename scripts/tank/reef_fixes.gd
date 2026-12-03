extends Node
## The reef's heat and oxygen, what's behind them in the cabin, and the player's fixes for them.
## tank/tank_water.gd asks this where the water is heading; radio/fix_reports.gd tells the other
## cabins what the player did. Each problem has a quick fix that works in this tank only and fails,
## and a fix at the source that lasts and carries over to the ocean:
##
##   HEAT     the pressure lantern on the crates by the tank burns all day, hot and bright: about
##            700 W, as much heat as seven people, in a sealed cabin (room/cabin_climate.gd adds
##            LANTERN_HEAT while it's lit). The pendant light is already on, so it isn't needed.
##            Putting it out (click it, after a first look) is the SOURCE fix: stop burning fuel,
##            what actually cools the ocean in the long run. The ICE BOTTLE (ice pack + bottle) in a
##            tank slot is the QUICK fix: it cools the water ICE_DEGREES as it melts over
##            ICE_SECONDS, then the heat comes back. There are only two ice packs and no freezer.
##   OXYGEN   the auto-feeder on the hood drops food four times a day. What the fish don't eat rots
##            on the sand, and the bacteria breaking it down use up the oxygen: `nutrients`, the
##            tank's load of rotting food and waste. Turning the feeder down (click it, after a
##            first look) is the SOURCE fix, as cutting fertilizer runoff is for the ocean's dead
##            zones: the leftovers break down over a day or two and the oxygen climbs back. The
##            BATTERY AERATOR (air pump + airline tube, then + the spare battery) in a tank slot is the
##            QUICK fix: bubbles stir the surface so oxygen gets in faster (AERATOR_EXCHANGE), until
##            the battery runs flat after AERATOR_SECONDS.
##   KELP     the tank's kelp is a cold-water seaweed, dying at 31 degC, and rotting (KELP_ROT adds to
##            the load). SEA LETTUCE from the cabinet in a tank slot replaces it: a warm-water seaweed
##            that takes up CO2 (pH up LETTUCE_PH) and nutrients while it grows. It's a LOCAL fix:
##            after LETTUCE_DAYS it sporulates and falls apart, as real sea lettuce blooms do, and
##            what it took up goes back in the water (LETTUCE_CRASH).
##
## Oxygen in seawater: saturation is about 6.2 mg/L at 30 degC, ~0.12 less per degC warmer
## (sat_oxygen()). Where the tank settles is saturation minus what the rotting food uses up,
## divided by how fast the surface takes oxygen back in (the aerator's job).

signal changed

const LANTERN_HEAT := 3.0               # degC the burning lantern adds to the sealed cabin
const SAT_AT_30 := 6.2                  # mg/L oxygen in seawater at saturation, 30 degC
const SAT_PER_DEGREE := 0.12            # ... and less for every degC warmer
const DEMAND := 2.45                    # mg/L the oxygen sits below saturation at a load of 1
const FEED_HIGH := 0.85                 # the load the feeder keeps the tank at, four times a day...
const FEED_LOW := 0.10                  # ... and once a day (the fish eat it all)
const KELP_ROT := 0.15                  # the dying kelp's share of the load
const LETTUCE_UPTAKE := 0.12            # the growing sea lettuce takes this much back up
const LETTUCE_CRASH := 0.35             # what it lets go of when it falls apart
const LETTUCE_PH := 0.12                # pH it adds while it grows, taking CO2 out of the water
const LETTUCE_DAYS := 2                 # days from planting to its crash
const NUTRIENT_SECONDS := 450.0         # time constant of the load settling (rot takes a day or two)
const AERATOR_EXCHANGE := 3.0           # how many times faster the bubbling surface takes in oxygen
const AERATOR_SECONDS := 720.0          # the battery runs the pump about a day (DAY_SECONDS of play)
const ICE_DEGREES := 1.5                # degC a whole ice bottle takes out of the tank as it melts
const ICE_SECONDS := 240.0              # its melt, in play seconds (a third of a day)
const NIGHT_SECONDS := 288.0            # lights out to morning counts as this much time (tank_water's
										# DAY_SECONDS * NIGHT_SHARE)

var lantern_lit := true
var feeder_high := true
var nutrients := FEED_HIGH + KELP_ROT   # the tank's load of rotting food and waste (1 at the start)
var aerator := ""                       # "", "running" or "flat"
var aerator_left := 0.0                 # seconds of battery
var ice := 0.0                          # 0 no ice in the tank .. 1 a whole frozen bottle
var lettuce := ""                       # "", "growing" or "crashed"
var lettuce_day := 0                    # the day it was planted
var _ice_cooling := 0.0                 # degC melted ice has taken out, not yet given to the water

var _main: Node
var _day := 1
var _lantern_mats: Array[String] = []
var _gear := {}                         # name -> Node3D in the tank scene
var _ice_tf: Transform3D


func setup(main: Node, room: Node3D) -> void:
	_main = main
	_day = GameState.day
	for m: String in main.meta.materials:
		if m.begins_with("mat_burner_flame_") or m.begins_with("mat_interior_flame_glow_"):
			_lantern_mats.append(m)
	for n in ["AeratorGear", "IceBottle", "IceBlock", "SeaLettuce", "Mulm", "Kelp1", "Kelp2"]:
		_gear[n] = room.find_child(n, true, false)
	if _gear.IceBlock:
		_ice_tf = _gear.IceBlock.transform


## mg/L of oxygen seawater holds at saturation at temp degC
static func sat_oxygen(temp: float) -> float:
	return SAT_AT_30 - SAT_PER_DEGREE * (temp - 30.0)


## where the tank's oxygen is heading at water temp degC
func oxygen_goal(temp: float) -> float:
	return maxf(sat_oxygen(temp) - DEMAND * nutrients / exchange(), 0.5)


## how fast the surface takes oxygen in, relative to still water
func exchange() -> float:
	return AERATOR_EXCHANGE if aerator == "running" else 1.0


## pH the sea lettuce adds while it grows
func ph_shift() -> float:
	return LETTUCE_PH if lettuce == "growing" else 0.0


## degC the cabin's air is warmer for the lantern (room/cabin_climate.gd)
func lantern_heat() -> float:
	return LANTERN_HEAT if lantern_lit else 0.0


func kelp_here() -> bool:
	return lettuce == ""


## the load the tank is settling toward
func _nutrient_goal() -> float:
	var goal := FEED_HIGH if feeder_high else FEED_LOW
	if kelp_here():
		goal += KELP_ROT
	elif lettuce == "growing":
		goal -= LETTUCE_UPTAKE
	return maxf(goal, 0.0)


## per frame, from main.gd (before tank_water.gd). delta in seconds.
func update(delta: float) -> void:
	if GameState.day != _day:           # the night just passed
		_day = GameState.day
		_pass(NIGHT_SECONDS)
		if lettuce == "growing" and GameState.day >= lettuce_day + LETTUCE_DAYS:
			lettuce = "crashed"
			nutrients += LETTUCE_CRASH
			_main.fix_reports.failed("lettuce")
			changed.emit()
	_pass(delta)
	_show()


## let seconds of time go by: the load settles, the battery drains, the ice melts
func _pass(seconds: float) -> void:
	nutrients += (_nutrient_goal() - nutrients) * (1.0 - exp(-seconds / NUTRIENT_SECONDS))
	if aerator == "running":
		aerator_left -= seconds
		if aerator_left <= 0.0:
			aerator = "flat"
			_main.fix_reports.failed("aerator")
			changed.emit()
	if ice > 0.0:
		var melted := minf(ice, seconds / ICE_SECONDS)
		ice -= melted
		_ice_cooling += ICE_DEGREES * melted
		if ice <= 0.0:
			_main.fix_reports.failed("ice")
			changed.emit()


## degC the melting ice has taken out of the tank since tank_water.gd last asked
func take_ice_cooling() -> float:
	var c := _ice_cooling
	_ice_cooling = 0.0
	return c


func _show() -> void:
	var tank = _main.fish_tank
	tank.bubbles_on = aerator == "running"
	tank.flakes_on = feeder_high
	if _gear.AeratorGear:
		_gear.AeratorGear.visible = aerator != ""
	_main.materials.set_param("fishtank_aerator_led", "emission_energy", 3.0 if aerator == "running" else 0.0)
	_main.materials.set_param("fishtank_feeder_led", "emission_energy", 3.0 if feeder_high else 0.8)
	if _gear.IceBottle:
		_gear.IceBottle.visible = ice > 0.0
		var k := maxf(ice, 0.05)
		_gear.IceBlock.transform = Transform3D(_ice_tf.basis.scaled(Vector3(k, 1.0, 1.0)), _ice_tf.origin)
	if _gear.SeaLettuce:
		_gear.SeaLettuce.visible = lettuce != ""
		# pale aqua while it grows; crashed, it goes cream, slumps and shrinks as it falls apart
		var c := Color(0.65, 0.87, 0.84) if lettuce == "growing" else Color(0.98, 0.89, 0.69)
		_gear.SeaLettuce.scale = Vector3.ONE if lettuce == "growing" else Vector3(0.8, 0.4, 0.8)
		var lin := c.srgb_to_linear()
		_main.materials.set_param("fishtank_sea_lettuce", "emission", Vector3(lin.r, lin.g, lin.b))
	for n in ["Kelp1", "Kelp2"]:
		if _gear[n]:
			_gear[n].visible = kelp_here()
	if _gear.Mulm:
		var s := clampf(nutrients / (FEED_HIGH + KELP_ROT), 0.0, 1.3)
		_gear.Mulm.visible = s > 0.12
		_gear.Mulm.scale = Vector3(maxf(s, 0.1), 1.0, maxf(s, 0.1))
	for m in _lantern_mats:
		if not lantern_lit:
			_main.materials.set_param(m, "emission_energy", 0.0)



# ---------------------------------------------------------------- the player's fixes
## a click on the lantern: the first look says what it's doing, the next puts it out for good
func click_lantern() -> void:
	if not lantern_lit:
		_main.interactions.say("lantern_is_out")
	elif not GameState.flag("dlg_inspect_lantern_seen"):
		_main.interactions.say("inspect_lantern")
	else:
		lantern_lit = false
		_main.ambience.lantern_off()
		UiSounds.play("click")
		_main.interactions.say("lantern_out")
		_main.fix_reports.record("lantern")
		changed.emit()


## a click on the auto-feeder: the first look, then turning it down to once a day
func click_feeder() -> void:
	if not feeder_high:
		_main.interactions.say("feeder_is_low")
	elif not GameState.flag("dlg_inspect_feeder_seen"):
		_main.interactions.say("inspect_feeder")
	else:
		feeder_high = false
		UiSounds.play("click")
		_main.interactions.say("feeder_down")
		_main.fix_reports.record("feeder")
		changed.emit()


func lantern_label() -> String:
	if not lantern_lit:
		return "PRESSURE LANTERN (OUT)"
	return "PUT OUT THE LANTERN" if GameState.flag("dlg_inspect_lantern_seen") else "PRESSURE LANTERN"


func feeder_label() -> String:
	if not feeder_high:
		return "AUTO-FEEDER (ONCE A DAY)"
	return "TURN THE FEEDER DOWN" if GameState.flag("dlg_inspect_feeder_seen") else "AUTO-FEEDER (4X A DAY)"


## an item went into a tank slot (tank_water.gd). True if it was one of these fixes and was used.
func install(id: String) -> bool:
	match id:
		"battery_aerator":
			if aerator == "running":
				_main.interactions.say("aerator_already")
				return false
			aerator = "running"
			aerator_left = AERATOR_SECONDS
			_main.interactions.say("aerator_on")
			_main.fix_reports.record("aerator")
		"aerator":
			_main.interactions.say("aerator_no_power")
			return false
		"ice_bottle":
			ice = 1.0
			_main.interactions.say("ice_in")
			_main.fix_reports.record("ice")
		"sea_lettuce":
			if lettuce == "growing":
				return false
			lettuce = "growing"
			lettuce_day = GameState.day
			_main.interactions.say("lettuce_planted")
			_main.fix_reports.record("lettuce")
		_:
			return false
	_main.sounds.play("plop", "tank")
	changed.emit()
	return true
