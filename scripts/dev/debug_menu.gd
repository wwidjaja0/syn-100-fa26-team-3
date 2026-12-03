extends Node
## The F9 developer menu: every shortcut for testing, on pages, with the game's state live beside it.
##
##   F9 opens and closes it (Esc closes it too). LEFT / RIGHT (or A / D, Tab) change the page, or
##   click a page's tab. A line runs on its key (1..9, 0, then Q W E R T Y U I O P) or a click.
##
##   STORY   the intro, the leak, the radio, the tutorial, days and nights, time speed, new game
##   RADIO   stations and the map, the two calls, chatter, reporting fixes and their answers
##   REEF    each fix on and off, the tank's water (safe, as at the start, nudges, changes)
##   FISH    their health, killing and reviving them, freezing their clock
##   ITEMS   any item, the jerrycan, the cabinet, the salt, the batteries
##   WORLD   weather, lightning, shutters, cabinet, lights out, the camera
##   SOUND   any dialogue, music track, sound or voice
##
## The right-hand column is a live readout: frame rate and time speed, day and weather, the cabin,
## the tank's water and fixes, the fish, the radio, the inventory.
## Set ENABLED to false for a release build. To add a command, add a line to that page's list in
## _page_commands(): [label, Callable].

const Px := preload("res://scripts/ui/pixel_draw.gd")
const ENABLED := true
const ROW := 10                         # px per line
const MESSAGE_FRAMES := 72.0            # how long the feedback line stays (3 s)
const PAGES := ["STORY", "RADIO", "REEF", "FISH", "ITEMS", "WORLD", "SOUND"]
const KEYS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"]
const KEY_CODES := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0,
		KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P]
const BOX := Rect2(8, 8, 464, 254)
const LIST_W := 262                     # the commands' column; the readout takes the rest
const SPEEDS := [1.0, 4.0, 16.0]
## the tank's water, all in its safe bands (tank/tank_panel.gd's order)
const SAFE_WATER := [27.0, 8.15, 6.5, 35.0, 98.0]

var open := false
var page := 0

var _main: Node
var _message := ""
var _message_at := -1e9
var _start_water: Array = []            # the tank's readings as a new game starts
var _dlg_ids: Array = []                # every dialogue and radio call, for the SOUND page
var _dlg_i := 0
var _music_i := 0
var _sound_i := 0


func setup(main: Node) -> void:
	_main = main
	for r: Dictionary in main.tank_panel.readings:
		_start_water.append(r.value)
	var box = main.ui.dialogue
	_dlg_ids = box._dialogue_data.keys()
	for e: Dictionary in box._radio_chatter_pool:
		_dlg_ids.append(e.get("id", ""))
	_dlg_ids.sort()


## the open page's lines: [key shown, label, action]
func commands() -> Array:
	var out := []
	var cmds := _page_commands(PAGES[page])
	for i in mini(cmds.size(), KEYS.size()):
		out.append([KEYS[i], cmds[i][0], cmds[i][1]])
	return out


func _page_commands(name: String) -> Array:
	var m := _main
	var reef = m.reef_fixes
	match name:
		"STORY":
			return [
				["SKIP THE INTRO" if m.intro.playing else "REPLAY THE INTRO", _intro],
				["REOPEN THE LEAK" if not m.leak.leaking() else "PLUG THE LEAK", _leak],
				["BREAK THE RADIO" if GameState.flag("radio_fixed") else "FIX THE RADIO", _radio],
				["FINISH THE TUTORIAL", _finish_tutorial],
				["NEXT DAY (INSTANT)", func(): GameState.advance_day(); say("DAY %d" % GameState.day)],
				["LIGHTS OUT (THE NIGHT)", _night],
				["TIME SPEED X%d (NEXT)" % int(Engine.time_scale), _speed],
				["AUTO MONOLOGUES: " + ("OFF" if m.suppress_auto_dialogue else "ON"), _auto_dialogue],
				["FORGET SEEN DIALOGUE", _forget_dialogue],
				["CLOSE THE DIALOGUE BOX", func(): m.ui.dialogue.close(); say("CLOSED")],
				["NEW GAME (TITLE SCREEN)", func(): open = false; m.pause_menu.quit_to_title()],
			]
		"RADIO":
			return [
				["CONTACT NEXT STATION", _contact_next],
				["CONTACT ALL STATIONS", _contact_all],
				["REVEAL THE WHOLE MAP", func(): GameState.reveal(0, 0, 400); say("WHOLE MAP REVEALED")],
				["RESET THE MAP", func(): GameState.reset_map(); say("MAP RESET")],
				["SAN DIEGO CALLS NOW", _call.bind("mission1_call")],
				["LONDON CALLS NOW", _call.bind("mission2_call")],
				["RANDOM CHATTER NOW", _chatter],
				["ANSWER THE WAITING CALL", _answer],
				["REPORT THE NEXT FIX", _report],
				["REPORT EVERY FIX", _report_all],
				["DUE ANSWERS COME IN NOW", _replies_now],
				["OPEN THE MAP", func(): open = false; m.ui.open_panel("fiche", m.clock)],
				["OPEN THE CABIN LOG", func(): open = false; m.ui.open_panel("journal", m.clock)],
			]
		"REEF":
			return [
				["RELIGHT THE LANTERN" if not reef.lantern_lit else "PUT THE LANTERN OUT", _lantern],
				["FEEDER BACK UP" if not reef.feeder_high else "FEEDER DOWN", _feeder],
				["AERATOR: RUN FLAT" if reef.aerator == "running" else "AERATOR IN", _aerator],
				["ICE: MELT NOW" if reef.ice > 0.0 else "ICE BOTTLE IN", _ice],
				["SEA LETTUCE: CRASH" if reef.lettuce == "growing" else "SEA LETTUCE IN", _lettuce],
				["UNDO EVERY FIX", _undo_fixes],
				["WATER ALL SAFE", _set_water.bind(SAFE_WATER, "WATER ALL SAFE")],
				["WATER AS AT THE START", _set_water.bind(_start_water, "WATER AS AT THE START")],
				["WATER CHANGE (SALTWATER)", func(): m.tank_water.water_change(); say("WATER CHANGE")],
				["TOP OFF (PURE WATER)", func(): m.tank_water.top_off(); say("TOPPED OFF")],
				["TEMP +1 C", _nudge.bind(0, 1.0)],
				["TEMP -1 C", _nudge.bind(0, -1.0)],
				["OXYGEN +0.5", _nudge.bind(2, 0.5)],
				["OXYGEN -0.5", _nudge.bind(2, -0.5)],
				["PH +0.1", _nudge.bind(1, 0.1)],
				["PH -0.1", _nudge.bind(1, -0.1)],
				["WATER LEVEL -5 %", _nudge.bind(4, -5.0)],
			]
		"FISH":
			return [
				["ALL HEALTHY", _fish_health.bind(1.0, true)],
				["STRESSED", _fish_health.bind(0.6, false)],
				["SICK", _fish_health.bind(0.3, false)],
				["A DAY AT THE WORST WATER", _fish_wear],
				["KILL ONE FISH", _kill_one],
				["KILL THEM ALL", _kill_all],
				["REVIVE THE DEAD", _revive],
				["UNFREEZE THEIR CLOCK" if m.fish_health.frozen else "FREEZE THEIR CLOCK", _freeze_fish],
			]
		"ITEMS":
			var cmds := [
				["GIVE ALL ITEMS", _give_all_items],
				["CLEAR INVENTORY", _clear_inventory],
				["FILL THE JERRYCAN", func(): m.water_filter.fill = 1.0; say("JERRYCAN FULL")],
				["RESTOCK THE CABINET", func(): m.supplies.stock = m.supplies.STOCK.duplicate(); say("CABINET RESTOCKED")],
				["SALT: LOOSE" if m.salt_bag.cake > 0.5 else "SALT: CAKED", _salt],
				["BATTERIES CHARGED", func(): GameState.set_flag("battery_charged"); say("CHARGED")],
			]
			for id: String in _item_ids():
				cmds.append(["GIVE " + InventoryManager.get_item(id).name, _give.bind(id)])
			return cmds
		"WORLD":
			var cmds := [
				["WEATHER: %s (NEXT)" % String(m.weather.current).to_upper(), _next_weather],
				["LIGHTNING STRIKE", func(): m.weather.strike(); say("STRIKE")],
				["OPEN / SHUT THE SHUTTERS", func(): m.shutters.toggle(); say("SHUTTERS")],
				["OPEN / SHUT THE CABINET", func(): m.cabinet.toggle(); say("CABINET")],
				["CAMERA: THE TANK", _camera.bind(m.room_camera.CAM_MIN, "THE TANK")],
				["CAMERA: THE WORKBENCH", _camera.bind(m.room_camera._x_right, "THE WORKBENCH")],
				["CAMERA: THE SPEAKER CORNER", _camera.bind(m.room_camera.CAM_MAX, "THE SPEAKER CORNER")],
			]
			for w: String in m.weather.CYCLE:
				cmds.append(["WEATHER NOW: " + w.to_upper(), _weather.bind(w)])
			return cmds
		"SOUND":
			var music: Array = m.music._streams.keys()
			var sounds: Array = m.sounds._streams.keys()
			music.sort()
			sounds.sort()
			return [
				["DIALOGUE: " + _shown(_dlg_ids[_dlg_i]), _play_dialogue],
				["  NEXT DIALOGUE", func(): _dlg_i = (_dlg_i + 1) % _dlg_ids.size()],
				["  PREVIOUS DIALOGUE", func(): _dlg_i = (_dlg_i - 1 + _dlg_ids.size()) % _dlg_ids.size()],
				["MUSIC: " + _shown(music[_music_i % music.size()]), _play_music.bind(music)],
				["  NEXT TRACK", func(): _music_i = (_music_i + 1) % music.size()],
				["  STOP THE MUSIC", func(): m.music._fade_out(1.0); say("MUSIC STOPPED")],
				["SOUND: " + _shown(sounds[_sound_i % sounds.size()]), _play_sound.bind(sounds)],
				["  NEXT SOUND", func(): _sound_i = (_sound_i + 1) % sounds.size()],
				["VOICE: SAN DIEGO", _voice.bind("surfer", 4, "SAN DIEGO")],
				["VOICE: LONDON", _voice.bind("london", 6, "LONDON")],
			]
	return []


func toggle() -> void:
	open = ENABLED and not open
	UiSounds.play("click" if open else "back")


func run(i: int) -> void:
	var cmds := commands()
	if i >= 0 and i < cmds.size():
		UiSounds.play("click")
		cmds[i][2].call()


## a feedback line under the list
func say(msg: String) -> void:
	_message = msg
	_message_at = _main.clock


## a key while the menu is open; it takes every key
func key(code: int) -> void:
	var i := KEY_CODES.find(code)
	if i < 0 and code >= KEY_KP_0 and code <= KEY_KP_9:
		i = (code - KEY_KP_0 + 9) % 10
	if i >= 0:
		run(i)
	elif code in [KEY_RIGHT, KEY_D, KEY_TAB]:
		_turn(1)
	elif code in [KEY_LEFT, KEY_A]:
		_turn(-1)
	elif code in [KEY_ESCAPE, KEY_F9]:
		open = false


func _turn(by: int) -> void:
	page = (page + by + PAGES.size()) % PAGES.size()
	UiSounds.play("tick")


## a click while the menu is open: a tab, a line, or outside it to close
func click(p: Vector2) -> void:
	var tab := _tab_at(p)
	if tab >= 0:
		page = tab
		UiSounds.play("tick")
		return
	var row := _row_at(p)
	if row >= 0:
		run(row)
	elif not BOX.has_point(p):
		open = false


# ---------------------------------------------------------------- drawing
## draws the menu on the overlay; returns true when the cursor is over a line or a tab (hand cursor)
func draw(overlay: Control, cur: Vector2) -> bool:
	var cmds := commands()
	var r := BOX
	overlay.draw_rect(r, overlay.panel_lo)
	Px.frame(overlay, r, Px.WHITE)
	Px.text(overlay, "DEBUG  (F9 / ESC CLOSE, LEFT / RIGHT PAGE)", r.position + Vector2(6, 4), Px.WHITE)
	var hot_tab := _tab_at(cur)
	for i in PAGES.size():
		var tr := _tab_rect(i)
		if i == page:
			overlay.draw_rect(tr, overlay.panel_hi)
		elif i == hot_tab:
			overlay.draw_rect(tr, overlay.panel_col)
		Px.text(overlay, PAGES[i], tr.position + Vector2(3, 1), Px.WHITE if i == page or i == hot_tab else Px.GREY)
	var hot := _row_at(cur)
	for i in cmds.size():
		var y := r.position.y + 30 + i * ROW
		if i == hot:
			overlay.draw_rect(Rect2(r.position.x + 2, y - 1, LIST_W - 4, ROW), overlay.panel_col)
		Px.text(overlay, "%s  %s" % [cmds[i][0], cmds[i][1]], Vector2(r.position.x + 6, y),
				Px.WHITE if i == hot else Px.GREY)
	var x := r.position.x + LIST_W
	overlay.draw_line(Vector2(x, r.position.y + 28), Vector2(x, r.end.y - 14), overlay.panel_hi)
	var y := r.position.y + 30
	for line: Array in _readout():
		Px.text(overlay, line[0], Vector2(x + 6, y), line[1])
		y += 9
	if _message != "" and _main.clock - _message_at < MESSAGE_FRAMES:
		Px.text(overlay, "> " + _message, Vector2(r.position.x + 6, r.end.y - 11), Color8(239, 180, 94))
	return hot >= 0 or hot_tab >= 0


## the live state: [text, colour] lines for the right-hand column
func _readout() -> Array:
	var m := _main
	var head := Color8(239, 180, 94)
	var on := Px.WHITE
	var dim := Px.GREY
	var w: Array = m.tank_panel.readings
	var reef = m.reef_fixes
	var fish = m.fish_health
	var box = m.ui.dialogue
	var held: ItemData = m.ui.inventory.held
	var flags := 0
	for f in GameState.flags:
		if GameState.flags[f]:
			flags += 1
	return [
		["FPS %d   SPEED X%d" % [Engine.get_frames_per_second(), int(Engine.time_scale)], on],
		["DAY %d   %s" % [GameState.day, String(m.weather.current).to_upper()], on],
		["OUT %d C   CABIN %.1f C %d%%" % [roundi(m.weather.temperature()), m.climate.temp, roundi(m.climate.humid * 100.0)], dim],
		["SHUTTERS %s   LEAK %s" % ["OPEN" if m.shutters.is_open else "SHUT", "OPEN" if m.leak.leaking() else "PLUGGED"], dim],
		["TANK", head],
		["%.1f C   PH %.2f   O2 %.1f" % [w[0].value, w[1].value, w[2].value], on],
		["SAL %.1f   LEVEL %d%%" % [w[3].value, roundi(w[4].value)], dim],
		["LOAD %.2f   O2 GOAL %.1f" % [reef.nutrients, reef.oxygen_goal(w[0].value)], dim],
		["LANTERN %s   FEEDER %s" % ["LIT" if reef.lantern_lit else "OUT", "HIGH" if reef.feeder_high else "LOW"], dim],
		["AERATOR %s   ICE %d%%" % [String(reef.aerator if reef.aerator != "" else "-").to_upper(), roundi(reef.ice * 100.0)], dim],
		["LETTUCE %s" % String(reef.lettuce if reef.lettuce != "" else "-").to_upper(), dim],
		["FISH", head],
		["%s   HEALTH %d%%" % [fish.state(), roundi(fish.health * 100.0)], on],
		["DEAD %d/%d   HARM %d%%%s" % [fish.dead.size() - fish.alive(), fish.dead.size(), roundi(fish.severity() * 100.0),
				"   FROZEN" if fish.frozen else ""], dim],
		["RADIO", head],
		["%s   %s" % ["FIXED" if GameState.flag("radio_fixed") else "BROKEN",
				"CALL WAITING" if box.has_pending_radio() else "QUIET"], on],
		["STATIONS %d/%d   UNREPORTED %s" % [GameState.contacted.size(), GameState.stations.size(),
				String(m.fix_reports.unreported() if m.fix_reports.unreported() != "" else "-").to_upper()], dim],
		["MORE", head],
		["ITEMS %d/%d   HELD %s" % [InventoryManager.inventory.items.size(), InventoryManager.MAX_ITEMS,
				held.name if held else "-"], dim],
		["JUG %d%%   SALT CAKE %d%%   FLAGS %d" % [roundi(m.water_filter.fill * 100.0), roundi(m.salt_bag.cake * 100.0), flags], dim],
	]


func _tab_rect(i: int) -> Rect2:
	var x := BOX.position.x + 4.0
	for k in i:
		x += Px.text_width(PAGES[k]) + 10
	return Rect2(x, BOX.position.y + 15, Px.text_width(PAGES[i]) + 6, 10)


func _tab_at(p: Vector2) -> int:
	for i in PAGES.size():
		if _tab_rect(i).has_point(p):
			return i
	return -1


func _row_at(p: Vector2) -> int:
	var top := BOX.position.y + 30
	var i := int((p.y - top) / ROW)
	if p.x >= BOX.position.x and p.x < BOX.position.x + LIST_W and p.y >= top and i < commands().size():
		return i
	return -1


# ---------------------------------------------------------------- STORY
func _intro() -> void:
	open = false
	var intro = _main.intro
	if intro.playing:
		intro.skip()
		return
	_main.ui.dialogue.close()
	GameState.set_flag(intro.STORY_FLAG, false)
	if not intro.start():
		say("THE INTRO WOULDN'T START")


func _leak() -> void:
	if _main.leak.leaking():
		_main.leak.plug()
		say("LEAK PLUGGED")
	else:
		GameState.set_flag("hole_plugged", false)
		_main.leak.reset()
		say("LEAK OPEN")


func _radio() -> void:
	var fixed := not GameState.flag("radio_fixed")
	GameState.set_flag("radio_fixed", fixed)       # main.gd puts the grill and the light right
	say("RADIO FIXED" if fixed else "RADIO BROKEN")


func _finish_tutorial() -> void:
	for f in ["seen_cabinet", "radio_fixed", "seen_workbench", "seen_tank", "fiche_seen", "dlg_intro_seen",
			"dlg_intro_story_seen", "dlg_leak_seen", "dlg_radio_hint_seen", "dlg_craft_hint_seen",
			"dlg_tutorial_complete_seen"]:
		GameState.set_flag(f)
	_main.intro_triggered = true
	_main.radio_hint_triggered = true
	say("TUTORIAL DONE")


func _night() -> void:
	if _main.leak.leaking():
		say("PLUG THE LEAK FIRST (STORY 2)")
		return
	open = false
	_main.pendant.pull()


func _speed() -> void:
	var i := SPEEDS.find(Engine.time_scale)
	Engine.time_scale = SPEEDS[(i + 1) % SPEEDS.size()]
	say("TIME X%d" % int(Engine.time_scale))


func _auto_dialogue() -> void:
	_main.suppress_auto_dialogue = not _main.suppress_auto_dialogue
	say("AUTO MONOLOGUES " + ("OFF" if _main.suppress_auto_dialogue else "ON"))


func _forget_dialogue() -> void:
	var n := 0
	for f: String in GameState.flags.keys():
		if f.begins_with("dlg_"):
			GameState.set_flag(f, false)
			n += 1
	say("%d DIALOGUES FORGOTTEN" % n)


# ---------------------------------------------------------------- RADIO
func _contact_next() -> void:
	for id in GameState.stations:
		if not GameState.is_contacted(id):
			GameState.contact_station(id)
			say("CONTACTED " + GameState.stations[id].callsign)
			return
	say("EVERY STATION IS CONTACTED")


func _contact_all() -> void:
	for id in GameState.stations:
		GameState.contact_station(id)
	say("ALL %d STATIONS CONTACTED" % GameState.stations.size())


## a station's call, waiting on the radio now (the radio is fixed for it, and it may play again)
func _call(id: String) -> void:
	GameState.set_flag("radio_fixed")
	for e: Dictionary in _main.ui.dialogue._radio_chatter_pool:
		if e.get("id", "") == id and e.has("once_flag"):
			GameState.set_flag(e.once_flag, false)
	var box = _main.ui.dialogue
	box._pending_radio = {}
	for e: Dictionary in box._radio_chatter_pool:
		if e.get("id", "") == id:
			box._pending_radio = e
	UiSounds.play("radio_static")
	say("CALL WAITING: CLICK THE RADIO")


func _chatter() -> void:
	GameState.set_flag("radio_fixed")
	say("CALL WAITING" if _main.ui.dialogue.arm_incoming_radio(_main.clock) else "NOTHING TO SAY")


func _answer() -> void:
	open = false
	if not _main.ui.dialogue.answer_pending_radio(_main.clock):
		say("NO CALL WAITING")


func _report() -> void:
	if _main.fix_reports.unreported() == "":
		say("NOTHING TO REPORT")
		return
	open = false
	_main.fix_reports.report()


## every fix made counts as reported today, without the dialogue
func _report_all() -> void:
	var fr = _main.fix_reports
	for fix: String in fr.done:
		if not fr.reported.has(fix):
			fr.reported[fix] = GameState.day
	say("%d FIXES REPORTED" % fr.reported.size())


## the answers to reported fixes come over the radio now, whatever day it is (their stations call too)
func _replies_now() -> void:
	var fr = _main.fix_reports
	var n := 0
	for fix: String in fr.reported:
		if fr.answered.get(fix, false):
			continue
		GameState.contact_station(fr.STATION[fix])
		_main.ui.dialogue.queue_radio("reply_" + fix)
		fr.answered[fix] = true
		n += 1
	GameState.set_flag("radio_fixed")
	say("%d ANSWERS ON THEIR WAY" % n if n > 0 else "NO ANSWERS DUE (REPORT FIXES FIRST)")


# ---------------------------------------------------------------- REEF
func _lantern() -> void:
	var reef = _main.reef_fixes
	if reef.lantern_lit:
		GameState.set_flag("dlg_inspect_lantern_seen")
		reef.click_lantern()
		say("LANTERN OUT")
	else:
		reef.lantern_lit = true
		_main.ambience.lantern_on()
		for mat: String in reef._lantern_mats:
			_main.materials.set_param(mat, "emission_energy", float(_main.meta.materials[mat].get("strength", 1.0)))
		reef.changed.emit()
		say("LANTERN LIT")


func _feeder() -> void:
	var reef = _main.reef_fixes
	if reef.feeder_high:
		GameState.set_flag("dlg_inspect_feeder_seen")
		reef.click_feeder()
		say("FEEDER LOW")
	else:
		reef.feeder_high = true
		reef.changed.emit()
		say("FEEDER HIGH")


func _aerator() -> void:
	var reef = _main.reef_fixes
	if reef.aerator == "running":
		reef.aerator_left = 0.0
		say("THE BATTERY WILL BE FLAT")
	else:
		reef.install("battery_aerator")
		say("AERATOR RUNNING")


func _ice() -> void:
	var reef = _main.reef_fixes
	if reef.ice > 0.0:
		reef.ice = 0.0001
		say("MELTING")
	else:
		reef.install("ice_bottle")
		say("ICE BOTTLE IN")


func _lettuce() -> void:
	var reef = _main.reef_fixes
	if reef.lettuce == "growing":
		reef.lettuce = "crashed"
		reef.nutrients += reef.LETTUCE_CRASH
		_main.fix_reports.failed("lettuce")
		reef.changed.emit()
		say("SEA LETTUCE CRASHED")
	else:
		reef.lettuce = ""
		reef.install("sea_lettuce")
		say("SEA LETTUCE GROWING")


func _undo_fixes() -> void:
	var reef = _main.reef_fixes
	if not reef.lantern_lit:
		_lantern()
	reef.feeder_high = true
	reef.aerator = ""
	reef.aerator_left = 0.0
	reef.ice = 0.0
	reef.lettuce = ""
	reef.nutrients = reef.FEED_HIGH + reef.KELP_ROT
	var fr = _main.fix_reports
	fr.done.clear()
	fr.reported.clear()
	fr.answered.clear()
	reef.changed.emit()
	say("EVERY FIX UNDONE")


func _set_water(values: Array, msg: String) -> void:
	var r: Array = _main.tank_panel.readings
	for i in mini(values.size(), r.size()):
		r[i].value = values[i]
	say(msg)


func _nudge(i: int, by: float) -> void:
	var r: Dictionary = _main.tank_panel.readings[i]
	r.value = clampf(r.value + by, r.min, r.max)
	say("%s %s" % [r.name, r.format % r.value])


# ---------------------------------------------------------------- FISH
func _fish_health(h: float, revive: bool) -> void:
	var fish = _main.fish_health
	fish.health = h
	if revive:
		for i in fish.dead.size():
			fish.dead[i] = false
		fish._said = ""
	say("FISH " + fish.state())


func _fish_wear() -> void:
	var fish = _main.fish_health
	fish._wear(fish.DAY_SECONDS, 1.0)
	say("FISH " + fish.state())


## the most delicate one still alive
func _kill_one() -> void:
	var fish = _main.fish_health
	var pick := -1
	for i in fish.dead.size():
		if not fish.dead[i] and (pick < 0 or fish.DIES_AT[i] > fish.DIES_AT[pick]):
			pick = i
	if pick < 0:
		say("NONE LEFT")
		return
	fish.dead[pick] = true
	_main.fix_reports.notice("fish_all_dead" if fish.alive() == 0 else "fish_died")
	say(fish.NAMES[pick] + " DIED")


func _kill_all() -> void:
	var fish = _main.fish_health
	fish.health = 0.0
	for i in fish.dead.size():
		fish.dead[i] = true
	_main.fix_reports.notice("fish_all_dead")
	say("ALL DEAD")


func _revive() -> void:
	var fish = _main.fish_health
	for i in fish.dead.size():
		fish.dead[i] = false
	fish.health = maxf(fish.health, fish.SICK_AT + 0.01)
	say("REVIVED")


func _freeze_fish() -> void:
	var fish = _main.fish_health
	fish.frozen = not fish.frozen
	say("FISH CLOCK " + ("FROZEN" if fish.frozen else "RUNNING"))


# ---------------------------------------------------------------- ITEMS
## every item there is, crafting ingredients first (so a recipe can be tried straight away)
func _item_ids() -> Array:
	var recipes: Dictionary = _main.workbench.RECIPES
	var ingredients := []
	for out in recipes:
		ingredients.append_array(recipes[out])
	var ids := []
	for f in DirAccess.get_files_at(InventoryManager.ITEM_DIR):
		if f.ends_with(".tres") or f.ends_with(".tres.remap"):       # exported builds list .remap files
			var id := f.get_basename().trim_suffix(".tres")
			if not ids.has(id):
				ids.append(id)
	ids.sort()
	ids.sort_custom(func(a, b): return int(a in ingredients) > int(b in ingredients))
	return ids


## fills the bar with ingredients first; things only crafting makes are left out
func _give_all_items() -> void:
	var recipes: Dictionary = _main.workbench.RECIPES
	for id in _item_ids():
		if recipes.has(id):
			continue
		var item: ItemData = InventoryManager.get_item(id)
		if item and not InventoryManager.has_item(item):
			InventoryManager.add_item(item.duplicate())
	say("INVENTORY FULL")


func _give(id: String) -> void:
	if InventoryManager.add_item(InventoryManager.get_item(id).duplicate()):
		say("GOT " + InventoryManager.get_item(id).name)
	else:
		say("NO ROOM")


func _clear_inventory() -> void:
	_main.ui.inventory.held = null
	InventoryManager.clear()
	say("INVENTORY EMPTY")


func _salt() -> void:
	_main.salt_bag.cake = 0.0 if _main.salt_bag.cake > 0.5 else 1.0
	say("SALT CAKE %d%%" % roundi(_main.salt_bag.cake * 100.0))


# ---------------------------------------------------------------- WORLD
func _next_weather() -> void:
	_weather(_main.weather.after(_main.weather.current))


func _weather(w: String) -> void:
	_main.weather.set_weather(w)
	say("WEATHER: " + w.to_upper())


func _camera(x: float, what: String) -> void:
	open = false
	_main.room_camera.x = x
	_main.room_camera.velocity = 0.0
	say("CAMERA: " + what)


# ---------------------------------------------------------------- SOUND
## an id as the pixel font can show it (it has no underscore)
static func _shown(id: String) -> String:
	return id.replace("_", " ").to_upper()


func _play_dialogue() -> void:
	var id: String = _dlg_ids[_dlg_i]
	var box = _main.ui.dialogue
	var entry: Dictionary = box.entry(id)
	var radio := entry.is_empty()
	for e: Dictionary in box._radio_chatter_pool:
		if e.get("id", "") == id:
			entry = e
	if entry.has("once_flag"):
		GameState.set_flag(entry.once_flag, false)
	GameState.set_flag("dlg_seen_" + id, false)
	if radio or entry.get("style", "") == "radio":
		GameState.set_flag("radio_fixed")
	box.close()
	open = false
	if not box.start(id):
		open = true
		say("COULDN'T PLAY " + _shown(id))


func _play_music(names: Array) -> void:
	var name: String = names[_music_i % names.size()]
	_main.music._play(name, _main.music.CABIN_DB)
	say("MUSIC: " + _shown(name))


func _play_sound(names: Array) -> void:
	var name: String = names[_sound_i % names.size()]
	_main.sounds.play(name)
	say("SOUND: " + _shown(name))


## a few syllables of a station's voice, at the pace the dialogue box speaks it
func _voice(who: String, letters: int, shown: String) -> void:
	say("VOICE: " + shown)
	for k in 10:
		UiSounds.speak(who)
		await get_tree().create_timer(letters / 32.4, true, false, true).timeout
