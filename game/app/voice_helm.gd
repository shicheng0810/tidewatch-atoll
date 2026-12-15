extends RefCounted
## Per-turn authority for one shared microphone. Teachers start the room locally.
## This interface accepts bounded controls, never model text, audio or code.
const Clarification := preload("res://app/clarify.gd")
const Seats := preload("res://app/stations.gd")
const Inquiry := preload("res://core/inquiry.gd")
const SEATS := ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
const REPAIR := [
	"voice_conflict", "voice_retry", "voice_need_clue", "voice_nomatch", "voice_check", "voice_together"
]
var check := Clarification.new()
var enabled := false
var leader := 0
var turn := 0
var round_no := 0
var on_hold := false
var prompting := ""
var spoken := 0


func close() -> void:
	check.clear()
	enabled = false
	on_hold = false
	turn = 0
	leader = 0
	round_no = 0
	spoken = 0
	prompting = ""


func launch(a, people: int, full := false, course: Dictionary = {}) -> bool:
	if people < 1 or people > 10 or a.screen != "title" or a.panel or enabled:
		return false
	close()
	enabled = true
	a.slot = "solo" if people == 1 else "crew"
	a.seats.reset()
	a.seats.devices.assign(Seats.DEFAULT_KEYS.slice(0, people))
	a.seats.confirmed.resize(people)
	a.seats.confirmed.fill(true)
	a.seats.clear_answers()
	a.radio.voice = true
	if course:
		a.radio.study.begin(a, int(course.unit), int(course.previous), int(course.sequence), people)
	if full:
		a.radio.story.launch(a, people)
	else:
		a.radio.start(a)
	return enabled


func begin_turn(a) -> void:
	check.clear()
	if not enabled:
		return
	# The first voice rotates. A single shared microphone cannot verify identity.
	leader = round_no % a.seats.devices.size()
	turn = leader
	round_no += 1
	prompting = ""


func job(a) -> String:
	if not enabled or a.panel:
		return "off"
	if on_hold:
		return "resume"
	if check.value >= 0:
		return "verify"
	if a.radio.study.watch.active:
		return "observe"
	if a.radio.study.showing():
		return a.radio.study.run.task
	if a.radio.explain.active():
		return "revisit" if a.radio.explain.complete else "explain"
	if a.radio.story.running(a):
		return a.radio.story.job(a)
	return expedition_job(a)


func expedition_job(a) -> String:
	if a.screen != "survey" or a.field != a.radio:
		return "off"
	var s: Inquiry = a.survey
	if s.phase == "sail" and s.chosen >= 0:
		return "moving"
	if a.seats.all_chosen and s.crew > 1:
		return "lock"
	if s.phase == "sail":
		return "flag"
	if s.phase in ["miss", "coach", "receipt"]:
		return "continue"
	return "pick"


func instruction(a) -> String:
	if a.radio.study.showing():
		return a.radio.study.line()
	if a.radio.story.running(a):
		return a.radio.story.instruction(a)
	var task := job(a)
	if task == "lock":
		return "voice_lock"
	if task == "flag":
		return "voice_steer"
	if task == "continue":
		return "voice_continue" if a.survey.phase == "receipt" else "voice_ready"
	if a.survey.phase == "results":
		return "voice_side" if a.radio.home_seats else "voice_done"
	if a.survey.phase == "load":
		return "voice_pack"
	return "voice_explain"


func call_seat(a, guide := false) -> void:
	if not enabled or not a.radio.voice or job(a) in ["off", "moving", "resume"]:
		return
	if guide:
		a.mixer.queue_line(instruction(a))
	if a.seats.devices.size() > 1:
		a.mixer.queue_line("seat_" + SEATS[turn])


func say(a, line: String) -> void:
	prompting = line
	a.radio.announce(a, line)
	call_seat(a)


func expose(a, data: Dictionary) -> Dictionary:
	data.page = a.screen
	data.launch = a.screen == "title" and not a.panel
	data.gain = 0. if a.settings.mute else a.settings.sound / 10.
	data.room = enabled
	data.speaking = a.mixer.speech.playing or not a.mixer.queue.is_empty()
	data.ready = a.hud.block <= .0
	if not enabled:
		return data
	var task := job(a)
	data.task = task
	data.turn = turn
	data.people = a.seats.devices.size()
	if task == "off":
		return data
	if task == "verify":
		data.proposal = check.label
		data.available = a.radio.HELP
	if a.radio.study.run:
		a.radio.study.state(a, data)
		if a.radio.study.showing():
			return data
	if a.radio.explain.active():
		data.theme = a.radio.explain.theme
		data.stage = a.radio.explain.status
		data.available = a.radio.HELP
		if a.radio.story.running(a):
			data.step = a.voyage.step.id
			data.index = a.voyage.cursor
		return data
	if a.radio.story.running(a):
		return a.radio.story.expose(a, data)
	var s: Inquiry = a.survey
	data.options = s.options().size()
	if task == "flag":
		data.flags = s.buoys
	if task == "continue" and s.phase == "receipt":
		data.observed = s.samples[-1][2]
	return data


func underway(a) -> void:
	# A short crossing cannot fit a whole line. Let the chime land without
	# starting a question that the arrival would interrupt halfway through.
	var s: Inquiry = a.survey
	var distance := .0
	var start := s.pilot.pos
	for point in s.pilot.waypoints:
		distance += start.distance_to(point)
		start = point
	if distance > 18.:
		a.radio.announce(a, "voice_moving")
	else:
		a.radio.caption = "voice_moving"
		a.radio.revision += 1
		a.mixer.speak("")


func valid(action, value: int, low: int, high: int) -> bool:
	return action is float and action == float(value) and value >= low and value <= high


func handle(a, packet: Dictionary) -> bool:
	if not packet.get("revision") is float or packet.revision != float(a.radio.revision):
		return false
	if not packet.get("op") is String or not packet.get("value") is float:
		return false
	var op: String = packet.op
	var value := int(packet.value)
	if op == "island":
		return launch_island(a, packet, value)
	if op in ["begin", "story"]:
		if packet.size() != 3 or not valid(packet.value, value, 1, 10):
			return false
		return launch(a, value, op == "story")
	if packet.size() != 4 or not packet.get("turn") is float or packet.turn != float(turn):
		return false
	if not enabled or not valid(packet.value, value, 0, 30):
		return false
	if (
		op not in ["choose", "repair", "evidence", "propose", "verify", "proof", "notice", "experiment", "suggest"]
		and value != 0
	):
		return false
	return dispatch(a, op, value)


func launch_island(a, packet: Dictionary, value: int) -> bool:
	if packet.size() != 6 or not valid(packet.value, value, 1, 10):
		return false
	for key in ["unit", "previous", "sequence"]:
		if not packet.get(key) is float:
			return false
		if not valid(
			packet[key], int(packet[key]), 0 if key == "sequence" else -1, 999999 if key == "sequence" else 3
		):
			return false
	if packet.unit < 0 and packet.previous < 0:
		return false
	return launch(a, value, false, packet)


func dispatch(a, op: String, value: int) -> bool:
	var task := job(a)
	if op == "detach":
		if a.radio.study.showing():
			a.radio.leave(a)
			return true
		a.radio.study.clear()
		a.radio.explain.clear()
		close()
		a.radio.revision += 1
		a.mixer.speak("")
		a.hud.queue_redraw()
		return true
	if task in ["off", "moving"] or a.hud.block > .0:
		return false
	if op == "pause" and not on_hold:
		on_hold = true
		check.clear()
		say(a, "voice_pause")
		return true
	if on_hold:
		if op != "resume":
			return false
		on_hold = false
		say(a, a.radio.prompt)
		return true
	if op == "repair" and value < REPAIR.size():
		var retry_line: String = REPAIR[value]
		if value == 1 and task == "freight":
			retry_line = "voice_crates_again"
		elif value == 1 and task == "collect":
			retry_line = instruction(a)
		elif value == 1 and (a.radio.study.showing() or a.radio.study.watch.active):
			retry_line = "island_hear"
			if task == "basis" and a.radio.study.showing():
				# Use the question being reviewed, which can belong to another
				# island. The sentence starter must never include its answer.
				match a.radio.study.run.skill():
					0:
						retry_line = "island_count_again"
					3:
						retry_line = "island_wind_again"
		say(a, retry_line)
		return true
	return submit(a, op, value, task)


func submit(a, op: String, value: int, task: String) -> bool:
	if op == "experiment" and task != "reflect":
		return false
	if task == "verify":
		return check.resolve(a, op, value)
	if op in ["suggest", "propose"]:
		return check.suggest(a, task, value) if op == "suggest" else check.propose(a, task, value)
	if a.radio.study.watch.active:
		return a.radio.study.watch.reply(a, op, value)
	if a.radio.study.showing():
		return a.radio.study.respond(a, op, value)
	if a.radio.explain.active():
		return a.radio.explain.respond(a, op, value)
	if op == "advance" and task in ["next", "continue"] and a.radio.explain.valid(a):
		a.radio.explain.start(a)
		spoken += 1
		return true
	if a.radio.story.running(a):
		return a.radio.story.answer(a, task, op, value)
	return expedition(a, op, value, task)


func expedition(a, op: String, value: int, task: String) -> bool:
	if op == "advance" and task in ["continue", "lock"]:
		var s: Inquiry = a.survey
		if task == "continue":
			if not s.keep_going():
				return false
			a.field.step(a)
		else:
			a.field.advance(a)
		spoken += 1
		return true
	if op != "choose" or task not in ["pick", "flag"]:
		return false
	return choose(a, value, task)


func choose(a, value: int, task: String) -> bool:
	var s: Inquiry = a.survey
	if value < 0 or value >= (3 if task == "flag" else s.options().size()):
		return false
	var seats: Seats = a.seats
	if turn < 0 or turn >= s.crew or seats.values[turn] != -1:
		return false
	accept(a)
	a.field.select(a, turn, value)
	if task == "flag" and s.crew == 1:
		underway(a)
		return true
	if seats.all_chosen:
		if s.crew == 1 or not a.settings.manual_confirm:
			a.field.advance(a)
		else:
			say(a, "voice_lock")
	else:
		rotate(a)
	a.hud.queue_redraw()
	return true


func accept(a) -> void:
	spoken += 1
	a.radio.revision += 1
	prompting = ""
	a.radio.mentor.idle = .0


func rotate(a) -> void:
	a.radio.mentor.reset()
	var count: int = a.seats.devices.size()
	for offset in count:
		turn = (turn + 1) % count
		if a.seats.values[turn] == -1:
			break
	a.mixer.speak("")
	call_seat(a)
	a.hud.queue_redraw()
