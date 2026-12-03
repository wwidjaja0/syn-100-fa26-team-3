extends Node
## What the cabin does to the saltwater reef tank's water. It moves the values in
## tank/tank_panel.gd's readings (the panel and its bars follow).
##
##   the air: the water settles toward the cabin's temperature (room/cabin_climate.gd) plus LAMP_HEAT
##     from the tank's own lamp, warming or cooling, faster the bigger the gap. The pressure lantern's
##     heat is most of why the cabin is hot; an ice bottle takes a quick ICE_DEGREES out
##     (tank/reef_fixes.gd).
##   oxygen: settles toward reef_fixes.gd's oxygen_goal(): what seawater holds at this temperature,
##     less what the rotting food and waste use up, the gap closed faster by an aerator. Water
##     changes give it a bump that fades over OXYGEN_SECONDS.
##   evaporation: the open tank loses water, faster when it's warm and the air is dry (about 1-2 % a
##     day, as a real one does; overnight, at lights out, it loses NIGHT_SHARE of a day's worth). The salt stays
##     behind, so the level drops and the salinity climbs. And it undoes a water change: while the water
##     turns over, the cabin's CO2-heavy air dissolves back in, so the pH drifts back toward where the
##     cabin pushes it (PH_CABIN, plus what the sea lettuce adds), DRIFT_LITRES of evaporation at a
##     time. Water changes buy time; the lasting fixes cut what's behind the problem (reef_fixes.gd).
##   PURE WATER (from the UV purifier, room/water_filter.gd) in a tank slot is a top-off: it puts back
##     what evaporated, so the level rises and the salinity falls. It has no salt and no buffer, so it
##     does nothing for pH (it thins the buffer a little).
##   SALTWATER (pure water + reef salt, crafting/crafting.gd) in a tank slot is a water change, the
##     canon fix: JUG_LITRES of old water out, the same of new seawater in, at 35 ppt and pH 8.2 with
##     oxygen in it. Salinity and temperature mix by volume. pH and oxygen move CHANGE_SHARE of the way:
##     more than a real 20 L change in a 260 L tank would (about 8 %), so it shows within a few jugs.
## Either way the jerrycan goes back under the purifier, with what didn't fit still in it. Pure water
## on a tank already at the line isn't poured at all: the jerrycan goes back into the inventory.

const TEMP := 0                         # rows of tank_panel.gd's readings
const PH := 1
const OXYGEN := 2
const SALINITY := 3
const LEVEL := 4
const FULL_LITRES := 260.0              # the tank at 100 %
const JUG_LITRES := 20.0
const WARM_PER_DEGREE := 1.0 / 420.0    # degC a second, per degC between the cabin and the water
const LAMP_HEAT := 0.4                  # degC the tank's lamp keeps it above the cabin
const OXYGEN_SECONDS := 300.0           # time constant of the oxygen settling (shorter with an aerator)
const TEMP_CAP := 34.0                  # the gauge's top: the water stops climbing here
## A warm, open reef tank loses about 1-2 % of its water a day: 4 L of 260 at EVAP_TEMP in half-saturated
## air, doubling every EVAP_SPAN degC warmer and in proportion to how dry the air is. Topping off every
## few days is normal reef keeping; leave it a week and the salinity creeps past 38 ppt.
const EVAP_PER_DAY := 4.0               # litres
const EVAP_TEMP := 30.0
const EVAP_SPAN := 10.0
const DAY_SECONDS := 720.0              # the play time a day's rates are spread over (12 min)
const NIGHT_SHARE := 0.4                # lights out to morning (pendant.gd) evaporates this much of a day's
const MIN_LEVEL := 60.0                 # % the water can't evaporate below (weeks of neglect)
const FULL_MARGIN := 0.5                # litres short of full that still counts as full
const DRIFT_LITRES := 3.0               # evaporating this much takes pH and oxygen ~63 % back
const PH_CABIN := 7.74                  # where the cabin's air holds the pH
const NEW_SALINITY := 35.0              # freshly mixed seawater
const NEW_PH := 8.2
const NEW_OXYGEN := 6.8
const PURE_OXYGEN := 7.0                # rainwater is near saturated with oxygen
const PURE_PH_DROP := 0.01              # what a jerrycan of unbuffered water does to the pH
const CHANGE_SHARE := 0.3               # share of the gap a saltwater change closes for pH and oxygen

var _main: Node
var _day := 1


func setup(main: Node) -> void:
	_main = main
	_day = GameState.day
	main.tank_panel.changed.connect(_on_slots_changed)


func litres() -> float:
	return _main.tank_panel.readings[LEVEL].value / 100.0 * FULL_LITRES


## per frame, from main.gd. delta in seconds.
func update(delta: float) -> void:
	if GameState.day != _day:           # the night just passed: its share of a day
		_day = GameState.day
		_settle(DAY_SECONDS * NIGHT_SHARE)
	_settle(delta)


## seconds of the cabin working on the water
func _settle(seconds: float) -> void:
	var r: Array = _main.tank_panel.readings
	var fixes = _main.reef_fixes
	var goal: float = minf(_main.climate.temp + LAMP_HEAT, TEMP_CAP)
	r[TEMP].value += (goal - r[TEMP].value) * (1.0 - exp(-seconds * WARM_PER_DEGREE))
	r[TEMP].value -= fixes.take_ice_cooling()
	var o2_goal: float = fixes.oxygen_goal(r[TEMP].value)
	r[OXYGEN].value += (o2_goal - r[OXYGEN].value) * (1.0 - exp(-seconds * fixes.exchange() / OXYGEN_SECONDS))
	evaporate(evap_rate() * seconds)


## litres a second evaporating now
func evap_rate() -> float:
	var r: Array = _main.tank_panel.readings
	var dry: float = (1.0 - _main.climate.humid) / 0.5
	return EVAP_PER_DAY / DAY_SECONDS * pow(2.0, (r[TEMP].value - EVAP_TEMP) / EVAP_SPAN) * dry


## water out, salt stays, and the cabin's air takes back the pH
func evaporate(lost: float) -> void:
	var r: Array = _main.tank_panel.readings
	var v := litres()
	lost = minf(lost, v - FULL_LITRES * MIN_LEVEL / 100.0)
	if lost <= 0.0:
		return
	r[SALINITY].value *= v / (v - lost)
	r[LEVEL].value = (v - lost) / FULL_LITRES * 100.0
	var k := 1.0 - exp(-lost / DRIFT_LITRES)
	r[PH].value += (PH_CABIN + _main.reef_fixes.ph_shift() - r[PH].value) * k


## an item went into a tank slot: a jerrycan of pure water or saltwater is poured in at once
func _on_slots_changed() -> void:
	var panel = _main.tank_panel
	for i in panel.contents.size():
		var item: ItemData = panel.contents[i]
		if item == null:
			continue
		if not item.id in ["pure_water", "saltwater"]:
			if item.id in ["battery_aerator", "aerator", "ice_bottle", "sea_lettuce"]:
				panel.contents[i] = null
				if not _main.reef_fixes.install(item.id):      # not used: back into the inventory
					_main.ui.inventory.fly(item, panel.slot_rect(i).get_center(), _main.clock)
			continue
		panel.contents[i] = null
		if item.id == "saltwater":
			water_change()
			_main.water_filter.return_jug()
		elif room() < FULL_MARGIN:          # full already: hand the jerrycan back, still full
			_main.ui.inventory.fly(item, panel.slot_rect(i).get_center(), _main.clock)
			UiSounds.play("back")
			_main.interactions.say("tank_full")
		else:
			var add := top_off()
			_main.water_filter.return_jug((JUG_LITRES - add) / JUG_LITRES)


## litres the tank is short of full
func room() -> float:
	return FULL_LITRES - litres()


## PURE WATER: back up toward full, the salt spread through more water. Returns the litres poured
## (what's left stays in the jerrycan).
func top_off() -> float:
	var r: Array = _main.tank_panel.readings
	var v := litres()
	var add := minf(JUG_LITRES, room())
	var f := add / (v + add)
	r[SALINITY].value *= v / (v + add)
	r[TEMP].value += (_main.climate.temp - r[TEMP].value) * f
	r[OXYGEN].value += (PURE_OXYGEN - r[OXYGEN].value) * f
	r[PH].value -= PURE_PH_DROP * add / JUG_LITRES
	r[LEVEL].value = (v + add) / FULL_LITRES * 100.0
	_main.sounds.play("pour", "tank")
	_main.interactions.say("tank_top_off")
	return add


## SALTWATER: a water change, the level unchanged
func water_change() -> void:
	var r: Array = _main.tank_panel.readings
	var f := minf(JUG_LITRES / litres(), 1.0)
	r[SALINITY].value += (NEW_SALINITY - r[SALINITY].value) * f
	r[TEMP].value += (_main.climate.temp - r[TEMP].value) * f
	r[PH].value += (NEW_PH - r[PH].value) * CHANGE_SHARE
	r[OXYGEN].value += (NEW_OXYGEN - r[OXYGEN].value) * CHANGE_SHARE
	_main.sounds.play("pour", "tank", 0.9)
	_main.interactions.say("tank_water_change")
