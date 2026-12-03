extends Node
## The reef tank's fish, and how the water is treating them. main.gd creates it as `main.fish_health`
## and runs it after tank/tank_water.gd each frame.
##
## Hot water and too little oxygen wear the fish down. `health` (1 healthy .. 0) falls by DROP a day
## at the worst (the water at HEAT_FULL or hotter AND at OXYGEN_FULL or less), so left alone the fish
## are dead in DAYS days: the first overnight into day 3, the last as day 3 ends. Each problem is half
## of it: fix only the heat or only the oxygen and they last twice as long; fix both and they slowly
## recover (RECOVER a day). A dead fish stays dead.
##
## "A day" here is the game's day, however long the player takes over it: each day can take off at
## most DROP (a day's worth, DAY_SECONDS of play, at the worst water). Whatever the day hasn't used
## yet is used up overnight at the night's water, so a quick day costs as much as a long one, and
## the fish always last the same number of days.
##
## What it looks like (room/fish_tank.gd draws it from `fish_tank.fish_state`):
##   OK        swimming as usual (gulping at the surface while the oxygen is low)
##   STRESSED  below STRESSED_AT: slower, paler, hanging near the surface
##   SICK      below SICK_AT: barely moving, tilted, sinking, washed out
##   dead      belly up at the surface, one by one as health passes each fish's DIES_AT
## The player says so as it gets worse ("fish_stressed", "fish_sick", "fish_died", "fish_all_dead"
## in data/dialogue.json), and when they pull through ("fish_better"). The tank panel shows it.

const DAYS := 3.0
const DROP := 1.0 / DAYS                # health a day at the worst water
const RECOVER := 0.15                   # health a day back in safe water
const DAY_SECONDS := 720.0              # play seconds that count as a whole day (tank_water's)
const HEAT_SAFE := 29.0                 # degC: the tank panel's safe band tops out here...
const HEAT_FULL := 30.5                 # ... and from here the heat does its worst
const OXYGEN_SAFE := 5.0                # mg/L: the safe band's bottom...
const OXYGEN_FULL := 4.0                # ... and from here down, its worst
const STRESSED_AT := 0.67
const SICK_AT := 0.34
## the fish in fish_tank.gd's order: the clownfish (hardy), the yellow tang (delicate), two blue
## chromis. Each dies once health is at or below its number.
const DIES_AT := [0.0, 0.32, 0.18, 0.08]
const NAMES := ["CLOWNFISH", "YELLOW TANG", "BLUE CHROMIS", "BLUE CHROMIS"]

var health := 1.0
var frozen := false                     # the F9 menu stops their clock (they still show how they are)
var dead: Array[bool] = []
var _main: Node
var _day := 1
var _budget := DAY_SECONDS              # seconds of today not yet counted
var _severity := 0.0                    # this frame's, 0 (safe water) .. 1 (the worst)
var _said := ""                         # the worst state the player has remarked on


func setup(main: Node) -> void:
	_main = main
	_day = GameState.day
	for i in DIES_AT.size():
		dead.append(false)


## 0..1 how hard the water is on the fish right now
func severity() -> float:
	var r: Array = _main.tank_panel.readings
	var heat := clampf((r[0].value - HEAT_SAFE) / (HEAT_FULL - HEAT_SAFE), 0.0, 1.0)
	var oxygen := clampf((OXYGEN_SAFE - r[2].value) / (OXYGEN_SAFE - OXYGEN_FULL), 0.0, 1.0)
	return (heat + oxygen) / 2.0


func alive() -> int:
	return dead.count(false)


## "OK", "STRESSED", "SICK" or "ALL DEAD"
func state() -> String:
	if alive() == 0:
		return "ALL DEAD"
	if health < SICK_AT:
		return "SICK"
	if health < STRESSED_AT:
		return "STRESSED"
	return "OK"


## the tank panel's line (beside its title, so short): how they are, or how many have died
func label() -> String:
	var lost := dead.size() - alive()
	if lost == dead.size():
		return "ALL FISH DEAD"
	if lost > 0:
		return "%d/%d FISH DEAD" % [lost, dead.size()]
	return "FISH " + state()


## per frame, from main.gd (after tank_water.gd). delta in seconds.
func update(delta: float) -> void:
	if frozen:
		_show()
		return
	var now := severity()
	if GameState.day != _day:            # the night: the rest of the day goes at the night's water
		_day = GameState.day
		_wear(_budget, (now + _severity) / 2.0)
		_budget = DAY_SECONDS
	_severity = now
	var use := minf(delta, _budget)
	_budget -= use
	_wear(use, now)
	_show()


## let seconds of the day go by at a severity
func _wear(seconds: float, sev: float) -> void:
	var rate := DROP * sev if sev > 0.01 else -RECOVER
	health = clampf(health - rate * seconds / DAY_SECONDS, 0.0, 1.0)
	for i in dead.size():
		if not dead[i] and health <= DIES_AT[i] + 1e-6:
			dead[i] = true
			_main.fix_reports.notice("fish_all_dead" if alive() == 0 else "fish_died")
	var s := state()
	if s == "OK" and _said in ["STRESSED", "SICK"]:
		_said = "OK"
		_main.fix_reports.notice("fish_better")
	elif s in ["STRESSED", "SICK"] and _rank(s) > _rank(_said):
		_said = s
		_main.fix_reports.notice("fish_" + s.to_lower())


static func _rank(s: String) -> int:
	return ["", "OK", "STRESSED", "SICK"].find(s)


## hand fish_tank.gd how each fish should look
func _show() -> void:
	var r: Array = _main.tank_panel.readings
	var gasping := clampf((OXYGEN_SAFE - r[2].value) / (OXYGEN_SAFE - OXYGEN_FULL), 0.0, 1.0)
	var weak := clampf((1.0 - health) / (1.0 - SICK_AT), 0.0, 1.0)     # 0 healthy .. 1 sick
	var sick := clampf((SICK_AT - health) / SICK_AT, 0.0, 1.0)         # 0 until sick .. 1 dying
	var states: Array = []
	for i in dead.size():
		states.append({
			"dead": dead[i],
			"speed": lerpf(1.0, 0.25, weak),
			"lift": gasping * (1.0 - sick) * 0.8 + weak * 0.3 * (1.0 - sick),
			"sink": sick,
			"pale": 0.65 * weak,
		})
	_main.fish_tank.fish_state = states
