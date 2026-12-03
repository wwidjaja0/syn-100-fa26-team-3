extends Node
## Telling the other cabins over the radio what fixed the reef, and what they say back.
##
## Each fix the player makes (tank/reef_fixes.gd) is recorded here. Once the radio works, a red !
## marks it until the player clicks it to report the fix to the other cabins ("report_<fix>" in
## data/dialogue.json, said by the player). The answer comes over the radio on a later morning
## ("reply_<fix>", queued with the dialogue box's queue_radio()):
##
##   QUICK fixes (LOCAL: ice, aerator, sea lettuce) work in one tank and don't scale; the next day
##     another cabin says so. By then the fix is failing or has failed in the tank, too.
##   SOURCE fixes (lantern, feeder) carry over to the ocean: the next day nothing comes back; the
##     day after, good news.
##
## A reply comes from the station that asked about that problem (San Diego the heat, London the
## oxygen: STATION), so it waits until that station's call has come in; the days count from whichever
## came later, the report or the call.
##
## When a quick fix fails in the tank (the battery runs flat, the ice melts, the sea lettuce falls
## apart), the player notices: "<fix>_failed", as soon as nothing else is showing.

const LOCAL := ["ice", "aerator", "lettuce"]
const SOURCE := ["lantern", "feeder"]
const LOCAL_DELAY := 1                  # days from the report to the answer
const SOURCE_DELAY := 2
const STATION := {                      # who answers each fix (data/stations.json)
	"lantern": "w6_san_diego", "ice": "w6_san_diego", "lettuce": "w6_san_diego",
	"feeder": "g_london", "aerator": "g_london",
}

var done := {}                          # fix -> the day it was made
var reported := {}                      # fix -> the day it was reported
var answered := {}                      # fix -> true once its answer is queued
var heard_on := {}                      # station -> the day its call came in

var _main: Node
var _notices: Array[String] = []        # monologues waiting for a quiet moment


func setup(main: Node) -> void:
	_main = main
	GameState.station_contacted.connect(func(id: String): heard_on[id] = GameState.day)


## a fix was made in the tank
func record(fix: String) -> void:
	if not done.has(fix):
		done[fix] = GameState.day
		GameState.set_flag("fix_" + fix)


## a quick fix stopped working
func failed(fix: String) -> void:
	_notices.append(fix + "_failed")


## a monologue for the next quiet moment (tank/fish_health.gd: how the fish are doing)
func notice(id: String) -> void:
	if not id in _notices:
		_notices.append(id)


## the next fix still to report, or ""
func unreported() -> String:
	for fix: String in done:
		if not reported.has(fix):
			return fix
	return ""


## the player clicked the radio to report a fix: say it to the other cabins
func report() -> void:
	var fix := unreported()
	if fix == "":
		return
	reported[fix] = GameState.day
	_main.ui.dialogue.start("report_" + fix)


## per frame, from main.gd
func update() -> void:
	for fix: String in reported:
		if answered.has(fix):
			continue
		var station: String = STATION.get(fix, "")
		if station != "" and not GameState.is_contacted(station):
			continue                        # they haven't called yet
		var wait := LOCAL_DELAY if fix in LOCAL else SOURCE_DELAY
		var since: int = maxi(reported[fix], heard_on.get(station, 0))
		if GameState.day >= since + wait:
			answered[fix] = true
			_main.ui.dialogue.queue_radio("reply_" + fix)
	var quiet: bool = not _main.ui.dialogue.is_active() and _main.ui.panel == "" and not _main.pendant.busy() \
			and not _main.landing_active
	if quiet and not _notices.is_empty():
		_main.interactions.say(_notices.pop_front())
