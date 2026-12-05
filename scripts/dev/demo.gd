extends Node
## A scripted walkthrough for checking the game without playing it: drives the cursor through the
## room and its interactions on a timeline, saves 480x270 screenshots, then quits.
##
##     godot --path . -- --demo screens            # walkthrough -> screens/*.png
##     godot --path . -- --demo screens --raw      # one unprocessed frame + the object mask
##     godot --path . -- --demo screens --menus    # the title screen, how to play, settings, pause
##     godot --path . -- --demo screens --dialogue # the dialogue box: portraits, speakers, mid-line
##     godot --path . -- --demo screens --intro    # the opening: two shots of each of its beats
##     godot --path . -- --demo screens --voices   # each radio station saying a line -> voice_<id>.wav
##     godot --path . -- --demo screens --debug    # every page of the F9 menu
##     godot --path . -- --demo screens --debug-all  # presses every F9 command once (look for errors)
##     godot --path . -- --demo screens --plates   # the intro's scenes and the cabin with no UI (art, posters)
##
## Add --rendering-driver opengl3 (before --) to check the Compatibility renderer the web build uses.
## Compare the screenshots before and after a change to catch regressions.

var _main: Node


## start if the command line asks for it (called at the end of main.gd's _ready)
func start_if_asked(main: Node) -> void:
	_main = main
	var args := OS.get_cmdline_user_args()
	var i := args.find("--demo")
	if i < 0:
		return
	main.skip_intro_help = true          # the walkthrough and the menu shots start without the how-to card
	if args.has("--menus"):
		_menus(args[i + 1] if i + 1 < args.size() else "user://shots")
		return
	if args.has("--voices"):
		_voice_samples(args[i + 1] if i + 1 < args.size() else "user://shots")
		return
	if args.has("--intro"):
		_intro(args[i + 1] if i + 1 < args.size() else "user://shots")
		return
	if args.has("--plates"):
		_plates(args[i + 1] if i + 1 < args.size() else "user://shots")
		return
	main.start_menu.active = false       # the walkthrough starts in the room, past the title screen
	main.start_menu.visible = false
	main.pause_menu.pause_button_enabled = true
	main.suppress_auto_dialogue = true   # suppress auto-monologues during scripted walkthrough
	main.intro_triggered = true
	main.radio_hint_triggered = true
	main.start_game()
	var out := args[i + 1] if i + 1 < args.size() else "user://shots"
	DirAccess.make_dir_recursive_absolute(out)
	FileAccess.open(out.path_join(".gdignore"), FileAccess.WRITE)   # keep the shots out of the import/export
	main.cursor_override = Vector2(main.W / 2.0, main.H / 2.0)      # the real mouse may sit on an edge and pan
	if args.has("--raw"):
		_raw(out)
	elif args.has("--debug-all"):
		_debug_all(out)
	elif args.has("--debug"):
		_debug_pages(out)
	elif args.has("--dialogue"):
		_dialogues(out)
	else:
		_run(out)


## the menus, one screenshot each. They read the real mouse, so keep it away from the window.
func _menus(out: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # the pause menu pauses the tree
	DirAccess.make_dir_recursive_absolute(out)
	FileAccess.open(out.path_join(".gdignore"), FileAccess.WRITE)
	var start = _main.start_menu
	var pause = _main.pause_menu
	await _menu_shot(out, "menu_1_title")
	start._activate("how")
	await _menu_shot(out, "menu_2_how_to_play")
	start._show_main()
	start._activate("settings")
	await _menu_shot(out, "menu_3_settings")
	pause.resume()
	start._activate("start")
	await _menu_shot(out, "menu_4_in_game")
	pause.open_pause()
	await _menu_shot(out, "menu_5_paused")
	get_tree().quit()


func _menu_shot(out: String, shot_name: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(shot_name + ".png"))


## the opening (intro/intro.gd): each line's beat early on and late in its camera move, then the
## cabin it hands over to
func _intro(out: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # the how-to card pauses the tree
	DirAccess.make_dir_recursive_absolute(out)
	FileAccess.open(out.path_join(".gdignore"), FileAccess.WRITE)
	_main.start_menu.active = false
	_main.start_menu.visible = false
	_main.pause_menu.pause_button_enabled = true
	_main.skip_intro_help = false
	_main.start_game()
	_main.cursor_override = Vector2(-50, -50)
	var intro = _main.intro
	var shot := -1
	var late := false
	while intro.playing:
		await get_tree().process_frame
		if intro._beat != shot and intro._beat_t >= 1.3 and intro.fade < 0.05:
			shot = intro._beat
			late = false
			await _shot_now(out, "intro_%02d_a" % shot)
		elif intro._beat == shot and not late and intro._beat_t >= 5.5:
			late = true
			await _shot_now(out, "intro_%02d_b" % shot)
	for f in 30:
		await get_tree().process_frame
	await _shot_now(out, "intro_end")
	_main.pause_menu.resume()
	for f in 200:                        # the cabin's monologue pans to the cabinets
		await get_tree().process_frame
		if _main.ui.dialogue.is_active() and _main.ui.dialogue.current_line_idx == 0 and _main.ui.dialogue.line_typed():
			_main.ui.dialogue.skip_or_advance()
	await _shot_now(out, "intro_cabin")
	# the first recipe ingredient picked up: the player points the view at the workbench
	_main.ui.dialogue.close()
	_main.leak.plug()
	InventoryManager.add_item(InventoryManager.get_item("ice_pack").duplicate())
	for f in 220:
		await get_tree().process_frame
	await _shot_now(out, "craft_hint")
	get_tree().quit()


## each station's voice saying the first line of its call, timed as the dialogue box types it
## (CHARS_PER_FRAME at 24 fps, the punctuation pauses, a syllable every "every" letters, each cut
## off by the next), mixed into a WAV to listen to
func _voice_samples(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var box = _main.ui.dialogue
	for who: String in ["surfer", "london"]:
		var call: Dictionary = box._radio_chatter_pool.filter(func(e): return e.get("character", "") == who)[0]
		var text: String = str(call.lines[0]) if not call.lines[0] is Dictionary else call.lines[0].text
		var rate := 22050
		var mix := PackedFloat32Array()
		mix.resize(int(rate * (text.length() / 32.0 + 4.0)))
		var t := 0.3
		var n := 0
		var every: int = box._voice_every(who)
		for ch in text:
			if box._voiced(ch):
				n += 1
				if n % every == 1 or every == 1:
					var wav: AudioStreamWAV = UiSounds._voices[who].pick_random()
					var at := int(t * rate)
					var samples := wav.data.size() / 2
					for k in samples:
						if at + k < mix.size():
							mix[at + k] = wav.data.decode_s16(k * 2) / 32767.0
			t += 1.0 / (box.CHARS_PER_FRAME * 24.0)
			if ch in [".", ",", "!", "?", ":", "-"]:
				t += box.PUNCTUATION_PAUSE / 24.0
		var data := PackedByteArray()
		data.resize(mix.size() * 2)
		for k in mix.size():
			data.encode_s16(k * 2, int(clampf(mix[k], -1.0, 1.0) * 32767.0))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = rate
		wav.data = data
		wav.save_to_wav(out.path_join("voice_%s.wav" % who))
		print("demo voice %s: %s" % [who, text])
	get_tree().quit()


## clean frames for art: every intro beat (early and late in its glide) and the cabin, with the palette
## shader on but no UI (no letterbox, dialogue, cursor or HUD)
func _plates(out: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # the how-to card pauses the tree
	DirAccess.make_dir_recursive_absolute(out)
	FileAccess.open(out.path_join(".gdignore"), FileAccess.WRITE)
	_main.start_menu.active = false
	_main.start_menu.visible = false
	_main.pause_menu.pause_button_enabled = true
	_main.skip_intro_help = false
	_main.start_game()
	_main.get_node("UI").visible = false
	_main.cursor_override = Vector2(-50, -50)
	var intro = _main.intro
	var shot := -1
	var stage := 0
	while intro.playing:
		await get_tree().process_frame
		if intro._beat != shot and intro._beat_t >= 1.3 and intro.fade < 0.05:
			shot = intro._beat
			stage = 0
			await _shot_now(out, "plate_%02d_a" % shot)
		elif intro._beat == shot and stage == 0 and intro._beat_t >= 3.5 and intro.fade < 0.05:
			stage = 1
			await _shot_now(out, "plate_%02d_b" % shot)
		elif intro._beat == shot and stage == 1 and intro._beat_t >= 6.0 and intro.fade < 0.05:
			stage = 2
			await _shot_now(out, "plate_%02d_c" % shot)
	_main.pause_menu.resume()
	_main.suppress_auto_dialogue = true
	_main.ui.dialogue.close()
	for x: float in [_main.room_camera._x_right, 0.0, _main.room_camera.CAM_MIN + 0.4]:
		_main.room_camera.x = x
		_main.room_camera.velocity = 0.0
		await _wait(40.0)
		_main.ui.dialogue.close()
		await _wait(4.0)
		await _shot_now(out, "plate_cabin_%+.1f" % x)
	get_tree().quit()


func _shot_now(out: String, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(shot_name + ".png"))


## every command on every page of the F9 menu, once each (but NEW GAME), printed as it runs
func _debug_all(out: String) -> void:
	var menu = _main.debug_menu
	await _wait(10.0)
	for p in menu.PAGES.size():
		menu.page = p
		var n: int = menu.commands().size()
		for i in n:
			menu.page = p
			var cmds: Array = menu.commands()
			if i >= cmds.size() or String(cmds[i][1]).begins_with("NEW GAME"):
				continue
			print("debug %s %d %s" % [menu.PAGES[p], i, cmds[i][1]])
			menu.open = true
			menu.run(i)
			await _wait(3.0)
			_main.ui.dialogue.close()
			_main.ui.close_panel()
			print("  -> ", menu._message)
	await _shot_now(out, "debug_all_done")
	get_tree().quit()


## every page of the F9 menu, the cursor on its third line
func _debug_pages(out: String) -> void:
	var menu = _main.debug_menu
	await _wait(10.0)
	menu.open = true
	for i in menu.PAGES.size():
		menu.page = i
		_main.cursor_override = Vector2(60, menu.BOX.position.y + 30 + 2 * menu.ROW + 4)
		await _wait(4.0)
		await _shot_now(out, "debug_%d_%s" % [i + 1, String(menu.PAGES[i]).to_lower()])
	get_tree().quit()


## a plain lit frame (no post shader, no UI) and the object-id mask, for matching Blender's renders
func _raw(out: String) -> void:
	_main.screen.material = null
	_main.get_node("UI").visible = false
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("raw.png"))
	_main.mask_vp.get_texture().get_image().save_png(out.path_join("mask.png"))
	get_tree().quit()


## [dialogue id, line, shot name, finished?]. An unfinished line is shot while its voice is
## blipping, so the speaker's mouth is open.
const DIALOGUE_SHOTS := [
	["intro_wake", 0, "dlg_1_monologue_talking", false],
	["intro_wake", 0, "dlg_2_monologue", true],
	["mission1_call", 0, "dlg_3_beacon_talking", false],
	["mission1_call", 3, "dlg_4_player_replies", true],
	["mission2_call", 0, "dlg_5_dispatch", true],
]


## one screenshot per DIALOGUE_SHOTS entry
func _dialogues(out: String) -> void:
	var box = _main.ui.dialogue
	GameState.set_flag("radio_fixed", true)
	for s in DIALOGUE_SHOTS:
		box.close()
		await _wait(6.0)
		for entry in [box._dialogue_data.get(s[0], {})] + box._radio_chatter_pool.filter(func(e): return e.id == s[0]):
			if entry.has("once_flag"):
				GameState.set_flag(entry.once_flag, false)   # replayable, though the demo has shown it
		box.start(s[0])
		box.current_line_idx = s[1]
		await _wait(16.0)
		if s[3]:
			box._chars_shown = 999.0
		else:
			box._mouth_until = _main.clock + 99.0
		await _wait(1.0)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join(s[2] + ".png"))
	get_tree().quit()


## wait this many frames of the game clock (24 fps)
func _wait(frames: float) -> void:
	var until: float = _main.clock + frames
	while _main.clock < until:
		await get_tree().process_frame


## the timeline: [frame (24 fps), action, arguments...]. Actions are listed in _do().
const STEPS := [
	[20, "shot", "01_bench_view"],
	[21, "hover", "lantern"], [45, "shot", "02_hover_lantern"],
	[46, "hover", "speaker"], [70, "shot", "03_hover_speaker"],
	[71, "pan", "left"], [90, "shot", "03b_pushing_left"], [150, "shot", "04_window_view"],
	[151, "hover", "shutters"], [175, "shot", "05_hover_shutters"],
	[176, "click"], [200, "shot", "06_shutters_opening"], [320, "shot", "07_heat"],
	[321, "hover", "sky", Vector2(40, -14)], [330, "shot", "07b_hover_open_window"], [331, "click"], [460, "shot", "08_closed_again"],
	[461, "pan", "right"], [485, "shot", "08b_pushing_right"], [540, "hover", "microfiche"], [560, "shot", "09_hover_fiche"],
	[561, "click"], [575, "shot", "10_fiche_blank"],
	[576, "contact", ["w6_san_diego", "g_london", "kl7_anchorage", "du1_manila"]],
	[577, "fiche_center", Vector2(42.0, -125.0)], [580, "shot", "10b_fiche_marks"],
	[581, "fiche_mark", "w6_san_diego"], [590, "shot", "10c_fiche_note"],
	[591, "fiche_click", "w6_san_diego"], [594, "shot", "10d_fiche_zoomed"],
	[595, "point", Vector2(447, 130)], [603, "shot", "10e_fiche_zoomed_panning"],
	[604, "close_box"], [608, "shot", "11_fiche_close_hover"], [609, "click"], [620, "shot", "12_back"],
	[621, "hover", "cabinet", Vector2(0, -20)], [640, "shot", "13_hover_cabinet"], [641, "click"],
	[700, "shot", "14_cabinet_open"], [700.5, "leave_view"],
	[701, "give", "ice_pack"], [721, "give", "bottle"], [728, "shot", "16_items_given"],
	[800, "point", Vector2(196, 255)], [815, "shot", "18_hover_slot"], [816, "click"],
	[817, "hover", "bench", Vector2(0, 20)], [840, "shot", "19_holding_over_bench"], [841, "click"],
	[860, "point", Vector2(218, 255)], [870, "shot", "20_back_in_inventory"],
	[871, "hover", "bench", Vector2(0, 20)], [880, "shot", "21_hover_bench"], [881, "click"],
	[895, "shot", "22_craft_swing"], [920, "shot", "23_craft_view"],
	[921, "craft_slot", 0], [935, "shot", "24_craft_hover_slot"],
	[936, "point", Vector2(20, 12)], [945, "shot", "25_craft_hover_back"], [946, "click"],
	[960, "shot", "26_craft_leaving"], [985, "shot", "27_back_in_room"],
	# fixing the radio: its close-up shows two empty slots; fetch the battery and the PA speaker, then
	# drag the battery in and click the speaker in
	[986, "radio"], [995, "shot", "28_hover_radio"], [996, "click"], [1030, "shot", "29_radio_slots"],
	[1031, "point", Vector2(20, 12)], [1032, "click"], [1065, "shot", "30_back_in_room"],
	[1066, "hover", "battery"], [1080, "shot", "31_hover_battery"], [1081, "click"],
	[1095, "hover", "speaker"], [1110, "shot", "32_hover_speaker"], [1111, "click"], [1135, "shot", "33_parts_taken"],
	[1136, "hold", "speaker"], [1137, "radio"], [1145, "shot", "34_speaker_over_radio"], [1146, "click"],
	[1185, "shot", "35_radio_view"],
	[1186, "point", Vector2(240, 255)], [1187, "click"], [1190, "radio_slot", "battery"],
	[1195, "shot", "36_dragging_battery"], [1196, "release"], [1205, "shot", "37_battery_in"],
	[1206, "point", Vector2(240, 255)], [1207, "click"], [1208, "radio_slot", "speaker"],
	[1215, "shot", "38_hover_speaker_slot"], [1216, "click"], [1230, "shot", "39_radio_fixed"],
	[1231, "point", Vector2(20, 12)], [1232, "click"], [1270, "shot", "40_back_from_radio"],
  [1271, "point", Vector2(240, 120)], [1275, "pan", "left"], [1330, "shot", "41_panning_to_tank"], [1470, "shot", "42_tank"],
  [1471, "hover", "tank"], [1490, "shot", "43_hover_tank"],
  [1491, "hover", "tank_gauges"], [1510, "shot", "44_hover_gauges"], [1511, "click"],
  [1550, "shot", "45_tank_view"],
  [1551, "hold", "bottle"], [1552, "tank_slot", 0], [1556, "shot", "46_tank_slot_hover"], [1557, "click"],
  [1565, "shot", "47_tank_slot_filled"],
  [1566, "point", Vector2(20, 12)], [1567, "click"], [1605, "shot", "48_back_from_tank"],

  [1606, "debug"], [1615, "shot", "49_debug_menu"],
  [1616, "dialogue", "hint_use_radio"], [1640, "shot", "50_dialogue_monologue"],
  [1641, "radio_dialogue", "mission1_call"], [1665, "shot", "51_dialogue_radio"],
  [1666, "dialogue_line", 3], [1675, "shot", "52_dialogue_reply"],
  [1676, "finish_radio_dialogue"],
  [1687, "open_journal"], [1700, "shot", "53_radio_journal"],
  [1701, "point", Vector2(160, 60)], [1702, "click"], [1710, "shot", "54_radio_journal_detail"],
  # the battery dock left of the power station: the battery back in it, charging (the green light
  # blinks, so two shots half a blink apart), then charged, then taken; the radio's red light
  [1711, "close_panel"], [1712, "look", 1.2], [1713, "battery", "charging"], [1714, "point", Vector2(240, 60)],
  [1750, "shot", "55_dock_charging_a"], [1762, "shot", "55_dock_charging_b"],
  [1763, "battery", "charged"], [1770, "shot", "56_dock_charged"],
  [1771, "hover", "battery"], [1785, "shot", "57_hover_battery"],
  [1786, "battery", "taken"], [1795, "shot", "58_dock_empty"],
  # the weather outside: shutters open, looking out of the window, one shot per weather
  [1796, "shutters", true], [1797, "look", -1.0], [1798, "point", Vector2(240, 250)],
  [1830, "weather", "storm"], [1844, "shot", "60_weather_storm"],
  [1846, "weather", "rain"], [1860, "shot", "61_weather_rain"],
  [1862, "weather", "overcast"], [1876, "shot", "62_weather_overcast"],
  [1878, "weather", "marine fog"], [1892, "shot", "63_weather_marine_fog"],
  [1894, "weather", "clear"], [1908, "shot", "64_weather_clear"],
  [1910, "weather", "wildfire smoke"], [1924, "shot", "65_weather_wildfire_smoke"],
  [1926, "look", 2.0], [1946, "shot", "66_weather_smoke_bench_view"],
  # the hole under the window: the storm running in (the ! once the cabin has pointed it out) and the
  # sandbag dropped back in; then the UV purifier, fed by the gutter on the sill, running with the
  # shutters open; the day and the outside temperature in the top-left corner throughout
  [1947, "shutters", false], [1948, "weather", "storm"], [1949, "look", -0.8], [1950, "flag", "dlg_leak_seen"], [1950, "drop"],
  [1951, "point", Vector2(240, 60)], [1990, "shot", "70_leak_open"],
  [1991, "hover", "sandbags"], [2005, "shot", "71_hover_move_sandbag"], [2006, "click"],
  [2014, "shot", "72_bag_hopping"], [2040, "shot", "73_hole_plugged"],
  [2041, "hover", "filter"], [2055, "shot", "74_hover_purifier_shut"],
  [2056, "shutters", true], [2057, "point", Vector2(240, 60)], [2120, "shot", "75_purifier_running"],
  [2121, "hover", "filter"], [2135, "shot", "76_hover_purifier_running"],
  # the jerrycan under the purifier: half full, then full and taken as PURE WATER
  [2136, "clear_inv"], [2136, "look", -1.9], [2136, "jug", 0.5], [2142, "hover", "jug"], [2150, "shot", "77_hover_jug_half"],
  [2151, "jug", 1.0], [2160, "shot", "77b_hover_jug_full"], [2161, "click"], [2175, "shot", "77c_jug_taken"],
  # the reef salt sack by the cabinet: loose salt scooped, and the gauges over the bench
  [2176, "shutters", false], [2177, "look", 3.0], [2178, "salt_cake", 0.0], [2183, "hover", "salt"],
  [2200, "shot", "82_hover_salt"], [2201, "click"], [2215, "shot", "82b_salt_taken"],
  [2216, "salt_cake", 0.9], [2217, "hover", "salt"], [2235, "shot", "82c_hover_salt_caked"],
  [2236, "hover", "instruments"], [2255, "shot", "83_hover_gauges"],
  # crafting, one plus one: pure water + loose salt make saltwater at once; then pure water + caked
  # salt, whose saltwater shows a progress bar in the inventory while it dissolves
  [2256, "look", 2.0], [2262, "hover", "bench", Vector2(0, 20)], [2275, "click"], [2310, "shot", "84_craft_view"],
  [2311, "hold_id", "pure_water"], [2312, "craft_slot", 0], [2315, "click"],
  [2316, "hold_id", "salt"], [2317, "craft_slot", 1], [2320, "click"], [2321, "point", Vector2(425, 135)],
  [2330, "shot", "85_craft_saltwater"], [2331, "click"], [2350, "shot", "86_saltwater_made"],
  [2351, "give_caked_pair"], [2352, "hold_id", "pure_water"], [2353, "craft_slot", 0], [2355, "click"],
  [2356, "hold_id", "salt"], [2357, "craft_slot", 1], [2360, "click"], [2361, "point", Vector2(425, 135)],
  [2370, "shot", "87_craft_caked"], [2371, "click"], [2395, "point_slot_last"], [2400, "shot", "88_saltwater_dissolving"],
  [2401, "point", Vector2(20, 12)], [2402, "click"],
  # the saltwater poured into the tank: a water change; the tank panel's five readings
  [2440, "pour", "saltwater"], [2470, "look", -4.2], [2480, "hover", "tank"], [2490, "click"], [2530, "shot", "89_tank_panel"],
  [2531, "point", Vector2(20, 12)], [2532, "click"],
  # pure water on a tank already full: not poured, the jerrycan comes back to the inventory
  [2535, "clear_inv"], [2536, "give", "pure_water"], [2537, "tank_level", 100.0], [2538, "pour", "pure_water"],
  [2550, "log"], [2551, "shot", "90_full_tank_hands_back"],
  # one scoop of salt out at a time, and the scoop put back in the sack
  [2552, "salt_cake", 0.0], [2553, "look", 3.0], [2563, "hover", "salt"], [2570, "click"], [2585, "click"],
  [2600, "log"], [2601, "hold_id", "salt"], [2603, "hover", "salt"], [2612, "shot", "91_put_salt_back"],
  [2613, "click"], [2625, "log"],
  # lights out at the hanging lamp's pull chain: dark, the DAY 2 card, the morning
  [2660, "look", 2.0], [2670, "hover", "pendant"], [2685, "shot", "78_hover_pull_chain"],
  [2686, "click"], [2695, "shot", "79_lights_out"], [2755, "shot", "80_day_card"], [2835, "shot", "81_next_morning"],
  # the reef's heat and oxygen (tank/reef_fixes.gd): put the lantern out, turn the feeder down
  [2838, "leave_view"], [2840, "look", -4.2], [2850, "hover", "lantern"], [2862, "shot", "92_hover_lantern"],
  [2863, "flag", "dlg_inspect_lantern_seen"], [2864, "hover", "lantern"], [2870, "click"], [2885, "shot", "93_lantern_out"],
  [2886, "flag", "dlg_inspect_feeder_seen"], [2887, "hover", "feeder"], [2897, "shot", "94_hover_feeder"], [2898, "click"],
  [2905, "hover", "airline"], [2915, "shot", "95_hover_airline"], [2916, "click"],
  # the supply cabinet's shelves: an air pump, an ice pack, a bottle
  [2935, "look", 3.0], [2945, "hover", "cabinet"], [2955, "click"], [2995, "shot", "96_cabinet_view"],
  [2996, "supply_slot", 0], [2997, "click"], [3005, "supply_slot", 2], [3006, "click"], [3014, "supply_slot", 3],
  [3015, "click"], [3030, "shot", "97_supplies_taken"], [3031, "supply_slot", 1], [3040, "shot", "98_hover_sea_lettuce"],
  [3041, "point", Vector2(20, 12)], [3042, "click"],
  # one plus one: the aerator and the ice bottle, then the spare battery from the dock to run the aerator
  [3060, "craft2", "air_pump", "airline"], [3075, "craft2", "ice_pack", "bottle"],
  [3090, "look", 1.2], [3100, "hover", "battery2"], [3110, "shot", "99_hover_spare_battery"], [3111, "click"],
  [3130, "craft2", "aerator", "battery"], [3145, "give", "sea_lettuce"], [3150, "fixlog"],
  # into the tank: aerator, ice bottle, and sea lettuce in place of the dying kelp
  [3151, "pour", "battery_aerator"], [3152, "pour", "ice_bottle"], [3153, "pour", "sea_lettuce"], [3160, "fixlog"],
  [3161, "look", -4.2], [3180, "hover", "tank"], [3190, "click"], [3228, "shot", "100_tank_with_fixes"],
  [3229, "point", Vector2(20, 12)], [3230, "click"],
  # report the fixes over the radio; the answers come on later mornings
  [3240, "report_all"], [3241, "fixlog"], [3242, "day"], [3250, "fixlog"],
  [3251, "look", 2.0], [3270, "shot", "101_radio_answer_waiting"], [3271, "answer_radio"], [3280, "answer_radio"],
  [3290, "answer_radio"], [3300, "fixlog"], [3301, "day"], [3310, "answer_radio"], [3320, "answer_radio"],
  [3330, "fixlog"], [3331, "day"], [3340, "fixlog"], [3341, "look", -4.2], [3360, "shot", "102_tank_days_later"],
  [3361, "quit"],
]



func _run(out: String) -> void:
	for s in STEPS:
		while _main.clock < s[0]:
			_sound_log()
			await get_tree().process_frame
		await _do(s, out)


var _sound_logged := -1e9


## every 5 s of the clock: what the room's loops and the music are doing (audio/)
func _sound_log() -> void:
	if _main.clock - _sound_logged < 120.0:
		return
	_sound_logged = _main.clock
	var lv: Dictionary = _main.sounds.levels
	var parts := []
	for k: String in lv:
		if lv[k] > 0.01:
			parts.append("%s=%.2f" % [k, lv[k]])
	print("demo sound @%d: %s music=%s" % [_main.clock, " ".join(parts), _main.music.playing])


func _do(s: Array, out: String) -> void:
	var main := _main
	match s[1]:
		"shot":                          # save the screen as <name>.png
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join(s[2] + ".png"))
		"hover":                         # put the cursor on an object group (+ an optional offset)
			main.cursor_override = main.picker.screen_point(s[2]) + (s[3] if s.size() > 3 else Vector2.ZERO)
		"point":                         # put the cursor on a screen pixel
			main.cursor_override = s[2]
		"pan":                           # park the cursor on that screen edge so the view pans
			main.cursor_override = Vector2(1.0 if s[2] == "left" else main.W - 2.0, main.H / 2.0)
		"click":                         # where the cursor was just put, even if no frame has read it yet
			if main.cursor_override != null:
				main.cursor = main.cursor_override
			main.click()
		"close_box":                     # the microfiche's close box
			main.cursor_override = main.ui.microfiche.CLOSE
		"radio":                         # the radio's front panel (its group's centre is up the coax)
			var f: Array = main.meta.points.radio_front
			main.cursor_override = main.camera.unproject_position(Vector3(f[0], f[1], f[2]))
		"contact":                       # mark stations as reached
			for id in s[2]:
				GameState.contact_station(id)
		"fiche_center":                  # centre the microfiche on Vector2(lat, lon)
			main.ui.microfiche.center_on(s[2].x, s[2].y)
		"fiche_mark":                    # hover a station's mark
			var st: Dictionary = GameState.stations[s[2]]
			main.cursor_override = main.ui.microfiche.screen_px(st.lat, st.lon)
		"fiche_click":                   # click (press + release) inside a station's revealed patch
			var sc: Dictionary = GameState.stations[s[2]]
			main.cursor_override = main.ui.microfiche.screen_px(sc.lat - 1.5, sc.lon + 1.5)
			main.cursor = main.cursor_override
			main.click()
			main.ui.release_click(main.cursor_override)
		"hold":                          # put an inventory item on the cursor, as clicking its slot does
			main.ui.inventory.held = InventoryManager.get_item(s[2])
		"tank_slot":                     # the middle of one of the tank panel's item slots
			main.cursor_override = main.tank_panel.slot_rect(s[2]).get_center()
		"radio_slot":                    # the middle of one of the radio close-up's repair slots
			main.cursor_override = main.radio_repair.slot_rect(s[2]).get_center()
		"release":                       # let go of the left button (ends a drag, as main.gd does)
			main.ui.release_click(main.cursor)
			if main.ui.inventory.drag_released(main.cursor):
				main.click()
		"debug":                         # open the F9 menu
			main.debug_menu.open = true
			main.cursor_override = Vector2(240, 80)
		"dialogue":
			main.debug_menu.open = false
			main.ui.dialogue.start(s[2])
			main.ui.dialogue._chars_shown = 999.0
			main.cursor_override = Vector2(main.W / 2.0, main.H / 2.0)
		"radio_dialogue":
			GameState.set_flag("radio_fixed", true)
			main.ui.dialogue.start(s[2])
			main.ui.dialogue._chars_shown = 999.0
			main.cursor_override = Vector2(main.W / 2.0, main.H / 2.0)
		"dialogue_line":                 # jump the open dialogue to a line, fully shown
			main.ui.dialogue.current_line_idx = s[2]
			main.ui.dialogue._chars_shown = 999.0
		"finish_radio_dialogue":
			while main.ui.dialogue.is_active() and not main.ui.dialogue.closing:
				main.ui.dialogue._chars_shown = 999.0
				main.ui.dialogue.skip_or_advance()
		"open_journal":
			main.ui.open_panel("journal", main.clock)
			main.cursor_override = Vector2(main.W / 2.0, main.H / 2.0)
		"close_panel":                   # shut whatever panel or close-up is open
			main.ui.close_panel()
			for v in main.views:
				v.exit(main.clock)
		"look":                          # jump the room camera to x (m)
			main.room_camera.x = s[2]
			main.room_camera.velocity = 0.0
		"battery":                       # the lead-acid battery: "charging", "charged" or "taken"
			main.picker.groups.battery.visible = s[2] != "taken"
			GameState.set_flag("took_battery", s[2] == "taken")
			GameState.set_flag("battery_charged", s[2] == "charged")
		"shutters":                      # open (true) or close the storm shutters
			if main.shutters.is_open != s[2]:
				main.shutters.toggle()
		"weather":                       # switch the weather outside straight away; the open
			main.weather.set_weather(s[2])   # window's heat is full at once, so each shot shows its heat
			main.shutters._heat_from = main.shutters.MAX_HEAT
			main.shutters._heat_at = -1e9
		"jug":                           # set how full the water filter's jug is
			main.water_filter.fill = s[2]
		"pour":                          # a carried item goes into the tank's first slot, as the close-up does
			for it: ItemData in InventoryManager.inventory.items.duplicate():
				if it.id == s[2]:
					InventoryManager.remove_item(it)
					main.tank_panel.contents[0] = it
					main.tank_panel.changed.emit()
					break
		"craft2":                        # two carried items onto the workbench, and make what they make
			var bench = main.workbench
			bench.slots = [null, null]
			for k in 2:
				for it: ItemData in InventoryManager.inventory.items:
					if it.id == s[2 + k]:
						InventoryManager.remove_item(it)
						bench.slots[k] = it
						break
			print("demo craft %s + %s -> %s" % [s[2], s[3], bench.result()])
			bench.craft(Vector2(240, 135))
		"leave_view":                    # straight back to the room from a close-up, no camera move
			for v in main.views:
				v.exit(main.clock)
				v.t = 0.0
		"supply_slot":                   # the cursor on one of the supply cabinet's shelves
			main.cursor_override = main.supplies.slot_rect(s[2]).get_center()
		"report_all":                    # report every fix over the radio
			while main.fix_reports.unreported() != "":
				main.fix_reports.report()
				main.ui.dialogue.close()
		"answer_radio":                  # answer the call waiting on the radio, if any
			var d = main.ui.dialogue
			if d.has_pending_radio():
				print("demo radio @day %d: %s" % [GameState.day, d._pending_radio.get("id", "?")])
				d.answer_pending_radio(main.clock)
				d.close()
		"day":                           # on to the next day, as lights out does
			GameState.advance_day()
		"fixlog":                        # print the reef fixes' state
			var f = main.reef_fixes
			var r: Array = main.tank_panel.readings
			print("demo fish @%d day %d: health=%.2f state=%s severity=%.2f" % [main.clock, GameState.day,
				main.fish_health.health, main.fish_health.label(), main.fish_health.severity()])
			print("demo fixes @%d day %d: lantern=%s feeder_high=%s nutrients=%.2f aerator=%s(%.0fs) ice=%.2f lettuce=%s cabin=%.1f tank=%.1f o2=%.1f ph=%.2f inv=%s reported=%s queue=%d" % [
				main.clock, GameState.day, f.lantern_lit, f.feeder_high, f.nutrients, f.aerator, f.aerator_left, f.ice,
				f.lettuce, main.climate.temp, r[0].value, r[2].value, r[1].value,
				InventoryManager.inventory.items.map(func(it): return it.id), main.fix_reports.reported, main.ui.dialogue._radio_queue.size()])
		"give":                          # an item straight into the inventory
			InventoryManager.add_item(InventoryManager.get_item(s[2]).duplicate())
		"tank_level":                    # set the tank's water level, %
			main.tank_panel.readings[main.tank_water.LEVEL].value = s[2]
		"log":                           # print what the inventory, jerrycan and tank hold
			print("demo log @%d: inv=%s jug_here=%s fill=%.2f level=%.1f" % [main.clock,
				InventoryManager.inventory.items.map(func(it): return it.id), main.water_filter.jug_here,
				main.water_filter.fill, main.tank_panel.readings[main.tank_water.LEVEL].value])
		"clear_inv":                     # empty the inventory bar
			main.ui.inventory.held = null
			InventoryManager.clear()
		"salt_cake":                     # set how caked the salt sack is
			main.salt_bag.cake = s[2]
		"hold_id":                       # put the carried item with this id on the cursor
			for it: ItemData in InventoryManager.inventory.items:
				if it.id == s[2]:
					main.ui.inventory.held = it
		"craft_slot":                    # the middle of one of the crafting slots
			main.cursor_override = main.workbench.SLOTS[s[2]].get_center()
		"give_caked_pair":               # another jerrycan of pure water and a scoop of caked salt
			for it: ItemData in InventoryManager.inventory.items.duplicate():
				if it.id in ["salt", "saltwater", "ice_pack", "bottle", "speaker", "battery"]:
					InventoryManager.remove_item(it)
			InventoryManager.add_item(InventoryManager.get_item("pure_water").duplicate())
			var caked: ItemData = InventoryManager.get_item("salt").duplicate()
			caked.set_meta("cake", 0.9)
			caked.name = "CAKED REEF SALT"
			caked.icon = main.salt_bag.CAKED_ICON
			InventoryManager.add_item(caked)
		"point_slot_last":               # the cursor on the last filled inventory slot
			main.cursor_override = main.ui.inventory.slot_rect(InventoryManager.inventory.items.size() - 1).get_center()
		"drop":                          # put down whatever is on the cursor
			main.ui.inventory.held = null
		"flag":                          # set a GameState flag
			GameState.set_flag(s[2])
		"quit":
			get_tree().quit()
