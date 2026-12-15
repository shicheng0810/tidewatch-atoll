extends "res://../tests/playthrough.gd"
## The actual main scene processes packets with revisions, UI delays, navigation
## and saves. This test never calls commit on the lesson under test.
const Inquiry := preload("res://core/inquiry.gd")
const Saves := preload("res://app/saves.gd")
var draws := false
var sent := 0
var all_steps := {}
var hold_index := -1
var races := 0


func state() -> Dictionary:
	return a.radio.helm.expose(a, a.radio.snapshot(a))


func pack(op: String, value: int) -> Dictionary:
	var data = {"op": op, "value": value, "revision": a.radio.revision}
	if op not in ["begin", "story"]:
		data.turn = a.radio.helm.turn
	return data


func apply(packet: Dictionary) -> bool:
	return a.radio.receive(a, JSON.stringify(packet))


func ask(id: String) -> bool:
	return apply({"action": id, "revision": a.radio.revision})


func send(op: String, value := 0) -> bool:
	var data := pack(op, value)
	var wrong := data.duplicate()
	wrong.revision -= 1
	check(not apply(wrong), "late utterance")
	if wrong.has("turn"):
		wrong.revision += 1
		wrong.turn = (wrong.turn + 1) % 10
		check(not apply(wrong), "cross-seat answer")
	var ok := check(apply(data), "rejected " + str(data) + " on " + str(state()))
	if ok:
		check(not apply(data), "same phrase accepted twice " + str(data))
		sent += 1
	tick(.42)
	return ok


func open_room(count: int, main := false) -> void:
	n = count
	keys = Seats.DEFAULT_KEYS.slice(0, n)
	a.settings.manual_confirm = n == 5
	check(not apply(pack("story", 11)), "too many")
	check(not apply(pack("begin", 0)), "empty class")
	var packet := pack("story", n)
	packet.value = true
	check(not apply(packet), "boolean is not a count")
	send("story" if main else "begin", n)
	check(a.radio.helm.enabled and state().people == n, "crew count")
	check(state().scope == ("voyage" if main else "independent"), "scope")
	check(not apply(pack("begin", 1)), "launch inside game")
	a.mixer.speak("")


func bad_input() -> void:
	var start := state()
	var ticket := pack("choose", 0)
	ticket["score"] = 99
	check(not apply(ticket), "score packet")
	check(not apply(pack("choose", -1)), "negative")
	check(not apply(pack("choose", 30)), "outside")
	check(not apply(pack("advance", 2)), "wrong field")
	check(not apply(pack("retry", 1)), "unknown move")
	check(not apply(pack("repair", 27)), "unknown request")
	check(not ask("advance"), "teacher played")
	check(not ask("choose"), "teacher voted")
	check(not ask("load"), "model played")
	for k in [KEY_Q, KEY_Y, KEY_ENTER, KEY_2, KEY_LEFT, KEY_SPACE]:
		key(k)
	tick(.57)
	check(state().turn == start.turn and state().revision == start.revision, "keyboard crossed voice gate")
	check(a.seats.values.count(-1) == n, "mutated before speech")
	send("propose", 0)
	check(state().task == "verify" and a.seats.values.count(-1) == n, "proposal committed")
	check(not apply(pack("verify", 7)) and not apply(pack("choose", 1)), "skipped confirmation")
	send("verify", 0)
	check(state().turn == start.turn and a.seats.values.count(-1) == n, "decline lost turn")
	send("pause")
	check(state().task == "resume", "voice pause")
	check(not apply(pack("choose", 0)) and not ask("ice"), "changed while paused")
	send("resume")
	check(state().turn == start.turn and state().task == start.task, "resume")
	check(ask("refocus"), "refocus")
	check(state().turn == start.turn and a.seats.values.count(-1) == n, "lost turn")
	check(ask("refocus") and state().caption == "back_again", "repeated interruption")


func wait_for_action() -> Dictionary:
	var data := state()
	for i in 230:
		if not data.room or (data.task != "moving" and data.ready):
			break
		tick(.08)
		data = state()
	check(not data.room or (data.ready and data.task != "moving"), "never became ready " + str(data))
	return data


func snap_once(id: String) -> void:
	if draws and not snapped.has(id):
		await draw_view(.004)
		await snap(id, true)


func experiment(linked := false) -> void:
	var model: Inquiry = a.survey
	var missed := false
	var before: int = a.radio.revision
	var cap := 0
	var last_turn := -1
	var prior := ""
	while a.screen == "survey" and cap < 260 and not errors:
		var b := wait_for_action()
		check(b.active and b.room and b.scope == ("linked" if linked else "independent"), "experiment inactive")
		var marker = "%s:%d:%d:%d" % [b.phase, b.leg, model.review_tries, model.misses]
		if b.task == "revisit":
			check(b.turn == last_turn, "reflection changed respondent")
		elif marker == prior and b.task in ["pick", "flag", "explain"]:
			check(b.turn == (last_turn + 1) % n, "silent or skipped seat")
		prior = marker
		last_turn = b.turn
		if cap == 0:
			send("repair", 0)
			check(state().turn == last_turn, "repair stole a choice")
			var last := pack("choose", 1)
			a.open("pause")
			check(not apply(last), "paused mutation")
			a.back()
			tick(.44)
			check(not apply(last), "old question after unpause")
			check(ask("ice"), "ice route")
			check(model.route == "ice", "route not changed")
			if not linked:
				check(ask("twins"), "twins route")
		await snap_once("short%d-%s" % [n, marker.replace(":", "-")])
		match b.task:
			"explain":
				check(not apply(pack("choose", 0)), "answer bypassed reason")
				check(ask("refocus") and state().caption == "reason_back", "wrong redirect")
				send("evidence", 6)
				check(state().stage == "hint", "no evidence hint")
				send("evidence", 2 if linked else 0)
			"revisit":
				check(state().stage == "shared", "the class explained a clue")
				send("advance")
			"pick":
				var pick: int = 0
				match b.phase:
					"load":
						pick = b.turn % 3
					"review":
						pick = (model.EXPECTED[b.route] + int(not model.review_tries)) % 3
					"transfer":
						pick = model.EXPECTED[b.route]
					"results":
						pick = 1
				send("choose", pick)
			"flag":
				if not missed and not b.assigned:
					send("repair", 2)
					check(state().caption == "voice_need_clue", "ambiguous flag")
				var where: int = (model.buoys.find(model.goal) + int(not missed)) % 3
				if cap % 3 == 0:
					send("propose", where)
					send("verify", 1)
				else:
					send("choose", where)
			"lock":
				check(a.settings.manual_confirm, "unrequested lock")
				send("advance")
			"continue":
				if b.phase == "miss":
					missed = true
					check(model.deliveries.is_empty(), "wrong target produced evidence")
				if b.phase == "receipt":
					check(b.observed == model.samples[-1][2], "receipt mismatch")
				send("advance")
			_:
				check(false, "unsupported task " + str(b))
		cap += 1
	check(a.radio.revision > before and cap < 260, "expedition stalled")
	check(model.leg == 3 and model.misses == 1 and model.first_try == 0 and model.review_tries == 2, "bad debrief")
	check(a.screen == ("play" if linked else "title"), "bad return page")
	if not linked:
		check(not state().room and a.survey == null, "active after leaving")


func side_trip() -> void:
	var before := state()
	var original: Dictionary = a.voyage.pack()
	var partial: Array = a.seats.values.duplicate()
	var pending := pack("choose", 0)
	check(ask("wind"), "could not interrupt lesson with experiment")
	tick(.55)
	check(a.survey is Inquiry and a.survey.route == "wind", "missing branch")
	check(not apply(pending), "prior vote leaked in")
	await experiment(true)
	wait_for_action()
	check(not a.panel and state().room and state().scope == "voyage", "interrupted return")
	check(a.seats.values == partial and a.voyage.pack() == original, "voice side trip overwrote voting")
	check(state().turn == before.turn and state().task == before.task, "wrong seat on return")
	check(not apply(pending), "delayed classroom vote accepted")


func cross(b: Dictionary) -> void:
	var c = a.channel
	var order: int = b.turn
	var old_phase: float = c.phase
	var old_row: int = c.index
	tick(2.3)
	check(c.index == old_row and c.phase == old_phase and c.active(), "time limit while speaking")
	check(not b.has("wanted") and not b.has("correct") and not b.has("target"), "answer leaked")
	if hold_index != old_row:
		races += 1
		hold_index = old_row
	check(state().turn == order, "silent timeout")
	if b.task == "lane":
		send("choose", c.waves[old_row].lane)
	elif b.task == "leap":
		check(c.elevated() and c.jump_window(), "jump timing")
		send("choose", 1)
	else:
		check(not c.fired[order], "fired automatically")
		send("choose", int(c.waves[old_row].wanted))


func voyage() -> void:
	var count := 0
	var joined := false
	var loaded := false
	var did_retry := false
	var v: Voyage
	races = 0
	while a.screen != "title" and count < 950 and not errors:
		var b := wait_for_action()
		v = a.voyage
		var s := v.step
		check(b.step == s.id and not b.has("answer") and b.room, "wrong active lesson")
		all_steps[s.id] = true
		if b.task == "choice" and not joined and b.turn == (1 if n > 1 else 0):
			joined = true
			await side_trip()
		if b.task == "freight" and not loaded:
			loaded = true
			var store: Dictionary = v.pack()
			a.to_title()
			tick(.37)
			open_room(n, true)
			v = a.voyage
			check(store == v.pack(), "resume failed")
			b = state()
			var votes: Array[int] = a.seats.values.duplicate()
			send("repair", 1)
			var waiting := state()
			check(waiting.caption == "voice_crates_again", "missing freight sentence starter")
			check(waiting.task == "freight" and waiting.turn == b.turn, "lost cargo turn")
			check(store == v.pack() and votes == a.seats.values, "retry changed freight")
			check(waiting.loads == b.loads and waiting.step == b.step, "changed legal quantities")
		if not b.task == "next" and s.kind != "cargo":
			await snap_once("voyage%d-%s-%s" % [n, b.step, b.task])
		match b.task:
			"explain":
				var old: Dictionary = v.pack()
				send("evidence", 8)
				check(state().stage == "example" and old == v.pack(), "support changed score")
				send("evidence", {"twins": 0, "thin": 3, "transfer": 4}[b.theme])
			"revisit":
				check(state().stage == "together", "support attribution lost")
				send("advance")
			"choice":
				send("choose", s.answer)
			"freight":
				send("choose", v.legal_loads().find(1))
			"tally":
				var answer: int = v.correct_count(b.turn)
				if not did_retry:
					answer = (answer + 1) % v.options_for(b.turn)
					did_retry = true
				send("choose", answer)
			"lock", "next":
				if b.feedback and s.kind == "leg":
					check(v.pending.values.count(1) == v.pending.values.size(), "incorrect crossing result")
				send("advance")
			"home":
				check(v.finished and v.attempts() == 0, "not at finish")
				check(v.results.match.size() == 2, "failed one count")
				check(races == 30, "expected 30 buoys, got " + str(races))
				send("advance")
			"collect", "leap", "lane":
				cross(b)
			_:
				check(false, "unknown story move " + str(b))
		count += 1
	check(loaded and joined and count < 950 and not state().room, "unfinished lesson")
	if not errors:
		check(a.slots.solo == null and a.slots.crew == null, "wrote a conventional voyage")
		check(a.saves.game("solo") == null and a.saves.game("crew") == null, "overwrote normal saves")
		var records := Saves.new(a.saves.base.path_join("classroom/%02d" % n))
		check(records.game("solo" if n == 1 else "crew").finished, "completed voyage not written")


func start() -> void:
	path = ProjectSettings.globalize_path("res://../build/helm-" + str(root.size.x))
	DirAccess.make_dir_recursive_absolute(path)
	a = load("res://scenes/main.tscn").instantiate()
	draws = DisplayServer.get_name() != "headless"
	screenshot = "selected"
	a.testing = true
	a.test_slot = path.path_join("isolated-" + str(Time.get_ticks_usec()))
	root.add_child(a)
	u = a.hud
	u.testing = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	tick(.57)
	for count in [1, 5, 10]:
		open_room(count)
		bad_input()
		await experiment()
		if errors:
			break
		open_room(count, true)
		bad_input()
		await voyage()
		if errors:
			break
	var expected: Array = Voyage.new().route.map(func(row): return row.id)
	check(all_steps.keys() == expected, "step coverage " + str(all_steps.size()))
	print(
		"PASS: " if not errors else "FAIL: ",
		checks,
		" voice checks, ",
		sent,
		" turns, ",
		all_steps.size(),
		" phases, ",
		errors,
		" errors, tiny ",
		tiny.keys().slice(0, 3)
	)
	await a.shutdown()
