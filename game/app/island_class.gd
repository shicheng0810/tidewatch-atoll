extends RefCounted
## Connect a deliberately short course to the real three-delivery expedition.
## Course evidence has no route back to story saves, weather outcomes or oil.
const Lookout := preload("res://app/lookout.gd")
const Lesson := preload("res://core/lesson_run.gd")
const Chart := preload("res://core/star_chart.gd")
const Lab := preload("res://core/island_lab.gd")
var lab: Lab
var watch := Lookout.new()
var run: Lesson
var pending := ""


func clear() -> void:
	watch.clear()
	lab = null
	run = null
	pending = ""


func showing() -> bool:
	return run != null and run.stage != "water"


func begin(a, unit: int, previous: int, sequence: int, count: int) -> void:
	run = Lesson.new(unit, previous, sequence, count)
	a.radio.initial = Chart.UNITS[run.unit]
	pending = "island_return" if previous >= 0 else run.chart.cue("title")


func intercept(a) -> bool:
	if not run:
		return false
	if run.stage == "water" and a.survey.phase == "receipt" and a.survey.leg == 2:
		a.radio.weather(a)
		watch.start(a)
		return true
	if run.stage == "water" and a.survey.phase == "results":
		if run.begin_test():
			pending = "island_new"
	if not showing():
		return false
	prompt(a)
	return true


func state(a, data: Dictionary) -> Dictionary:
	if not run:
		return data
	data.island = run.unit
	data.lesson = run.stage
	if watch.active:
		data.available = a.radio.HELP
		data.subject = run.unit
		data.scope = "island"
		data.matches = 0
		data.storms = 0
		return data
	if not showing():
		return data
	data.phase = "lesson"
	data.scope = "island"
	data.available = a.radio.HELP
	data.route = Chart.UNITS[run.skill()]
	data.subject = run.skill()
	data.position = run.current
	data.size = run.order.size()
	data.matches = 0
	data.storms = 0
	data.wind = "calm"
	data.sky = "bright"
	if run.task == "reflect" and lab:
		data.experiment = lab.action
		data.trial = [lab.lit, lab.count, lab.extra, lab.previous, lab.previous_n]
	if run.task == "puzzle":
		# Codes in display order support both labels and option numbers.
		data.cards = run.chart.labels.duplicate()
	if run.stage == "summary":
		data.findings = run.report()
	return data


func line() -> String:
	match run.task:
		"puzzle":
			return run.chart.cue("ask")
		"basis":
			return run.chart.cue("why")
		"dock":
			return run.chart.cue("finish")
		_:
			return run.chart.cue("goal" if run.stage == "launch" else "model")


func prompt(a, seat_only := false) -> void:
	lab = Lab.new(run.chart, run.cycle) if run.task == "reflect" else null
	var r = a.radio
	r.mentor.reset()
	r.helm.check.clear()
	r.helm.turn = run.turn
	r.helm.prompting = ""
	r.prompt = line()
	var lead := pending
	pending = ""
	if run.task == "dock":
		lead = "island_follow" if run.totals().review else "island_finish"
		a.mixer.play("home", .65)
	if seat_only and run.seats > 1 and not lead:
		# Keep the visible question while handing off, without the same long
		# introduction before each person. "Repeat" still replays it on request.
		r.revision += 1
		r.caption = r.prompt
		a.mixer.speak("")
	elif lead:
		r.announce(a, lead)
		if r.voice:
			a.mixer.queue_line(r.prompt)
	else:
		r.announce(a, r.prompt)
	if run.task in ["puzzle", "basis"]:
		if r.voice and run.stage == "warm" and run.current == 0 and run.seats > 1:
			a.mixer.queue_line("island_peers")
		r.helm.call_seat(a)
	elif r.voice and run.task == "reflect":
		a.mixer.queue_line("island_lab" if run.stage == "launch" else "island_open")
	a.hud.queue_redraw()


func instruction() -> String:
	match run.task:
		"puzzle":
			return "Say your choice or its number. You may say “I’m not sure”."
		"basis":
			return Chart.WHY[run.skill()]
		"dock":
			return "Tell someone the idea in your own words. Say “return to port”."
		_:
			var next := "sail" if run.stage == "launch" else "go on"
			return "Say 1, 2 or 3 to experiment, or “ready” to %s." % next


func reminder(second: bool) -> String:
	if run.task == "reflect":
		return "voice_step" if second else "island_open"
	if run.task == "dock":
		return "voice_harbour"
	# A neutral reminder contains no solution and does not count as assistance.
	return "island_help" if second else "island_wait" if run.task == "puzzle" else "island_reason"


func reply(a, action: String) -> bool:
	if action == "teacher":
		a.open("radio_teacher")
		a.radio.announce(a, "teacher")
		return true
	var cue: String
	match action:
		"repeat":
			cue = line()
		"refocus":
			cue = "island_back" if a.radio.caption != "island_back" else "back_again"
		"choice", "decline":
			cue = "choice"
		"ask":
			cue = "island_open" if lab else reminder(false)
		"twins", "thin", "ice", "wind", "locked_test":
			cue = "island_later"
		"slow", "normal":
			a.survey.slow_sailing = action == "slow"
			cue = action
		_:
			if action not in a.radio.HELP:
				return false
			var analogy := action in ["example", "analogy", "coin", "like_game"]
			if run.task in ["puzzle", "basis"]:
				var another: bool = analogy or (run.hinted and a.radio.caption == run.chart.cue("hint"))
				run.support()
				cue = run.chart.cue("example" if another else "hint")
			elif lab and action == "hint":
				cue = "island_open"
			else:
				cue = run.chart.cue("example" if analogy else "model")
	a.radio.announce(a, cue)
	a.hud.queue_redraw()
	return true


func respond(a, op: String, value: int) -> bool:
	if run.task == "dock":
		if op != "advance" or value != 0:
			return false
		a.radio.leave(a)
		return true
	if run.task == "reflect" and op == "experiment":
		if not lab or not lab.change(value):
			return false
		var cue := run.chart.cue("one" if value == 0 else "two") if value != 2 else "island_original"
		a.radio.helm.spoken += 1
		a.radio.mentor.reset()
		a.radio.announce(a, cue)
		a.mixer.play("pick", .52)
		return true
	var old := run.stage
	var previous_turn := run.turn
	if not run.answer(op, value):
		return false
	a.radio.helm.spoken += 1
	if run.stage == "water":
		lab = null
		if not a.survey.teach(Chart.UNITS[run.unit]):
			return false
		a.radio.step(a)
		return true
	if op == "rethink":
		pending = "island_change"
	elif run.stage != old:
		match run.stage:
			"warm":
				pending = run.chart.cue("title")
			"practice":
				pending = "island_retry"
			"coach":
				pending = "island_new_hint"
				for row in run.first():
					if row.pick == Lesson.MATCH and row.basis == Lesson.MISS:
						pending = "island_basis_again"
						break
			"launch":
				pending = run.chart.cue("model")
	elif run.turn != previous_turn:
		a.mixer.station(previous_turn)
		if op == "unsure":
			pending = "island_skip"
	prompt(a, run.stage == old and run.turn != previous_turn)
	return true
