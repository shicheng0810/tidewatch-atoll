extends SceneTree
## End-to-end test. No production test commands. Inject real Godot input events
## in viewport coordinates and advance only the elapsed time, never the model.
const Collection := preload("res://core/collection.gd")
const Seats := preload("res://app/stations.gd")
const Voyage := preload("res://core/voyage.gd")
var a
var u
var n := 1
var route := "voyage"
var screenshot := ""
var run_root := ""
var checks := 0
var log_lines := []
var path := ""
var snapped := {}
var errors := 0
var step_no := 0
var armed := true
var prev := ""
var short_run := false
var keys := []
var count_press := 0
var tiny := {}
var seen := {}


func _initialize() -> void:
	begin_test.call_deferred()


func begin_test() -> void:
	# The test sends events to this viewport explicitly. Never mix a person's
	# desktop activity into the scripted sequence or take focus between cases.
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_input_event_callback(Callable(), root.get_window_id())
		root.set_flag(Window.FLAG_NO_FOCUS, true)
		if OS.get_name() == "macOS":
			root.mode = Window.MODE_MINIMIZED
	start()


func check(condition: bool, desc: String) -> bool:
	checks += 1
	if not condition:
		if errors < 10:
			printerr("FAIL: ", desc, " [", a.screen, " ", a.panel, " ", u.targets.keys(), "]")
		errors += 1
	return condition


func tick(t: float) -> void:
	while t > .00001:
		var dt := minf(.05, t)
		u._process(dt)
		a._process(dt)
		t -= dt


func rendered() -> void:
	# Exercise rendering even when a desktop compositor hides the window.
	# A forced draw doesn't swap the user's on-screen buffers.
	RenderingServer.force_draw.call_deferred(false, 1. / 60.)
	await RenderingServer.frame_post_draw


func draw_view(t := .41) -> void:
	tick(t)
	a.sea._process(.68)
	u.queue_redraw()
	await process_frame
	await rendered()
	var viewport := Rect2(0, 0, 1600, 900)
	var list: Array = u.targets.keys()
	for id: String in list:
		var r: Rect2 = u.targets[id]
		check(viewport.encloses(r), "out of screen " + id + " " + str(r))
		check(r.size.x >= 34 and r.size.y >= 34, "tiny control " + id)
		for code: String in list:
			if code > id:
				check(not r.intersects(u.targets[code]), "overlap: " + id + " " + code)
	for x in u.bounds_log:
		if x[3] < 21:
			tiny[x[0]] = x[3]
		if x[3] < 16 and not x[0].begins_with("Day"):
			check(false, "text too small: " + str(x))
	if a.error_state:
		check(false, "save failed " + a.error_state)


func snap(key: String, force := false) -> void:
	if screenshot.is_empty() or snapped.has(key) or (not force and screenshot != "all"):
		return
	snapped[key] = true
	await process_frame
	await rendered()
	var image := root.get_texture().get_image()
	image.save_png(path + "/" + key + ".png")


func click(id: String) -> void:
	if not check(u.targets.has(id), "missing " + id):
		return
	var p: Vector2 = u.targets[id].get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = p
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		root.push_input(ev, true)
	seen[id] = true


func key(code: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		root.push_input(ev, true)


func start() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		n = int(args[0])
	if args.size() > 1:
		route = args[1]
	if args.size() > 2:
		screenshot = args[2]
	short_run = route == "challenge"
	keys = Seats.DEFAULT_KEYS.slice(0, n)
	run_root = "res://../build/e2e-%d-%s/" % [n, route]
	path = ProjectSettings.globalize_path(run_root)
	DirAccess.make_dir_recursive_absolute(path)
	a = load("res://scenes/main.tscn").instantiate()
	a.testing = true
	a.test_slot = run_root + "saves-" + str(Time.get_ticks_usec()) + "-test"
	root.add_child(a)
	u = a.hud
	u.testing = true
	a.set_process(false)
	u.set_process(false)
	a.sea.set_process(false)
	await draw_view()
	await snap("00-title", true)
	if route == "survey":
		await experiment()
		print(
			"Survey playthrough x",
			n,
			": ",
			checks,
			" checks, ",
			errors,
			" errors. Small text ",
			tiny.keys().slice(0, 20)
		)
		print("PASS" if not errors else "FAIL")
		await a.shutdown()
		return
	if n == 1 and not short_run:
		await menu_tests()
	if short_run:
		click("run")
		await draw_view()
		click("run_crew" if n > 1 else "run_solo")
	else:
		click("crew" if n > 1 else "solo")
	await draw_view()
	if n > 1:
		check(a.screen == "pair", "expected lobby")
		await snap("01-lobby")
		for k in keys:
			key(k)
		await draw_view()
		check(a.seats.devices.size() == n, "join count")
		await snap("02-joined", true)
		click("pair")
		await draw_view()
		for k in keys:
			key(k)
		await snap("03-verified")
		await draw_view(.99)
	if not check(a.screen == "play", "start play"):
		a.shutdown()
		return
	while a.screen != "finish" and step_no < 178 and errors == 0:
		if a.screen == "race":
			await sail()
		elif a.screen == "play":
			await turn()
		else:
			check(false, "unexpected state")
		await draw_view(.45)
		step_no += 1
	if check(a.screen == "finish", "end not reached"):
		await snap("95-finish", true)
		check(
			Collection.owns(a.saves.options(), Collection.RUN if short_run else Collection.VOYAGE),
			"missing boat reward"
		)
		if not short_run:
			check(a.voyage.report().seals.size() == 4, "missing locks")
			click("report")
			await draw_view()
			await snap("96-report", true)
			click("journal_done")
			await draw_view()
		click("home")
		await draw_view()
		check(a.screen == "title", "return to title")
		if not short_run:
			click("solo" if n == 1 else "crew")
			await draw_view()
			await snap("97-resume")
			click("continue")
			await draw_view()
			check(a.screen == "finish", "completed checkpoint")
			click("home")
			await draw_view()
	print(
		"Playthrough ",
		route,
		" x",
		n,
		": ",
		checks,
		" checks, ",
		step_no,
		" screens, ",
		errors,
		" errors. Controls ",
		seen.keys()
	)
	print("Small text: ", tiny.keys().slice(0, 18))
	print("PASS" if errors == 0 else "FAIL")
	await a.shutdown()


func menu_tests() -> void:
	for name in ["credits", "settings", "quit"]:
		click(name)
		await draw_view()
		await snap("menu_" + name, true)
		if name == "credits":
			click("help")
			await draw_view()
			await snap("menu_help", true)
			click("help_done")
			await draw_view()
			click("licenses")
			await draw_view()
			await snap("menu_credits_details")
			click("back")
		if name == "settings":
			for id in ["sound-", "sound+", "music+", "music-", "slow", "motion", "mute", "manual_confirm", "high"]:
				click(id)
				await draw_view(.14)
				if id in ["slow", "motion", "mute", "manual_confirm", "high"]:
					click(id)
					await draw_view(.14)
		await draw_view()
		click("back")
		await draw_view()
		check(a.panel == "", "return " + name)


func turn() -> void:
	var v: Voyage = a.voyage
	var s := v.step
	var note := not v.pending.is_empty()
	var label := "s%02d-%s" % [v.cursor, s.id]
	var id: String = s.id
	var favored: bool = (
		id in ["boast", "match", "storms", "s3_0", "s5_0", "g4_4", "audit", "transfer", "rescue", "read"]
	)
	var k := label + ("-out" if note else "")
	await snap(k, favored)
	if s.id == "boast" and not note:
		click("journal")
		await draw_view()
		await snap("04-journal", true)
		click("journal_done")
		await draw_view()
		key(KEY_ESCAPE)
		await draw_view()
		await snap("05-paused", true)
		click("resume")
		await draw_view()
	if not note and s.kind == "audit":
		await draw_view(3.55)
		await snap("audit-in-progress", true)
		click("show_all")
		await draw_view()
		await snap("audit-done", true)
	if note or s.kind in ["talk", "audit", "leg"]:
		if n == 1:
			click("advance")
		else:
			for code in keys:
				key(code)
			tick(.59)
	else:
		var votes := []
		for i in n:
			if s.kind == "choice":
				votes.append(s.answer if s.id != "boast" else i % 2)
			elif s.kind == "cargo":
				var f := v.day()
				votes.append(
					v.legal_loads().find(v.model.recommended(f)) if i % 5 != 2 else v.legal_loads().size() - 1
				)
			elif s.kind == "count":
				votes.append(v.correct_count(i))
		if n == 1 and s.kind == "count":
			for i in 30:
				var d: Array = v.model.logbook[i]
				if d[0] == "gusty" and d[1] == "dark" and (s.stage == 0 or d[2] == "storm"):
					click("tile" + str(i))
		elif n == 1:
			click("select" + str(votes[0]))
		else:
			for i in n:
				for j in votes[i] + 1:
					key(keys[i])
					tick(.071)
				if i == 0:
					tick(2.25)
					check(a.voyage.cursor == v.cursor and not v.pending, "one vote committed the crew")
		await draw_view(.11)
		check(a.seats.values == votes, "choice mismatch " + str([a.seats.values, votes]))
		await snap(k + "-in", favored)
		if n == 1:
			click("commit")
		else:
			tick(2.13)
	if not short_run:
		var loaded = a.saves.game(a.slot)
		check(loaded != null and loaded.pack() == a.voyage.pack(), "file checkpoint diverged " + label)
	check(not a.panel, "unexpected menu " + label)


func sail() -> void:
	var id: String = a.voyage.step.id
	await snap(id + "-ready")
	await draw_view(1.7)
	var j := 0
	while a.screen == "race" and j < 1200:
		j += 1
		var c = a.channel
		var wave: Dictionary = c.waves[c.index]
		if c.manual() and c.selected != wave.lane:
			key(KEY_UP if c.selected > wave.lane else KEY_DOWN)
		if c.jump_window() and c.raised_at < 0:
			await draw_view(.0)
			await snap(id + "-jump", true)
			key(KEY_SPACE)
		if c.active() and wave.wanted and not c.manual():
			for i in n:
				if not c.fired[i]:
					key(keys[i] if n > 1 else KEY_SPACE)
		tick(.095)
		if a.screen == "race" and c.phase > .3 and c.phase < .36 and c.index < 2:
			await draw_view(.0)
			await snap(id + "-sail" + str(c.index), true)
			if c.index == 0:
				key(KEY_ESCAPE)
				check(a.panel == "pause", "pause in leg")
				var at: float = c.phase
				for i in n:
					key(keys[i])
				tick(.47)
				check(at == c.phase, "motion during pause")
				key(KEY_ESCAPE)
				tick(.24)
	check(j < 1200 and a.screen == "play", "sailing stuck")
	if a.voyage.pending:
		check(
			a.voyage.pending.right == a.voyage.pending.values.size(),
			"steer/match miss " + id + " " + str(a.voyage.pending.values)
		)


func crew_cycle(values: Array) -> void:
	for i in n:
		for j in int(values[i]) + 1:
			key(keys[i])
			tick(.08)
	tick(2.42)


func field_next() -> void:
	if n == 1:
		click("field_confirm")
	else:
		for code in keys:
			key(code)
		tick(.58)
	await draw_view(.48)


func experiment() -> void:
	var solo_before = a.saves.game("solo")
	var crew_before = a.saves.game("crew")
	click("explore")
	await draw_view(.47)
	await snap("01-explore", true)
	click("field_solo" if n == 1 else "field_crew")
	await draw_view(.45)
	if n > 1:
		for k in keys:
			key(k)
		await draw_view(.39)
		key(KEY_ENTER)
		await draw_view(.58)
		for k in keys:
			key(k)
		await draw_view(1.07)
	if not check(a.screen == "survey", "missing expedition"):
		return
	var m = a.survey
	await snap("02-brief", true)
	await field_next()
	for batch in 2:
		if batch:
			if n == 1:
				click("field_more")
			else:
				var again := []
				again.resize(n)
				again.fill(0)
				crew_cycle(again)
			await draw_view()
		if not check(m.set_no == batch and m.phase == "sail", "next set"):
			return
		for round_no in 4:
			var prefix := "b%d-%d" % [batch, round_no]
			var exact: int = m.buoys.find(m.goal)
			var index: int = (exact + 1) % 3 if not batch and round_no in [0, 2] else exact
			if round_no == 0 and batch == 0:
				await snap("03-sailing", true)
				click("notebook")
				await draw_view()
				await snap("04-notebook", true)
				click("journal_done")
				await draw_view()
				key(KEY_ESCAPE)
				await draw_view()
				click("guide")
				await draw_view()
				await snap("05-guide", true)
				click("journal_done")
				await draw_view()
				click("resume")
				await draw_view()
			if n == 1:
				click("field" + str(index))
				if not round_no and not batch:
					tick(.29)
					var press := InputEventKey.new()
					press.physical_keycode = KEY_LEFT
					press.pressed = true
					root.push_input(press, true)
					tick(.48)
					check(m.chosen == -1 and m.pilot.velocity.x < 0, "steering did not take over")
					press.pressed = false
					root.push_input(press, true)
					await draw_view()
					click("field" + str(index))
			else:
				var votes := []
				votes.resize(n)
				votes.fill(index)
				if n >= 3:
					votes[0] = (index + 1) % 3
				crew_cycle(votes)
			if not check(m.chosen == index, "launch target"):
				return
			await draw_view(.15)
			await snap(prefix + "-route", round_no == 0)
			if round_no == 0 and not batch and m.phase == "sail":
				key(KEY_ESCAPE)
				await draw_view()
				var pos: Vector2 = m.pilot.pos
				tick(6.)
				check(m.pilot.pos == pos and a.panel == "pause", "survey kept moving")
				click("resume")
				await draw_view(.21)
			if m.phase == "sail":
				for k in keys:
					key(k if n > 1 else KEY_SPACE)
				await draw_view(.08)
				check(m.boosters.count(true) == n, "tailwind")
				await snap(prefix + "-boosted", round_no == 0)
			var frames := 0
			while m.phase == "sail" and frames < 150:
				tick(.052)
				frames += 1
			if not check(m.phase == "receipt" and m.chosen == index, "missing receipt"):
				return
			await draw_view(.66)
			await snap(prefix + "-receipt", round_no < 2)
			check(m.samples.size() == batch * 4 + round_no + 1, "duplicate arrival")
			await field_next()
		if not check(m.phase == "predict", "missing evidence check"):
			return
		await snap("b%d-predict" % batch, true)
		if n == 1:
			click("field" + str(m.leader()))
			await draw_view(.48)
			click("field_confirm")
		else:
			var test := []
			test.resize(n)
			test.fill(m.leader())
			crew_cycle(test)
		await draw_view(.49)
		if not check(m.phase == "results", "missing study results"):
			return
		check(Collection.owns(a.saves.options(), Collection.SURVEY), "Free sail reward missing")
		check(m.outcome.right == n and m.model.logbook.size() == 34 + batch * 4, "study results changed")
		await snap("b%d-results" % batch, true)
		click("notebook")
		await draw_view(.42)
		await snap("b%d-notebook" % batch, true)
		click("trials")
		await draw_view()
		check(
			a.field.journal.size() == batch + 1 and a.field.journal[-1][3] == m.outcome.after, "wrong test history"
		)
		await snap("b%d-compare" % batch, true)
		click("trial_back")
		await draw_view()
		click("journal_done")
		await draw_view()
	if n == 1:
		click("home")
	else:
		var port := []
		port.resize(n)
		port.fill(1)
		crew_cycle(port)
	await draw_view()
	check(a.screen == "title", "return after survey")
	check(
		a.saves.game("crew") == crew_before and a.saves.game("solo") == solo_before, "survey touched voyage saves"
	)
