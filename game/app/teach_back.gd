extends RefCounted
## A short explanation opportunity, separate from first-try or transfer scores.
## Only a concept index crosses this boundary. Never store a learner's words.
const THEMES := ["twins", "wind", "ice", "thin", "transfer"]
const STEPS := {"miss": "twins", "sample": "thin", "transfer": "transfer"}
const CONCEPTS := [
	"counter", "pair", "new", "small", "chance", "uncertain", "promise", "need_help", "show", "other"
]
const RELEVANT := {
	"twins": ["counter", "chance"],
	"wind": ["pair"],
	"ice": ["new", "small"],
	"thin": ["small", "counter"],
	"transfer": ["chance", "counter"]
}
var theme := ""
var response := ""
var attempts := 0
var status := ""
var complete := false
var total := 0
var with_example := 0


func clear(all := false) -> void:
	theme = ""
	response = ""
	attempts = 0
	status = ""
	complete = false
	if all:
		total = 0
		with_example = 0


func active() -> bool:
	return not theme.is_empty()


func valid(a) -> bool:
	if not a.radio.helm.enabled or active():
		return false
	if a.radio.story.running(a):
		if a.screen != "play" or not a.voyage.pending or a.voyage.pending.retry:
			return false
		return a.voyage.step.id in STEPS
	return a.screen == "survey" and a.survey.phase == "receipt" and a.survey.leg == 2


func start(a) -> void:
	assert(valid(a))
	clear()
	theme = STEPS[a.voyage.step.id] if a.radio.story.running(a) else a.survey.route
	status = "ask"
	a.radio.helm.begin_turn(a)
	a.radio.mentor.reset()
	prompt(a, "reason_" + theme)
	a.radio.helm.call_seat(a)


func prompt(a, label: String) -> void:
	a.radio.prompt = label
	a.radio.announce(a, label)


func command(a, id: String) -> bool:
	var reply := id
	match id:
		"teacher":
			a.open("radio_teacher")
		"refocus":
			reply = "back_again" if a.radio.caption == "reason_back" else "reason_back"
		"repeat":
			reply = a.radio.prompt
		"hint", "why", "count", "compare", "slow", "normal", "cargo", "small_log", "choice", "okay", "ask", "probability", "uncertain":
			reply = "evidence_" + theme if complete else "nudge_" + theme
		"example":
			if not complete:
				status = "example"
				prompt(a, "evidence_" + theme)
				return true
			reply = "evidence_" + theme
		_:
			if id not in a.radio.HELP:
				reply = "locked_test"
	a.radio.announce(a, reply)
	return true


func guide() -> String:
	if complete:
		return "Say “ready” to go on. You can also ask for the example again."
	return "Tell Pixel one reason in your own words. You can ask for an example."


func settle(a, supported: bool) -> void:
	total += 1
	if supported:
		with_example += 1
	status = "together" if supported else "shared"
	complete = true
	# An unsupported claim invites a fresh contrast, unless a class member
	# has already chosen an experiment. Never change a record or a ballot.
	if supported and a.screen == "survey" and not a.survey.next_route:
		a.survey.request("wind" if theme == "twins" else "twins", false)
	prompt(a, "evidence_" + theme)
	if a.radio.voice:
		a.mixer.queue_line("voice_step")


func respond(a, op: String, value: int) -> bool:
	if complete and op == "advance" and value == 0:
		clear()
		a.radio.helm.spoken += 1
		if a.screen == "play":
			a.radio.story.next(a)
		elif a.survey.keep_going():
			a.radio.step(a)
		return true
	if complete or op != "evidence" or value < 0 or value >= CONCEPTS.size():
		return false
	response = CONCEPTS[value]
	a.radio.helm.spoken += 1
	a.radio.mentor.reset()
	if response in RELEVANT[theme]:
		settle(a, status == "example")
		return true
	if response == "show" and status != "example" and attempts == 0:
		status = "example"
		prompt(a, "evidence_" + theme)
		return true
	attempts += 1
	if attempts >= 2 or (response == "show" and status == "example"):
		settle(a, true)
	else:
		if status != "example":
			status = "hint"
		prompt(a, "nudge_" + theme)
	return true
