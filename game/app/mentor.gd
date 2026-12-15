extends RefCounted
## One teaching turn per decision, with a small number of contextual prompts
## after genuine inactivity. No answer, deadline or vote can come from here.
const Voyage := preload("res://core/voyage.gd")
const OPENERS := {
	"boast": "lesson_start",
	"mission": "lesson_mission",
	"rescue": "lesson_rescue",
	"marrow": "lesson_log",
	"match": "lesson_match",
	"storms": "lesson_storms",
	"read": "lesson_read",
	"signal": "lesson_signal",
	"oil": "lesson_oil",
	"miss": "lesson_miss",
	"bet100": "lesson_bet",
	"audit": "lesson_audit",
	"sample": "lesson_sample",
	"frost": "lesson_frost",
	"frost_net": "lesson_collect",
	"refit": "lesson_refit",
	"front": "lesson_duel",
	"breakers": "lesson_duel",
	"home": "lesson_home",
	"transfer": "lesson_transfer",
	"finish": "lesson_end"
}
var enabled := false
var quiet := false
var idle := .0
var attempts := 0
var age := .0
var last_spoken := ""
var last_nudge := ""
var slow := false


func campaign(a) -> bool:
	return enabled and a.screen == "play" and a.voyage != null and not a.voyage.challenge


func active(a) -> bool:
	return campaign(a) or (a.screen == "survey" and a.field == a.radio)


func reset() -> void:
	idle = 0.
	age = 0.
	attempts = 0
	last_nudge = ""


func speaking(id: String) -> void:
	last_spoken = id
	idle = 0.
	age = 0.


func observe(input: InputEvent) -> void:
	if input is InputEventMouseMotion:
		return
	if input is InputEventJoypadMotion:
		if absf(input.axis_value) > .25:
			idle = 0.
	elif input.is_pressed():
		idle = 0.


func enter(a) -> void:
	reset()
	if not campaign(a):
		if enabled and a.screen == "finish" and not a.voyage.challenge:
			a.radio.prompt = "lesson_end"
			a.radio.announce(a, "lesson_end")
		return
	var v: Voyage = a.voyage
	var line := lesson(v)
	a.radio.prompt = line
	# Repeated deliveries need space to play. Keep the caption, skip narrating
	# each return to a familiar control. An explicit question is always heard.
	var repeat: bool = v.step.kind == "cargo" and v.step.day not in [0, 2, 5, 6, 11]
	if quiet or repeat or (line == last_spoken and line != "lesson_retry"):
		a.radio.caption = line
		a.radio.revision += 1
		a.mixer.speak("")
		return
	a.radio.announce(a, line)


func lesson(v: Voyage) -> String:
	var s := v.step
	if v.pending:
		return feedback(v)
	if s.kind == "cargo":
		if s.stream == "s5":
			return "lesson_fog"
		if s.stream == "g4":
			return "lesson_duel"
		return "lesson_stake" if s.day == 0 else "lesson_change"
	if v.attempts() > 0 and s.kind == "count":
		return "lesson_map"
	return OPENERS.get(s.id, "lesson_lock")


func feedback(v: Voyage) -> String:
	var s := v.step
	var p := v.pending
	if s.kind == "count" and p.retry:
		return "lesson_tally"
	if s.kind == "choice" and p.values.size() > 1 and p.values.count(p.values[0]) != p.values.size():
		return "lesson_split"
	if p.retry:
		return "lesson_retry"
	if s.kind == "cargo":
		return "lesson_compare"
	if s.kind == "leg":
		return "lesson_catch" if s.id == "rescue" else "lesson_review"
	if s.id == "boast":
		return "lesson_after"
	if v.attempts() > 1:
		return "lesson_growth"
	return "lesson_win"


func hint(a) -> String:
	var v: Voyage = a.voyage
	if v.pending:
		return "lesson_retry" if v.pending.retry else "lesson_after"
	if v.step.kind == "count":
		return "lesson_map"
	if v.step.kind == "cargo":
		return "lesson_cost"
	if v.step.kind == "leg":
		return lesson(v)
	if v.step.id in ["sample", "bet100"]:
		return "small_log" if v.step.id == "sample" else "probability"
	if v.step.kind in ["choice", "audit"]:
		return "lesson_test"
	return "lesson_ask"


func cue(a) -> String:
	if a.radio.helm.check.value >= 0:
		return a.radio.helm.check.line
	if a.radio.study.watch.active:
		return "watch_wait" if not attempts else "island_help"
	if a.radio.study.showing():
		return a.radio.study.reminder(attempts > 0)
	if a.radio.explain.active():
		if a.radio.explain.complete:
			return "reason_exit"
		return "nudge_" + a.radio.explain.theme if attempts == 0 else "reason_ask"
	if campaign(a):
		return hint(a) if attempts == 0 else "lesson_ask"
	if a.radio.story.running(a):
		return a.radio.story.instruction(a) if attempts == 0 else "voice_early"
	return field_cue(a)


func field_cue(a) -> String:
	var s = a.survey
	match s.phase:
		"sail":
			if attempts > 0 or s.misses:
				s.hints = true
				return "hint"
			return "lesson_navigate"
		"load":
			return "cargo" if attempts == 0 else "lesson_cost"
		"receipt", "results":
			return "lesson_after"
		"review", "coach", "transfer":
			return "why_" + s.route
		"claim":
			return "example" if not attempts else "lesson_test"
	return "lesson_ask"


func poll(a, dt: float) -> void:
	var crossing: bool = a.radio.story.running(a) and a.screen in ["race", "finish"]
	if (not active(a) and not crossing) or a.panel or quiet or dt <= .0 or a.radio.helm.on_hold:
		return
	if (crossing and a.radio.story.job(a) == "moving") or a.hud.block > .0:
		idle = .0
		return
	age += minf(.25, dt)
	if attempts >= 2:
		return
	if a.mixer.speech.playing or a.mixer.queue or a.seats.held_count() > 0:
		idle = .0
		return
	if (
		a.screen == "survey"
		and a.field == a.radio
		and a.survey.phase == "sail"
		and (a.survey.chosen >= 0 or a.survey.pilot.moving > .12)
	):
		idle = .0
		return
	if a.radio.bridge and a.radio.bridge.busy:
		idle = .0
		return
	idle += minf(.25, dt)
	if idle < (19. if attempts == 0 else 34.):
		return
	# Do not prompt people to change a complete manual ballot.
	if not crossing and a.seats.all_chosen and not a.radio.explain.active():
		return
	var partial: bool = (
		not crossing
		and not a.radio.explain.active()
		and a.seats.values.count(-1) < a.seats.devices.size()
		and a.seats.values.has(-1)
	)
	var line := "lesson_hold" if partial and not attempts else cue(a)
	attempts += 1
	idle = .0
	if line != last_nudge:
		last_nudge = line
		a.radio.announce(a, line)


func snapshot(a) -> Dictionary:
	var v: Voyage = a.voyage
	var s := v.step
	var phase := "receipt" if v.pending else "load" if s.kind == "cargo" else "lesson"
	var route := "ice" if s.area == 4 else "thin" if s.id == "sample" else "wind" if s.kind == "count" else "twins"
	var data := {
		"active": true,
		"revision": a.radio.revision,
		"phase": phase,
		"route": route,
		"scope": "voyage",
		"voice": a.radio.voice and not a.settings.mute and a.settings.sound > 0,
		"prompt": a.radio.prompt,
		"caption": a.radio.caption,
		"available": a.radio.lesson_actions(),
		"leg": 0,
		"matches": 0,
		"storms": 0,
		"wind": "gusty",
		"sky": "dark",
		"queued": "",
		"assigned": a.seats.values.count(-1) != v.crew,
		"needs_help": v.attempts() > 0
	}
	# No future weather or unearned answer is ever included.
	return data
