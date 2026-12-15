extends RefCounted
## Only called in a structured island lesson. Everyone sees both arrivals.
## A different voice explains the pattern. Nothing here gives assessment credit.
const Inquiry := preload("res://core/inquiry.gd")
var active := false
var attempts := 0
var revealed := false
var witness := -1


func clear() -> void:
	active = false
	attempts = 0
	revealed = false
	witness = -1


func start(a) -> void:
	clear()
	var s: Inquiry = a.survey
	assert(s.phase == "receipt" and s.leg == 2 and not s.lesson_route.is_empty())
	active = true
	var helm = a.radio.helm
	# Leave the next explanation turn free for another pupil. The witness is
	# chosen on arrival, independently of the votes and actual outcome.
	var following: int = helm.round_no % s.crew
	witness = 0 if s.crew == 1 else (following + 1 + s.random_key % (s.crew - 1)) % s.crew
	helm.turn = witness
	a.radio.prompt = "watch_" + s.lesson_route
	ask(a, a.radio.prompt)


func ask(a, cue: String) -> void:
	a.radio.announce(a, cue)
	a.radio.helm.call_seat(a)


func help(a, action: String) -> bool:
	match action:
		"teacher":
			a.open("radio_teacher")
			a.radio.announce(a, "teacher")
			return true
		"repeat":
			ask(a, a.radio.prompt)
		"refocus":
			ask(a, "island_back")
		"choice", "decline":
			ask(a, "choice")
		"wind", "thin", "ice", "twins", "locked_test":
			ask(a, "island_later")
		"slow", "normal":
			a.survey.slow_sailing = action == "slow"
			ask(a, action)
		_:
			if action not in a.radio.HELP:
				return false
			assist(a)
	return true


func assist(a) -> void:
	revealed = true
	ask(a, "focus_" + a.survey.lesson_route)


func expected(s: Inquiry) -> int:
	var first: Array = s.samples[0]
	var second: Array = s.samples[1]
	match s.lesson_route:
		"wind":
			# Only one clue changes in this voyage.
			assert((first[0] == second[0]) != (first[1] == second[1]))
			return 0 if first[0] != second[0] else 1
		"twins":
			return int(first[2] != second[2])
		_:
			return s.deliveries[1].after.exact


func instruction(route: String) -> String:
	match route:
		"wind":
			return "Which clue changed? Say “wind” or “sky”."
		"twins":
			return "Were the results the same or different?"
		_:
			return "Count all the matching days we have now. Say how many."


func reply(a, op: String, value: int) -> bool:
	var s: Inquiry = a.survey
	if not active or not a.radio.explain.valid(a):
		return false
	var skip := op == "unsure" and value == 0
	if not skip and (op != "notice" or value < 0 or value > (1 if s.lesson_route in ["wind", "twins"] else 10)):
		return false
	a.radio.helm.spoken += 1
	a.radio.mentor.reset()
	var correct := not skip and value == expected(s)
	if not correct and attempts == 0 and not (revealed and skip):
		attempts += 1
		assist(a)
		return true
	active = false
	a.radio.explain.start(a)
	if not correct:
		# Work the case together instead of trapping a hesitant student.
		a.radio.explain.command(a, "example")
		a.radio.helm.call_seat(a)
	return true
