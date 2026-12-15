extends "res://../tests/helm.gd"
## Drive the production game through the text/voice packet boundary. The only
## answer fixture lives in this test, never the classroom bridge.
const StarChart := preload("res://core/star_chart.gd")
const Lesson := preload("res://core/lesson_run.gd")
var traversed := 0
var classes := 0


func register_course(unit: int, previous: int, cycle: int, count: int) -> bool:
	n = count
	keys = Seats.DEFAULT_KEYS.slice(0, n)
	a.settings.manual_confirm = n == 5
	var packet := {
		"op": "island",
		"value": count,
		"unit": unit,
		"previous": previous,
		"sequence": cycle,
		"revision": a.radio.revision
	}
	for pair in [
		["unit", 4],
		["previous", true],
		["previous", -2],
		["value", 0],
		["value", 11],
		["sequence", 1000000],
		["sequence", .1],
		["revision", a.radio.revision + 1],
		["raw", "hi"]
	]:
		var bad := packet.duplicate()
		bad[pair[0]] = pair[1]
		check(not apply(bad), "out of range " + str(bad))
	var empty := packet.duplicate()
	empty.previous = -1
	empty.unit = -1
	check(not apply(empty), "empty review group")
	if not check(apply(packet), "failed start"):
		return false
	tick(.56)
	var b := state()
	a.mixer.speak("")
	a.radio.voice = false
	return check(
		not apply(packet) and b.active and b.room and b.scope == "island" and b.people == count, "wrong room"
	)


func quiet_checks() -> void:
	bad_input()
	var before := state()
	check(not apply(pack("proof", 1)) and not apply(pack("unsure", 1)), "invalid answer")
	check(not ask("raise_score"), "invalid help")
	check(not ask("word_score") and not ask("example_ice/../turn"), "fabricated word cue")
	for cue in ["guide_english", "guide_speak", "guide_ask", "guide_word"]:
		check(ask(cue) and state().caption == cue and before.turn == state().turn, "procedural help")
	check(ask("repeat"), "repeat")
	var r = a.radio.study.run
	check(not r.hinted and r.rows()[r.turn].pick == -1, "nonhint affected finding")
	send("pause")
	check(not ask("word_match"), "definition during pause")
	tick(37.)
	check(a.radio.mentor.attempts == 0 and state().task == "resume", "nudge during pause")
	send("resume")
	tick(19.7)
	check(a.radio.mentor.attempts == 1 and state().caption == "island_wait", "no gentle invitation " + str(state()))
	tick(34.6)
	check(a.radio.mentor.attempts == 2 and state().caption == "island_help", "no help invitation")
	var last_ask: int = a.radio.revision
	tick(65.)
	check(a.radio.revision == last_ask and state().turn == before.turn and not r.hinted, "prompt loop")
	check(r.rows()[r.turn].pick == -1, "nudged into answering")
	check(ask("teacher") and a.panel == "radio_teacher", "teacher override")
	check(not apply(pack("choose", 1)), "voted through teacher menu")
	a.back()
	tick(.6)
	check(a.panel == "" and state().scope == "island" and state().turn == before.turn, "teacher return")


func sea_turn(b: Dictionary, unit: int) -> void:
	var model: Inquiry = a.survey
	check(model.opening.is_empty(), "fake opening vote")
	check(model.first_route == StarChart.UNITS[unit], "diverged from study goal")
	if model.leg < 2:
		check(model.route == StarChart.UNITS[unit], "first pair changed")
	if model.phase == "load" and model.leg == 0 and not b.assigned:
		var proposed: String = StarChart.UNITS[(unit + 1) % 4]
		var option := Inquiry.ROUTES.find(proposed)
		check(not apply(pack("suggest", 4)), "unknown route proposal")
		send("suggest", option)
		check(state().task == "verify" and not model.next_route and model.route != proposed, "unconfirmed route")
		check(ask("word_forecast") and state().task == "verify" and state().turn == b.turn, "word consumed a route")
		check(ask("example_forecast") and state().task == "verify" and not model.next_route, "example cast a vote")
		send("verify", 0)
		check(not model.next_route and state().turn == b.turn and state().task == "pick", "route cancellation")
		if n == 5:
			send("suggest", option)
			send("verify", 1)
		else:
			check(ask(proposed), "failed classroom request")
		check(model.next_route == proposed and model.route != proposed, "unsafe change")
		check(state().caption == "queued_" + proposed, "missing remote request")
	match b.task:
		"pick":
			var choice: int = b.turn % 3 if b.phase == "load" else model.EXPECTED[b.route]
			send("choose", choice)
		"observe":
			var w = a.radio.study.watch
			check(b.leg == 2 and w.active, "only after the second arrival")
			check(not apply(pack("advance", 0)) and not apply(pack("choose", 0)), "watch bypass")
			var expected: int = [0, 1, 4, 2][unit]
			check(w.expected(model) == expected, "check actual records " + str(w.expected(model)))
			send("notice", (expected + 1) % 2)
			check(w.revealed and state().turn == b.turn and state().task == "observe", "missed live clue")
			send("propose", expected)
			check(state().task == "verify", "observation silently chosen")
			send("verify", 1)
			check(state().task == "explain" and (n == 1 or state().turn != b.turn), "next voice")
		"explain":
			check(b.theme == StarChart.UNITS[unit], "reflection on wrong lesson")
			send("evidence", [1, 0, 3, 2][unit])
		"revisit":
			check(b.stage == "shared", "missed explanation")
			send("advance")
		"flag":
			send("choose", model.buoys.find(model.goal))
		"lock", "continue":
			send("advance")
		_:
			check(false, "wrong sea task " + str(b))


func run_course(unit: int, prior: int, cycle: int, count: int) -> void:
	if not register_course(unit, prior, cycle, count):
		return
	var r: Lesson = a.radio.study.run
	if classes == 0:
		quiet_checks()
	var steps := 0
	var observed := {}
	while not errors and a.screen == "survey" and steps < 300:
		steps += 1
		var b := wait_for_action()
		check(b.lesson == r.stage and b.island == r.unit, "reported course")
		if b.lesson == "water":
			if b.task == "observe" and n == 5:
				await snap_once(StarChart.UNITS[unit] + "-observe")
			sea_turn(b, unit)
			continue
		check(not b.has("correct") and not b.has("proof") and not b.has("rows"), "exposed rubric")
		check((b.task == "dock") == b.has("findings"), "report before end")
		check(b.scope == "island" and b.available == a.radio.HELP, "island tools")
		var id := "%s-%s-%s" % [StarChart.UNITS[r.skill()], r.stage, b.task]
		if count == 5:
			await snap_once(id)
		var c: StarChart = r.chart
		match b.task:
			"puzzle":
				var turn_tag := r.stage + str(b.turn)
				check(not apply(pack("experiment", 0)), "experiment in quiz")
				check(not observed.has(turn_tag), "repeated turn " + turn_tag)
				observed[turn_tag] = true
				check(b.cards == c.labels, "menu mismatch")
				check(not apply(pack("advance", 0)) and not apply(pack("choose", 3)), "skipped cold puzzle")
				if r.stage == "warm" and b.turn == 0:
					check(ask("ask") and not r.hinted, "clarification marked as assistance")
					check(ask("hint") and r.hinted, "warm support")
					check(ask("hint") and state().caption == c.cue("example"), "same hint twice")
					send("choose", (c.correct + 1) % 3)
				elif r.stage in ["test", "recall"] and b.turn == 1:
					var word: String = ["match", "likely", "sample", "unknown"][r.skill()]
					check(ask("word_" + word) and r.rows()[b.turn].help and not r.hinted, "word revealed a clue")
					if cycle % 2:
						check(ask("hint") and r.hinted and r.rows()[b.turn].word, "word then clue")
					check(ask("example_" + word) and state().task == "puzzle", "example became choice")
					check(
						state().turn == b.turn and state().cards == b.cards and r.rows()[b.turn].pick == -1,
						"word changed puzzle"
					)
					send("choose", c.correct)
				elif b.turn == 3 and r.stage in ["test", "recall", "practice"]:
					send("unsure")
				elif b.turn == 4 and r.stage in ["test", "recall"]:
					send("choose", (c.correct + 1) % 3)
				elif b.turn == 0:
					send("propose", c.correct)
					check(state().task == "verify", "unconfirmed")
					send("verify", 1)
				else:
					send("choose", c.correct)
			"basis":
				check(not apply(pack("choose", 0)) and not apply(pack("advance", 0)), "advanced without reason")
				check(not b.has("cards"), "choice still actionable")
				check(not apply(pack("proof", 18)), "accepted invalid proof code")
				if b.turn == 0:
					var stems := ["island_count_again", "island_hear", "island_hear", "island_wind_again"]
					var answer := JSON.stringify(r.rows())
					send("repair", 1)
					var held := state()
					check(held.caption == stems[b.subject], "wrong restatement for this island or review")
					check(held.task == "basis" and held.turn == b.turn and held.lesson == b.lesson, "lost turn")
					check(answer == JSON.stringify(r.rows()), "a hearing error changed evidence or marked help")
				if b.turn == 1 and r.stage in ["test", "recall"]:
					check(ask("word_reason") and r.rows()[b.turn].help and not r.hinted, "lost word help")
					check(state().task == "basis" and r.rows()[b.turn].basis == -1, "word became evidence")
				var wrong: int = [0, 17, 17, 13 + (c.wind + 1) % 3][c.skill]
				send("proof", wrong if b.turn == 2 and r.stage != "practice" else c.proof)
			"reflect":
				check(not apply(pack("choose", 0)) and not apply(pack("experiment", 3)), "vote in reflection")
				var evidence := JSON.stringify([r.totals(), r.rows(), c.rows, c.books])
				check(ask("word_experiment") and a.radio.study.lab.action == -1, "definition ran the experiment")
				send("propose", 1)
				check(state().task == "verify" and a.radio.study.lab.action == -1, "unconfirmed change")
				send("verify", 0)
				for value in [0, 1, 2]:
					send("experiment", value)
					var changed := state()
					check(changed.experiment == (value if value != 2 else -1), "trial command")
					check(b.lesson == changed.lesson and b.turn == changed.turn, "lab advanced lesson")
					if n == 5 and value != 2:
						tick(1.25)
						await snap_once(StarChart.UNITS[r.skill()] + "-lab-" + str(value))
				check(evidence == JSON.stringify([r.totals(), r.rows(), c.rows, c.books]), "trial scored")
				send("advance")
			"dock":
				var marks := r.totals()
				var report: Dictionary = b.findings
				check(
					report.seats.size() == count and report.sequence == cycle and report.review == (unit < 0),
					"study record"
				)
				if count == 1:
					check(marks.direct == 1 and marks.supported == 0 and marks.review == 0, "first pass")
				else:
					check(
						marks.direct == count - 4 and marks.supported == 3 and marks.review == 1,
						"mark split " + str(marks)
					)
					var idx := 9 if r.recap_only else 3
					check(report.seats[1][idx + 2] == 1 and report.seats[2][idx + 1] == 0, "missed help or reason")
					check(report.wordHelp[1][3 if r.recap_only else 1] == 1 + cycle % 2, "word-only vs both")
					check(report.wordHelp[0].max() == 0, "word credited to another seat")
					check(report.seats[3][idx] == 2 and report.seats[3][idx + 1] == 2, "abstention")
					check(report.seats[4][idx] == 0 and report.seats[4][6] == 1, "lost original answer")
				check(a.survey.leg == (0 if r.recap_only else 3), "number of actual voyages")
				if not r.recap_only:
					check(
						a.survey.route == StarChart.UNITS[(unit + 1) % 4], "choice for final crossing not honored"
					)
					traversed += 3
				classes += 1
				send("advance")
			_:
				check(false, "unknown island task " + str(b))
	check(steps < 300 and a.screen == "title" and not state().room and not a.radio.study.run, "stuck in room")
	check(a.slots.solo == null and a.slots.crew == null, "story saves affected")


func start() -> void:
	path = ProjectSettings.globalize_path("res://../build/school-" + str(root.size.x))
	DirAccess.make_dir_recursive_absolute(path)
	a = load("res://scenes/main.tscn").instantiate()
	draws = DisplayServer.get_name() != "headless"
	screenshot = "selected"
	a.testing = true
	a.test_slot = path.path_join("isolated-" + str(Time.get_ticks_usec()))
	root.add_child(a)
	u = a.hud
	u.testing = true
	a.radio.mentor.enabled = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	tick(.57)
	for count in [1, 5, 10]:
		for unit in 4:
			await run_course(unit, -1 if count == 1 else (unit + 3) % 4, unit + 1, count)
			if errors:
				break
			await run_course(-1, unit, unit + 8, count)
			if errors:
				break
		if errors:
			break
	if not errors:
		check(register_course(0, -1, 0, 2), "new start")
		send("detach")
		check(a.screen == "title" and not state().room and not a.radio.study.run, "could not leave")
	print(
		"PASS: " if not errors else "FAIL: ",
		checks,
		" study checks, ",
		classes,
		" lessons, ",
		traversed,
		" crossings, ",
		sent,
		" turns, ",
		errors,
		" errors, tiny ",
		tiny.keys().slice(0, 5)
	)
	await a.shutdown()
