extends "res://app/fieldwork.gd"
## Shares the expedition controls and vessel. No access to cloud credentials.
const School := preload("res://app/island_class.gd")
const VoiceHelm := preload("res://app/voice_helm.gd")
const Explain := preload("res://app/teach_back.gd")
const SpokenVoyage := preload("res://app/spoken_voyage.gd")
const Mentor := preload("res://app/mentor.gd")
const Inquiry := preload("res://core/inquiry.gd")
const HELP := [
	"hint",
	"why",
	"repeat",
	"cargo",
	"example",
	"okay",
	"uncertain",
	"choice",
	"ask",
	"slow",
	"normal",
	"refocus",
	"teacher",
	"analogy",
	"learning",
	"probability",
	"small_log",
	"count",
	"locked_test",
	"decline",
	"compare",
	"coin",
	"like_game"
]
var current_mixer
var clips: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/radio.json"))
var explain := Explain.new()
var story := SpokenVoyage.new()
var mentor := Mentor.new()
var helm := VoiceHelm.new()
var sync_time := .0
var voice := false
var prompt := ""
var caption := ""
var revision := 0
var home_seats: Seats
var saved_animation := .0
var saved_fx := .0
var initial := ""
var bridge
var invitation := false
var study := School.new()
var last_message := ""


func setup() -> void:
	if OS.has_feature("web"):
		# The plain Web export intentionally has no classroom script. Looking
		# up an absent interface directly logs an engine error on every launch.
		var browser = JavaScriptBridge.get_interface("window")
		bridge = browser.TidewatchRadio if browser != null else null
		voice = bridge != null
		invitation = voice
		mentor.enabled = voice


func join_voyage(a, destination := "") -> void:
	if a.screen != "play" or a.panel != "pause" or a.voyage.challenge or explain.active():
		return
	story.suspend(a)
	home_seats = a.seats
	home_seats.release_all()
	saved_animation = a.animation
	saved_fx = a.fx_time
	a.seats = Seats.new()
	a.seats.devices.assign(home_seats.devices)
	a.seats.confirmed.assign(home_seats.confirmed)
	a.seats.clear_answers()
	var area: int = a.voyage.step.area
	initial = "ice" if area == 4 else "wind" if a.voyage.step.kind == "count" else ""
	if destination in Inquiry.ROUTES:
		initial = destination
	start(a)


func leave(a) -> void:
	study.clear()
	explain.clear()
	a.mixer.speak("")
	a.field = a.expeditions
	a.survey = null
	revision += 1
	if home_seats:
		var active: Seats = a.seats
		a.seats = home_seats
		# Keep any new physical button mappings after a disconnect.
		a.seats.devices.assign(active.devices)
		a.seats.confirmed.assign(active.confirmed)
		a.seats.release_all()
		home_seats = null
		a.change("play", .45)
		a.animation = saved_animation
		a.fx_time = saved_fx
		a._weather()
		mentor.reset()
		prompt = mentor.lesson(a.voyage)
		caption = prompt
		if not story.restore(a):
			a.open("pause")
	else:
		a.to_title()


func start(a) -> void:
	if a.slot == "solo":
		a.seats.solo()
	a.field = self
	a.survey = Inquiry.new(a.seats.devices.size(), randi_range(1, 2000000000), initial)
	initial = ""
	a.sea.expedition(a.survey)
	step(a)


func vote(s: Survey) -> bool:
	return (
		s.phase in ["claim", "review", "transfer", "load", "results"]
		or (s.phase == "sail" and s.chosen == -1 and s.crew > 1)
	)


func step(a) -> void:
	mentor.reset()
	helm.begin_turn(a)
	var s: Inquiry = a.survey
	a.change("survey", .3)
	a.seats.clear_answers()
	a.seats.release_all()
	stick = Vector2.ZERO
	if study.intercept(a):
		return
	if s.phase == "sail":
		a.mixer.play("depart", .52)
	elif s.phase == "receipt":
		a.mixer.play("coin" if s.last_change > 0 else "splash", .68)
	elif s.phase == "miss":
		a.mixer.play("flag")
	elif s.phase == "results":
		a.mixer.play("home", .72)
	elif not voice:
		a.mixer.play("pixel", .47)
	weather(a)
	prompt = line(s)
	var split: bool = (
		s.phase == "load" and s.leg == 0 and not s.opening.is_empty() and s.opening.count(s.opening[0]) != s.crew
	)
	announce(a, "lesson_split" if split and not mentor.quiet else prompt)
	if study.run and s.crew > 1 and s.phase == "sail" and s.leg == 0 and s.misses == 0 and voice:
		a.mixer.queue_line("watch_crew")
	helm.call_seat(a, helm.round_no == 1 or (s.leg == 0 and s.phase == "sail") or s.phase == "results")


func weather(a) -> void:
	var s: Inquiry = a.survey
	var cold := s.route == "ice"
	a.sea.cold = 1. if cold else .0
	a.sea.mist_target = .31 if cold else .0
	a.sea.rain_target = .0
	var cargo := []
	for loadout: int in s.goods:
		cargo.append(loadout + 1)
	a.sea.freight(cargo)
	if s.phase == "receipt":
		a.sea.rain_target = .95 if s.samples[-1][2] == "storm" else .0


func line(s: Inquiry) -> String:
	match s.phase:
		"load":
			if s.leg == 2:
				return "choose_load"
			return s.route if not s.leg else "again_" + s.route
		"miss":
			return "miss_wind" if s.near_miss[0] != s.goal[0] else "miss_sky"
		"sail":
			return "sail_crew" if s.crew > 1 else "sail"
		"receipt":
			var result: String = s.samples[-1][2]
			if s.leg == 3:
				return "last_" + result
			return "counter" if s.leg == 2 and s.route == "twins" else result
		"transfer", "review", "coach":
			return s.phase + "_" + s.route
	return s.phase


func spoken_caption() -> String:
	if bridge != null and bridge.streaming:
		var words: String = bridge.words
		if not words.is_empty() and words.length() <= 155:
			return words
	if is_instance_valid(current_mixer) and current_mixer.speech.playing:
		var audible: String = current_mixer.playing_cue
		if (
			audible.begins_with("island_")
			or audible == "watch_crew"
			or caption.begins_with("word_")
			or caption.begins_with("example_")
		):
			return clips.get(audible, "")
	return clips.get(caption, "")


func announce(a, id: String, slower := false) -> void:
	assert(clips.has(id))
	revision += 1
	current_mixer = a.mixer
	mentor.speaking(id)
	caption = id
	var streaming: bool = bridge != null and bridge.useLive(revision, id)
	a.mixer.speak(id if voice and not streaming else "", slower)
	a.hud.queue_redraw()


func toggle(a) -> void:
	voice = not voice
	revision += 1
	a.mixer.speak(("" if a.panel else caption) if voice else "")
	a.hud.queue_redraw()


func available(s: Inquiry, assigned: bool) -> Array:
	var list := HELP.duplicate()
	if not s.lesson_route and (s.phase == "claim" or (s.phase == "load" and s.leg == 0 and not assigned)):
		list.append_array(Inquiry.ROUTES)
	elif (
		(s.phase == "transfer" and not assigned)
		or s.leg <= 1
		or (s.leg == 2 and s.phase in ["receipt", "review", "coach"])
	):
		for port in Inquiry.ROUTES:
			if port != s.route:
				list.append(port)
	return list


func command(a, name_key: String) -> bool:
	if name_key == "slow_repeat":
		return _repeat_slowly(a)
	if helm.check.value >= 0 and not a.panel:
		if name_key == "repeat":
			announce(a, helm.check.line)
			return true
		helm.check.clear()
	if study.watch.active and not a.panel:
		return study.watch.help(a, name_key)
	if study.showing() and not a.panel:
		return study.reply(a, name_key)
	if explain.active() and not a.panel:
		return explain.command(a, name_key)
	if mentor.campaign(a) and not a.panel:
		return lesson_command(a, name_key)
	if helm.on_hold and name_key != "teacher":
		return false
	if a.panel or a.screen != "survey" or a.field != self:
		return false
	return field_command(a, name_key)


func field_command(a, name_key: String) -> bool:
	var s: Inquiry = a.survey
	var assigned: bool = a.seats.values.count(-1) != s.crew
	if name_key in Inquiry.ROUTES:
		if not s.request(name_key, assigned):
			announce(a, "locked")
			return false
		weather(a)
		prompt = line(s)
		var queued := s.next_route == name_key and s.route != name_key
		announce(a, ("queued_" if queued else "transfer_" if s.phase == "transfer" else "") + name_key)
		return true
	if name_key not in HELP:
		return false
	var reply := name_key
	match name_key:
		"teacher":
			a.open("radio_teacher")
			announce(a, "teacher")
			return true
		"refocus":
			reply = "back_again" if caption == "back_" + s.phase else "back_" + s.phase
		"hint":
			s.hints = true
			if s.phase != "sail":
				reply = "cargo" if s.phase == "load" else "example" if s.phase == "claim" else "coach_" + s.route
		"why":
			reply = "why_" + ("twins" if s.phase == "claim" else s.route)
		"repeat":
			reply = prompt
		"slow", "normal":
			s.slow_sailing = name_key == "slow"
	announce(a, reply)
	return true


func advance(a) -> void:
	if a.hud.block > 0. or a.panel or study.showing():
		return
	var s: Inquiry = a.survey
	var st: Seats = a.seats
	if s.phase == "sail":
		if s.chosen < 0 and s.crew > 1:
			super(a)
			if s.chosen >= 0:
				if helm.enabled:
					helm.underway(a)
				else:
					announce(a, "moving")
		return
	if (s.crew > 1 or vote(s)) and not st.all_chosen:
		a.tip("Choose first." if s.crew == 1 else "Everyone gets a vote.")
		return
	if s.phase == "results":
		if st.values.count(1) * 2 > s.crew:
			leave(a)
		else:
			start(a)
		return
	var progressed := s.respond(st.values) if vote(s) else s.keep_going()
	if progressed:
		step(a)


func key(a, code: int, joy: int, accept: bool) -> bool:
	var s: Inquiry = a.survey
	if code == KEY_F2:
		a.open("radio_tools")
		return true
	if s.crew == 1 and s.phase != "sail":
		if code >= KEY_1 and code <= KEY_3 and vote(s):
			select(a, 0, code - KEY_1)
			return true
		if accept and not a.hud.nav:
			advance(a)
			return true
	return super(a, code, joy, accept)


func snapshot(a) -> Dictionary:
	if story.running(a) and a.screen in ["race", "finish"] and not a.panel:
		var info := mentor.snapshot(a)
		info.available = HELP
		return info
	if mentor.campaign(a) and not a.panel:
		return mentor.snapshot(a)
	if a.field != self or a.screen != "survey" or a.panel:
		return {"active": false, "revision": revision}
	var s: Inquiry = a.survey
	var assigned: bool = a.seats.values.count(-1) != s.crew
	var visible: Dictionary = s.model.forecast("gusty", "dark") if s.phase == "claim" else s.forecast
	return {
		"active": true,
		"revision": revision,
		"phase": s.phase,
		"route": s.route,
		"leg": s.leg,
		"voice": voice and not a.settings.mute and a.settings.sound > 0,
		"scope": "linked" if home_seats else "independent",
		"prompt": prompt,
		"caption": caption,
		"available": available(s, assigned),
		"wind": visible.wind,
		"sky": visible.sky,
		"matches": visible.exact,
		"storms": visible.storms if visible.exact else 0,
		"needs_help": s.misses > 0 or s.review_tries > 1,
		"queued": s.next_route,
		"assigned": assigned,
	}


func sync(a, dt: float) -> void:
	if not bridge:
		return
	sync_time -= dt
	if sync_time > 0.:
		return
	sync_time = .04
	a.mixer.streamed_voice = bool(bridge.streaming)
	if bridge.away() and not a.panel and a.screen in ["play", "race", "survey", "lab"]:
		a.seats.release_all()
		a.input.reset()
		a.hud.pointer_down = ""
		a.open("pause")
	var state := JSON.stringify(helm.expose(a, snapshot(a)))
	if state != last_message:
		bridge.publish(state)
		last_message = state
	if not a.panel or helm.enabled:
		var envelope: String = bridge.take()
		if envelope:
			receive(a, envelope)


func receive(a, envelope: String) -> bool:
	if envelope.length() > 160:
		return false
	var packet = JSON.parse_string(envelope)
	if packet is Dictionary and packet.has("op"):
		return helm.handle(a, packet)
	if a.panel or not (mentor.active(a) or story.running(a)):
		return false
	if not packet is Dictionary or packet.size() != 2 or not packet.get("revision") is float:
		return false
	if packet.revision != float(revision) or not packet.get("action") is String:
		return false
	if helm.enabled and helm.on_hold and packet.action not in ["stop", "teacher", "voice"]:
		return false
	return handle_packet(a, packet)


func handle_packet(a, packet: Dictionary) -> bool:
	if packet.action == "fallback" and voice:
		a.mixer.speak(caption)
		return true
	if packet.action == "stop":
		a.mixer.speak("")
		return true
	if packet.action == "voice":
		toggle(a)
		return true
	# A word question is never a replacement for the current decision. Keep
	# a pending readback, the first attempt, and the seat that asked.
	var cue: String = packet.action
	var word := cue.begins_with("word_") or cue.begins_with("example_")
	if cue == "slow_repeat":
		return _repeat_slowly(a)
	if word or cue in ["guide_ask", "guide_speak", "guide_english", "guide_word"]:
		if not clips.has(cue) or (helm.enabled and helm.job(a) in ["moving", "off", "resume"]):
			return false
		if word and study.showing():
			study.run.support(true)
		announce(a, cue)
		# Bring the listener back to the actual question before reopening
		# the microphone. The example itself does not ask for a response.
		if word and voice:
			var question: String = helm.check.line if helm.check.value >= 0 else prompt
			if clips.has(question):
				a.mixer.queue_line(question)
		return true
	if helm.check.value >= 0:
		if packet.action == "repeat":
			announce(a, helm.check.line)
			return true
		if packet.action not in HELP:
			return false
		helm.check.clear()
	return route_packet(a, packet)


func _repeat_slowly(a) -> bool:
	if helm.enabled and helm.job(a) in ["moving", "off", "resume"]:
		return false
	var task: String = helm.check.line if helm.check.value >= 0 else prompt
	if not clips.has(task):
		return false
	if caption.begins_with("word_") or caption.begins_with("example_"):
		announce(a, caption, true)
		if voice:
			a.mixer.queue_line(task)
	else:
		announce(a, task, true)
	return true


func route_packet(a, packet: Dictionary) -> bool:
	if study.watch.active:
		return study.watch.help(a, packet.action)
	if study.showing():
		return study.reply(a, packet.action)
	if explain.active() and packet.action in HELP:
		return explain.command(a, packet.action)
	if story.running(a) and a.screen in ["race", "finish"]:
		return story.respond(a, packet.action)
	if mentor.campaign(a):
		return lesson_command(a, packet.action)
	var s: Inquiry = a.survey
	if packet.action not in available(s, a.seats.values.count(-1) != s.crew):
		return false
	return command(a, packet.action)


func reset_title(a) -> void:
	study.clear()
	story.clear()
	explain.clear(true)
	helm.close()
	mentor.enabled = bridge != null
	mentor.quiet = false
	mentor.slow = false
	mentor.reset()
	mentor.last_spoken = ""
	initial = ""
	revision += 1
	a.mixer.speak("")


func lesson_actions() -> Array:
	return HELP + Inquiry.ROUTES


func lesson_command(a, id: String) -> bool:
	if id not in lesson_actions():
		return false
	if id in Inquiry.ROUTES:
		# Pause and retain the actual pending decision. Never advance on behalf of the class.
		a.open("pause")
		join_voyage(a, id)
		announce(a, "lesson_route")
		return true
	var reply := id
	match id:
		"refocus":
			reply = "back_again" if caption == "lesson_shore" else "lesson_shore"
		"teacher":
			a.open("radio_teacher")
		"repeat":
			reply = prompt
		"hint":
			reply = mentor.hint(a)
		"why":
			reply = "lesson_after" if a.voyage.pending else "learning" if a.voyage.step.area < 2 else mentor.hint(a)
		"slow", "normal":
			mentor.slow = id == "slow"
		"cargo":
			reply = "lesson_cost"
		"count":
			reply = "lesson_tally" if a.voyage.step.kind == "count" else "count"
	announce(a, reply)
	return true
