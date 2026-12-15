extends RefCounted
## A second reading with a vocabulary hint can only suggest a move. Ask the
## learner to confirm the specific choice before it reaches the controls.
const INDEX := ["voice_confirm_one", "voice_confirm_two", "voice_confirm_three"]
const Inquiry := preload("res://core/inquiry.gd")
const DESTINATIONS := ["Try the same clues", "Change the wind", "Sail into ice", "Try two days"]
var route := ""
var value := -1
var kind := ""
var label := ""
var line := ""


func clear() -> void:
	route = ""
	value = -1
	kind = ""
	label = ""
	line = ""


func choices(a, task: String) -> Array:
	match task:
		"puzzle":
			return a.radio.study.run.chart.titles()
		"reflect":
			return a.radio.study.Lab.OPTIONS[a.radio.study.run.skill()]
		"observe":
			return look_around(a)
		"pick":
			return a.survey.options()
		"flag":
			return ["Left buoy", "Middle buoy", "Right buoy"]
	return story_choices(a, task)


func story_choices(a, task: String) -> Array:
	match task:
		"choice":
			return a.voyage.step.options
		"tally":
			var days: Array = []
			for i in a.voyage.options_for(a.radio.helm.turn):
				days.append("%d day" % i if i == 1 else "%d days" % i)
			return days
		"freight":
			var list: Array = []
			for count in a.voyage.legal_loads():
				list.append("1 crate" if count == 1 else "%d crates" % count)
			return list
		"lane":
			return ["Top", "Middle", "Bottom"]
		"leap":
			return ["Stay low", "Jump"]
		"collect":
			return ["Pass", "Signal" if a.channel.style == "signal" else "Take it"]
	return []


func look_around(a) -> Array:
	match a.survey.lesson_route:
		"wind":
			return ["The wind changed", "The sky changed"]
		"twins":
			return ["Same weather", "Different weather"]
		_:
			var counts: Array = []
			for n in 11:
				counts.append("%d day" % n if n == 1 else "%d days" % n)
			return counts


func suggest(a, task: String, pick: int) -> bool:
	if pick < 0 or pick >= Inquiry.ROUTES.size() or task not in ["pick", "flag", "continue"]:
		return false
	if a.screen != "survey" or a.field != a.radio or a.radio.study.showing() or a.radio.explain.active():
		return false
	var destination: String = Inquiry.ROUTES[pick]
	var assigned: bool = a.seats.values.count(-1) != a.survey.crew
	if destination not in a.radio.available(a.survey, assigned):
		return false
	route = destination
	kind = task
	label = DESTINATIONS[pick]
	value = pick
	line = "voice_confirm"
	a.radio.announce(a, line)
	return true


func propose(a, task: String, pick: int) -> bool:
	var items := choices(a, task)
	if pick < 0 or pick >= items.size():
		return false
	kind = task
	label = items[pick]
	value = pick
	line = INDEX[value] if task in ["pick", "choice", "puzzle", "reflect"] and value < 3 else "voice_confirm"
	a.radio.announce(a, line)
	return true


func resolve(a, op: String, choice: int) -> bool:
	if op != "verify" or choice not in [0, 1]:
		return false
	var old_kind := kind
	var old_value := value
	var destination := route
	clear()
	var h = a.radio.helm
	if choice == 0:
		h.say(a, "voice_retry")
		return true
	if h.job(a) != old_kind:
		return false
	if destination:
		return a.radio.route_packet(a, {"action": destination})
	var action: String = {"observe": "notice", "reflect": "experiment"}.get(old_kind, "choose")
	return h.submit(a, action, old_value, old_kind)


func instruction() -> String:
	return "Did you mean “%s”? Say “yes” or “no”." % label
