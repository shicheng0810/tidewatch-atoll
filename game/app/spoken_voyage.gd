extends RefCounted
## Optional pacing and a separate checkpoint for the full classroom voyage.
## Every answer goes through the same Voyage/Channel validators as button play.
const Saves := preload("res://app/saves.gd")
const Voyage := preload("res://core/voyage.gd")
const Channel := preload("res://core/channel.gd")
const HOLD := .45
var archive: Saves
var failed := {}
var lesson := 0
var held_row := -1
var waiting := ""
var suspended := {}
var intro := false


func clear() -> void:
	archive = null
	lesson = 0
	held_row = -1
	waiting = ""
	suspended.clear()
	intro = false


func running(a) -> bool:
	return archive != null and a.radio.helm.enabled and a.screen in ["play", "race", "finish"]


func launch(a, people: int) -> void:
	clear()
	lesson = people
	archive = Saves.new(a.saves.base.path_join("classroom/%02d" % people))
	var old: Voyage = failed.get(lesson) if failed.has(lesson) else archive.game(a.slot)
	if archive.unreadable.has(a.slot) and not old:
		a.tip("The classroom save needs attention. The original has been kept.", 7.)
		archive = null
		a.radio.helm.close()
		a.to_title()
		a.tip("Classroom save unreadable. Use another crew size or the short voyage.", 7.)
		return
	intro = old != null and not old.finished and old.crew == people
	a.voyage = old if intro else Voyage.new(people)
	a.radio.mentor.enabled = true
	a.radio.helm.round_no = a.voyage.events.size()
	a.checkpoint()
	a.show_step()


func save(a) -> void:
	if archive.save_game(a.slot, a.voyage):
		failed.erase(lesson)
		a.error_state = ""
	else:
		failed[lesson] = a.voyage
		a.error_state = "Classroom save unavailable. Keep this window open."


func suspend(a) -> void:
	if running(a):
		var h = a.radio.helm
		suspended = {"turn": h.turn, "leader": h.leader, "round": h.round_no, "reply": a.radio.prompt}


func restore(a) -> bool:
	if not running(a) or not suspended:
		return false
	var h = a.radio.helm
	h.turn = suspended.turn
	h.leader = suspended.leader
	h.round_no = suspended.round
	a.radio.prompt = suspended.reply
	suspended.clear()
	a.radio.announce(a, "lesson_more")
	h.call_seat(a)
	return true


func start_step(a) -> void:
	if not running(a):
		return
	waiting = ""
	held_row = -1
	var h = a.radio.helm
	h.begin_turn(a)
	if intro:
		intro = false
		a.radio.announce(a, "voice_rejoin")
	if a.screen == "finish":
		if a.radio.voice:
			a.mixer.queue_line("voice_harbour")
		return
	var cue: bool = a.voyage.events.is_empty() or a.voyage.events.size() == 1
	if a.voyage.step.kind == "cargo" and not a.voyage.pending and a.voyage.step.day == 0:
		cue = true
	h.call_seat(a, cue)


func job(a) -> String:
	if a.screen == "race":
		return waiting if waiting else "moving"
	if a.screen == "finish":
		return "home"
	if a.seats.all_chosen and a.requires_vote():
		return "lock"
	if a.voyage.pending:
		return "next"
	return {"choice": "choice", "cargo": "freight", "count": "tally"}.get(a.voyage.step.kind, "next")


func expose(a, data: Dictionary) -> Dictionary:
	var v: Voyage = a.voyage
	var h = a.radio.helm
	data.step = v.step.id
	data.index = v.cursor
	data.feedback = not v.pending.is_empty()
	data.resumed = v.events.size()
	match data.task:
		"freight":
			data.loads = v.legal_loads()
		"choice":
			data.options = v.options_for(h.turn)
		"tally":
			data.limit = v.options_for(h.turn) - 1
		"collect", "lane", "leap":
			data.row = a.channel.index
			data.style = a.channel.style
	return data


func instruction(a) -> String:
	match job(a):
		"lock":
			return "voice_lock"
		"tally":
			return "voice_count"
		"freight":
			return "voice_crates"
		"choice":
			return "voice_new"
		"home":
			return "voice_harbour"
		"lane":
			return "voice_lane"
		"leap":
			return "voice_action"
		"collect":
			return "voice_decide" if a.channel.style == "signal" else "voice_collect"
	return "voice_step"


func answer(a, task: String, op: String, value: int) -> bool:
	if op == "advance" and value == 0 and task in ["home", "next", "lock"]:
		a.radio.helm.spoken += 1
		if task == "home":
			a.to_title()
		else:
			next(a)
		return true
	if op != "choose" or task not in ["tally", "choice", "freight", "lane", "leap", "collect"]:
		return false
	if a.screen == "race":
		return cross(a, task, value)
	var h = a.radio.helm
	var who: int = h.turn
	if a.seats.values[who] != -1 or not a.requires_vote() or value < 0 or value >= a.voyage.options_for(who):
		return false
	a.select(who, value)
	if a.seats.values[who] != value:
		return false
	h.accept(a)
	if not a.seats.all_chosen:
		h.rotate(a)
	elif a.seats.devices.size() > 1 and a.settings.manual_confirm:
		h.say(a, "voice_lock")
	else:
		next(a)
	return true


func next(a) -> void:
	var audit: bool = not a.voyage.pending and a.voyage.step.kind == "audit" and a.audit_count < 100
	a.advance()
	if audit:
		a.radio.announce(a, "lesson_audit")
	elif a.screen == "race":
		a.radio.revision += 1
		a.radio.mentor.reset()


func watch_bow(a) -> bool:
	# Hold the simulation at a valid input window. Transition once per row,
	# then let the unmodified resolver decide hit, miss, penalty and score.
	if not running(a) or a.begin_time > 0.:
		return false
	var c: Channel = a.channel
	if c.done() or c.resolved:
		return false
	if c.index != held_row and c.phase >= HOLD:
		held_row = c.index
		waiting = "lane" if c.manual() else "collect"
		a.seats.clear_answers()
		a.radio.mentor.reset()
		a.radio.helm.begin_turn(a)
		a.radio.prompt = instruction(a)
		if held_row == 0:
			a.radio.announce(a, a.radio.prompt)
		else:
			a.radio.caption = a.radio.prompt
			a.radio.revision += 1
			a.mixer.speak("")
		a.radio.helm.call_seat(a)
	return not waiting.is_empty()


func cross(a, task: String, value: int) -> bool:
	var c: Channel = a.channel
	var h = a.radio.helm
	if held_row != c.index or not c.active() or value < 0 or value > 2:
		return false
	if task == "lane" and c.manual():
		c.steer(value)
		h.accept(a)
		if c.elevated():
			waiting = "leap"
			a.radio.prompt = instruction(a)
			h.say(a, a.radio.prompt)
			return true
	elif task == "leap" and c.jump_window() and value <= 1:
		if value == 1 and not c.tap(0):
			return false
		h.accept(a)
	elif task == "collect" and not c.manual() and value <= 1:
		if a.seats.values[h.turn] != -1 or (value == 1 and not c.tap(h.turn)):
			return false
		a.seats.choose(h.turn, value)
		a.mixer.station(h.turn)
		h.accept(a)
		if not a.seats.all_chosen:
			h.rotate(a)
			return true
	else:
		return false
	waiting = ""
	a.mixer.speak("")
	a.hud.queue_redraw()
	return true


func describe(a) -> String:
	var order := job(a)
	match order:
		"tally":
			return "Count your matching days. Say your total, including zero."
		"freight":
			var loads: Array = a.voyage.legal_loads()
			return "How many crates? Say a number from %d to %d." % [loads.front(), loads.back()]
		"choice":
			return "Say what you think, or tell Pixel the number of your choice."
		"lock":
			return "Everyone has a choice. Say “ready” to lock them in."
		"home":
			return "Say “return to port” to finish the voyage."
	return crossing_guide(a, order)


func crossing_guide(a, order: String) -> String:
	match order:
		"moving":
			return "Watch the water. The boat will wait while you decide."
		"lane":
			return "Say top, middle or bottom. Choose a lane before the boat moves."
		"leap":
			return "Stay low or jump? Say what you want the boat to do."
		"collect":
			if a.channel.style == "signal":
				return "Say “signal” or “pass”. Compare the storm and clear counts."
			return "Say “take it” or “pass”. Watch which object is inside the ring."
	if a.voyage.step.kind == "leg" and not a.voyage.pending:
		return "Say “ready” to set sail. The boat will wait for each decision."
	if a.voyage.step.kind == "audit" and a.audit_count < 100:
		return "Watch what happens on new days. Say “ready” to show all 100."
	return "Think it over with your crew. Say “ready” when you want to continue."


func respond(a, action: String) -> bool:
	if action not in a.radio.HELP:
		return false
	var reply := action
	if action in ["hint", "repeat", "why", "count", "compare", "cargo", "choice"]:
		reply = instruction(a)
	if action == "refocus":
		reply = "lesson_shore"
	if action == "teacher":
		a.open("radio_teacher")
	a.radio.announce(a, reply)
	return true
