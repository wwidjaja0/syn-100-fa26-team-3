extends Node
## The game's rules for the room: what each object is called and what clicking it does.
## This is the file to edit when adding or changing an interaction.
##
## To make an object interactable (full walkthrough in docs/HOW_TO.md):
##   1. it needs an object group: GROUPS in pipeline/godot/export_glb.py, then re-export the room;
##   2. give it a hover label in LABELS below;
##   3. say what a click does in click(), and what using an item on it does in use_item().
## Story progress goes in GameState (flags, contacted stations); carried items in InventoryManager.
##
## The ham radio: while it's broken, a click opens the close-up. The player's thoughts on it
## play (dialogue "inspect_radio_broken") and the close-up shows slots for its missing speaker and
## battery (radio/radio_repair.gd); filling both fixes it (flag "radio_fixed").
## Once it's fixed, a click answers an incoming call if one is waiting, otherwise it opens the
## cabin log (also J or L). A red ! sits above the radio for an incoming call, and for the radio
## itself after the story has pointed at it and it is still broken. The battery and the speaker
## stay unmarked: those are found by looking.
##
## The hole under the window (room/leak.gd): the game starts with a sandbag thrown off it and the
## storm running in. Clicking the sandbags drops the bag back in; a red ! marks them once the cabin
## has pointed the leak out. The hanging lamp's pull chain (room/pendant.gd) ends the day, but not
## while water is still coming in.
##
## The reef's water: the UV purifier under the window (room/water_filter.gd) fills a jerrycan with
## PURE WATER while the shutters are open and it rains (its gutter on the sill catches it). The open
## sack of reef salt by the cabinet (room/salt_bag.gd) gives REEF SALT, which cakes in damp air; the
## gauges above the workbench show the cabin's humidity and temperature (room/cabin_climate.gd). Pure
## water + salt on the workbench make SALTWATER; either goes in the tank's slots (tank/tank_water.gd).
##
## The reef's heat and oxygen (tank/reef_fixes.gd): the pressure lantern on the crates by the tank
## and the auto-feeder on its hood are what's behind them; a first click looks, the next puts the
## lantern out / turns the feeder down for good. The supply cabinet opens into a close-up of its
## shelves (views/cabinet_view.gd, room/supplies.gd) with an air pump, sea lettuce, ice packs and
## bottles; the airline tube on the floor by the tank and the spare battery in the dock go with them.
## Fixes go in the tank's slots, and the radio then reports them (radio/fix_reports.gd).

## hover text per object group. Capitals, and only the pixel font's characters
## (A-Z 0-9 . , ' - : ? ! ( ) / + = %). Groups not listed here can't be hovered or clicked.
const LABELS := {
	"shutters": "STORM SHUTTERS", "cabinet": "SUPPLY CABINET", "microfiche": "MICROFICHE MAP", "speaker": "PA SPEAKER",
	"radio": "HAM RADIO (BROKEN)", "jar": "DRIED MUSHROOMS", "papers": "ROLLING PAPERS", "bench": "WORKBENCH",
	"lantern": "LANTERN", "instruments": "WEATHER GAUGES", "power": "POWER STATION", "filter": "UV PURIFIER",
	"crates": "SUPPLY CRATES", "sandbags": "SANDBAGS", "flashlight": "FLASHLIGHT", "battery": "BATTERY",
	"tank": "REEF TANK", "tank_gauges": "TANK GAUGES", "pendant": "PULL CHAIN: LIGHTS OUT", "jug": "JERRYCAN", "salt": "REEF SALT MIX",
	"battery2": "SPARE BATTERY", "feeder": "AUTO-FEEDER", "airline": "AIRLINE TUBE",
}

var _main: Node
var _after_dialogue := Callable()       # runs once the dialogue box closes (see then_after_dialogue())


func setup(main: Node) -> void:
	_main = main


## per frame, from main.gd: runs the action waiting for the dialogue box to close
func update() -> void:
	if _after_dialogue.is_valid() and not _main.ui.dialogue.is_active():
		var action := _after_dialogue
		_after_dialogue = Callable()
		action.call()


## can the cursor pick this group? (the open window's sky only while the shutters are open)
func hoverable(group: String) -> bool:
	if _main.pendant.busy():
		return false
	return LABELS.has(group) or (group == "sky" and _main.shutters.is_open)


## the label to show while hovering a group, given the item held on the cursor (or null)
func label_for(group: String, held: ItemData) -> String:
	var name: String = "CLOSE SHUTTERS" if group == "sky" else LABELS.get(group, "")
	if group == "radio" and GameState.flag("radio_fixed"):
		if _main.ui.dialogue.has_pending_radio():
			name = "INCOMING SIGNAL"
		elif _main.fix_reports.unreported() != "":
			name = "REPORT THE FIX TO THE OTHER CABINS"
		else:
			name = "CABIN LOG"
	elif group == "sandbags" and _main.leak.leaking():
		name = "MOVE SANDBAG OVER THE HOLE"
	elif group == "filter":
		name = _main.water_filter.label()
	elif group == "jug":
		name = _main.water_filter.jug_label()
	elif group == "salt":
		name = _main.salt_bag.label()
	elif group == "instruments":
		name = _main.climate.label()
	elif group == "lantern":
		name = _main.reef_fixes.lantern_label()
	elif group == "feeder":
		name = _main.reef_fixes.feeder_label()
	if held != null and group == "salt" and held.id == "salt":
		return "PUT THE SALT BACK"
	if held != null and group == "cabinet" and _main.supplies.stocks(held.id):
		return "PUT THE %s BACK" % held.name
	if held != null and name != "":
		return "USE %s ON %s" % [held.name, name]
	return name


## a click on a room object with nothing in hand
func click(group: String) -> void:
	var clock: float = _main.clock
	match group:
		"shutters", "sky":
			_main.shutters.toggle()
			if _main.shutters.is_open and not _main.suppress_auto_dialogue:
				_main.ui.dialogue.start("inspect_shutters_open")
		"microfiche":
			_main.ui.open_panel("fiche", clock)
			GameState.set_flag("fiche_seen")
			say("tutorial_world_map")            # once only; it plays over the open map
		"radio":
			if not GameState.flag("radio_fixed"):
				_main.radio_view.enter(clock)    # main.gd calls inspect_broken_radio() once it settles
			elif _main.ui.dialogue.has_pending_radio():
				_main.ui.dialogue.answer_pending_radio(clock)
			elif _main.fix_reports.unreported() != "":
				_main.fix_reports.report()
			else:
				_main.ui.open_panel("journal", clock)
				UiSounds.play("click")
		"cabinet":
			_main.cabinet_view.enter(clock)      # the doors swing open as the camera moves in
		"jar":
			pick_up("jar", "jar")
		"papers":
			pick_up("papers", "papers")
		"speaker":
			say("inspect_speaker")
			then_after_dialogue(pick_up.bind("speaker", "speaker"))
		"battery":
			pick_up("battery", "battery")
		"battery2":
			pick_up("battery2", "battery")
		"airline":
			pick_up("airline", "airline")
		"lantern":
			_main.reef_fixes.click_lantern()
		"feeder":
			_main.reef_fixes.click_feeder()
		"bench":
			_main.crafting.enter(clock)
		"tank", "tank_gauges":
			_main.tank_view.enter(clock)     # the first time, main.gd's hook plays inspect_tank()
		"sandbags":
			if _main.leak.leaking():
				_main.leak.plug()
				say("sandbag_plugged")
			else:
				_main.ui.dialogue.start("inspect_sandbags")
		"filter":
			_main.water_filter.click()
		"jug":
			_main.water_filter.click_jug()
		"pendant":
			_main.pendant.pull()
		"salt":
			_main.salt_bag.click()
		"instruments", "power", "crates", "flashlight":
			_main.ui.dialogue.start("inspect_" + group)


## an item held on the cursor was clicked on a room object. Return true if something happened.
## The item goes back to its slot either way; if the use consumes it, remove it here with
## InventoryManager.remove_item(item).
func use_item(item: ItemData, group: String) -> bool:
	if group == "radio" and not GameState.flag("radio_fixed"):
		_main.radio_view.enter(_main.clock)    # its parts go in the close-up's slots
		return true
	if group in ["tank", "tank_gauges"]:
		_main.tank_view.enter(_main.clock)     # items go in the close-up's slots
		return true
	if group == "salt" and item.id == "salt":
		_main.salt_bag.put_back(item)
		return true
	if group == "cabinet" and _main.supplies.stocks(item.id):
		_main.supplies.put_back(item)
		return true
	if group == "cabinet":
		_main.cabinet_view.enter(_main.clock)
		return true
	return false


## the red ! above the radio. Incoming dialogue, or the radio itself once the player has been
## told it is the way forward and it is still broken. Not the battery, the speaker, or any
## other click-around discovery.
func radio_alert() -> bool:
	if _main.landing_active or _main.active_view() != null:
		return false
	if GameState.flag("radio_fixed"):
		return _main.ui.dialogue.has_pending_radio() or _main.fix_reports.unreported() != ""
	return GameState.flag("dlg_radio_hint_seen") or GameState.flag("inspected_radio")


## the red ! above the sandbags: water is running in and the cabin has pointed it out
func leak_alert() -> bool:
	if _main.landing_active or _main.active_view() != null or _main.pendant.busy():
		return false
	return _main.leak.leaking() and GameState.flag("dlg_leak_seen")


## the close-up on the broken radio has settled (main.gd's _on_radio_view_entered): the player's
## thoughts on it. The repair slots are already showing (radio/radio_repair.gd).
func inspect_broken_radio() -> void:
	GameState.set_flag("inspected_radio")
	say("inspect_radio_broken")


## the tank close-up has settled: the first time, the player's thoughts on the reef and then on its
## readings (both once-only dialogues, so later visits go straight to the panel)
func inspect_tank() -> void:
	GameState.set_flag("seen_tank")
	say("inspect_tank")
	then_after_dialogue(func():
		say("inspect_tank_gauges")
		if _main.reef_fixes.kelp_here():
			then_after_dialogue(say.bind("inspect_kelp")))


## the cabinet close-up has settled: the first time, the tutorial's thoughts on the supplies
func inspect_cabinet() -> void:
	GameState.set_flag("seen_cabinet")
	say("tutorial_cabinet_opened")


## the workbench close-up has settled: the first time, the tutorial's thoughts on crafting
func inspect_workbench() -> void:
	GameState.set_flag("seen_workbench")
	say("tutorial_workbench")


## every stop on the tutorial is done: the cabinet, the fixed radio, the workbench, the tank and
## the map (main.gd plays "tutorial_complete" once this is true and nothing else is showing)
func tutorial_done() -> bool:
	for f in ["seen_cabinet", "radio_fixed", "seen_workbench", "seen_tank", "fiche_seen"]:
		if not GameState.flag(f):
			return false
	return true


## start a monologue from data/dialogue.json, unless the scripted demo is running
func say(id: String) -> void:
	if not _main.suppress_auto_dialogue:
		_main.ui.dialogue.start(id)


## run action as soon as no dialogue is showing: straight away (next frame) if say() showed
## nothing, e.g. a once-only monologue already seen
func then_after_dialogue(action: Callable) -> void:
	_after_dialogue = action


## take a prop: hide its group in the room and fly its icon into the inventory bar.
## item_id names res://items/<item_id>.tres. Does nothing while the bar is full. With hide = false
## the group stays in the scene for the caller to deal with.
func pick_up(group: String, item_id: String, hide := true) -> void:
	var bar = _main.ui.inventory
	if not bar.has_room():
		return
	var from: Vector2 = _main.picker.screen_point(group)
	if hide:
		_main.picker.groups[group].visible = false
	bar.fly(InventoryManager.get_item(item_id), from, _main.clock)
	GameState.set_flag("took_" + item_id)
	if item_id == "battery":
		_main.sounds.play("clunk", group)
