extends Node
## Sole owner of screen lifecycle, settled checkpoints and audio/world cues.
const Sea := preload("res://world/sea.gd")
const Spray := preload("res://ui/spray.gd")
const Hud := preload("res://ui/hud.gd")
const Seats := preload("res://app/stations.gd")
const Saves := preload("res://app/saves.gd")
const Voyage := preload("res://core/voyage.gd")
const Survey := preload("res://core/survey.gd")
const RadioWatch := preload("res://app/radio_watch.gd")
const Fieldwork := preload("res://app/fieldwork.gd")
const CargoLab := preload("res://core/cargo_lab.gd")
const Laboratory := preload("res://app/laboratory.gd")
const Channel := preload("res://core/channel.gd")
const Collection := preload("res://core/collection.gd")
const Mixer := preload("res://audio/mixer.gd")
const Controls := preload("res://app/controls.gd")

var lab: CargoLab
var laboratory := Laboratory.new()
var survey: Survey
var expeditions := Fieldwork.new()
var radio := RadioWatch.new()
var field: Fieldwork = expeditions
var paint_choice := 0
var discovery := false
var sea := Sea.new()
var hud := Hud.new()
var seats := Seats.new()
var mixer := Mixer.new()
var input := Controls.new()
var saves: Saves
var settings: Dictionary
var slots := {}
var slot := ""
var voyage: Voyage
var channel: Channel
var screen := "title"
var panel := ""
var panel_stack: Array[String] = []
var pairing := ""
var old_seats: Seats
var notice := ""
var notice_time := .0
var animation := .0
var audit_count := 0
var hints := false
var marks: Array = []
var result_fx := ""
var fx_time := .0
var last_active := false
var begin_time := .0
var record_broken := false
var confirm_hold := .0
var testing := false
var park_mouse := false
var pointer_parked := false
var test_slot := ""
var error_state := ""
var not_written := {}


func _ready() -> void:
	saves = Saves.new(test_slot if test_slot else "user://voyages")
	settings = saves.options()
	for key: String in Saves.VOYAGES:
		slots[key] = saves.game(key)
	# Backfill completed voyages and a previous arcade best without rewriting any saves.
	for saved in slots.values():
		if saved and saved.finished:
			Collection.add(settings, Collection.VOYAGE)
	if settings.best > 0:
		Collection.add(settings, Collection.RUN)
	add_child(sea)
	sea.paint_boats(settings.paint)
	add_child(mixer)
	radio.setup()
	var layer := CanvasLayer.new()
	add_child(layer)
	var spray := Spray.new()
	spray.sea = sea
	spray.host = self
	layer.add_child(spray)
	layer.add_child(hud)
	hud.host = self
	hud.picked.connect(action)
	hud.hovered.connect(func(): mixer.play("tick", .42))
	_apply_options()
	if not testing and not OS.has_feature("web"):
		get_window().min_size = Vector2i(800, 450)
		if settings.fullscreen:
			get_window().mode = Window.MODE_FULLSCREEN
	Input.joy_connection_changed.connect(_controller_change)
	get_tree().auto_accept_quit = false
	to_title()
	if saves.recovered:
		tip("Recovered the previous checkpoint.", 6.)
	if saves.fault:
		tip(saves.fault, 8.)


# Opt-in for button-only local sessions. This never alters OS preferences,
# requests global keyboard access or persists between visits to the title.
func _pointer(allow := true) -> void:
	var want := allow and park_mouse and in_crew() and not panel and screen in ["play", "race", "survey", "lab"]
	if want == pointer_parked:
		return
	pointer_parked = want
	hud.pointer_down = ""
	hud.mouse_id = ""
	input.reset()
	if not testing and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if want else Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	_pointer(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_node_ready():
			# A classroom control can take focus inside the same browser page.
			# The studio reports real window departures separately in RadioWatch.sync.
			if radio.bridge:
				return
			_pointer(false)
			seats.release_all()
			input.reset()
			hud.pointer_down = ""
			if screen in ["play", "race", "survey", "lab"] and panel.is_empty() and not testing:
				open("pause")
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		if not OS.has_feature("web"):
			if not_written and not retry_saves():
				open("quit")
			else:
				shutdown()


func _controller_change(_device: int, connected: bool) -> void:
	if connected:
		return
	seats.release_all()
	input.reset()
	if screen in ["play", "race", "survey", "pair", "lab"]:
		if not panel and screen != "pair":
			open("pause")
		if screen == "pair":
			confirm_hold = 0.
			seats.pairing_phase = 0
			seats.confirmed.fill(false)
			seats.clear_answers()
		tip("Controller disconnected. Check the buttons before resuming.", 5.)


func _input(event: InputEvent) -> void:
	if is_node_ready():
		radio.mentor.observe(event)
		input.handle(self, event)


func _apply_options() -> void:
	sea.reduced = not settings.motion
	hud.reduced = sea.reduced
	hud.muted = settings.mute
	mixer.options(settings)
	sea.sun.shadow_enabled = settings.high
	get_viewport().msaa_3d = Viewport.MSAA_4X if settings.high else Viewport.MSAA_DISABLED
	if channel:
		channel.slow = settings.slow
	hud.queue_redraw()


func option(key: String, delta := 0) -> void:
	if key in ["music", "sound"]:
		settings[key] = clampi(settings[key] + delta, 0, 10)
		settings.mute = false
	elif key == "fullscreen":
		var mode := get_window().mode
		settings[key] = mode not in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
		if not testing:
			get_window().mode = Window.MODE_FULLSCREEN if settings[key] else Window.MODE_WINDOWED
	else:
		settings[key] = not settings[key]
	_apply_options()
	if not saves.save_options(settings):
		tip(saves.fault, 6.)


func tip(message: String, life := 2.6) -> void:
	notice = message
	notice_time = life
	hud.queue_redraw()


func change(page: String, delay := .16) -> void:
	screen = page
	panel_stack.clear()
	panel = ""
	sea.frozen = false
	mixer.quiet = false
	notice = ""
	notice_time = .0
	animation = .0
	confirm_hold = .0
	hud.change_screen(delay)
	_pointer()


func open(name_key: String) -> void:
	if not name_key or name_key == panel:
		return
	if panel:
		panel_stack.append(panel)
	panel = name_key
	if radio.mentor.active(self) or radio.story.running(self) or (screen == "finish" and radio.mentor.enabled):
		radio.revision += 1
		mixer.speak("")
	field.stick = Vector2.ZERO
	notice = ""
	seats.settle = 0.
	confirm_hold = .0
	sea.frozen = screen != "title"
	mixer.quiet = sea.frozen
	hud.change_screen(.12)
	_pointer()


func back() -> void:
	if panel:
		panel = panel_stack.pop_back() if panel_stack else ""
		if survey:
			seats.release_all()
		sea.frozen = not panel.is_empty() and screen != "title"
		mixer.quiet = sea.frozen
		notice = ""
		seats.settle = 0.
		confirm_hold = .0
		hud.change_screen(.19)
		_pointer()
	elif screen == "yard":
		to_title()
	elif screen == "pair":
		if pairing == "lab":
			seats = old_seats
			old_seats = null
			laboratory.leave(self)
		elif pairing == "repair":
			seats = old_seats
			seats.release_all()
			old_seats = null
			change("lab" if lab else "survey" if survey else "play" if channel == null else "race")
			open("pause")
		else:
			to_title()
	elif screen in ["play", "race", "survey", "lab"]:
		open("pause")
	elif screen == "finish":
		to_title()
	elif screen == "title" and not OS.has_feature("web"):
		open("quit")


func award(id: int) -> void:
	if Collection.add(settings, id):
		discovery = true
		if not saves.save_options(settings):
			tip(saves.fault, 6.)


func visit_yard() -> void:
	paint_choice = settings.paint
	discovery = false
	input.reset()
	sea.visit_yard()
	change("yard")
	mixer.play("open")


func choose_paint(id: int) -> void:
	if screen != "yard" or id < 0 or id >= Collection.TITLES.size():
		return
	paint_choice = id
	sea.paint_boats(id)
	hud.queue_redraw()


func apply_paint() -> void:
	if screen != "yard" or not Collection.owns(settings, paint_choice):
		return
	settings.paint = paint_choice
	var saved := saves.save_options(settings)
	to_title()
	mixer.play("right")
	if not saved:
		tip(saves.fault, 6.)


func to_title() -> void:
	input.reset()
	radio.reset_title(self)
	sea.paint_boats(settings.paint)
	park_mouse = false
	slot = ""
	lab = null
	survey = null
	channel = null
	voyage = null
	seats.reset()
	sea.stage(0, 1, .0, .0, .0, null, true)
	if radio.invitation:
		sea.enchant(true)
	mixer.target_intensity = .0
	hud.has_solo = slots.solo != null
	hud.has_crew = crew_count() > 0
	hud.is_web = OS.has_feature("web")
	old_seats = null
	error_state = ""
	change("title")


func in_crew() -> bool:
	return slot in Saves.CREWS


func crew_count() -> int:
	var count := 0
	for key in Saves.CREWS:
		count += int(slots[key] != null or saves.unreadable.has(key))
	return count


func choose_slot(which: String, from_shelf := false) -> void:
	if which not in Saves.VOYAGES:
		return
	if from_shelf:
		panel_stack.clear()
		panel = ""
	elif which == "crew" and (crew_count() > 1 or (not slots.crew and crew_count() > 0)):
		open("crews")
		return
	slot = which
	if slots[slot]:
		open("slot")
	elif saves.unreadable.has(slot):
		open("new")
	elif in_crew():
		begin_pair("fresh")
	else:
		start(false)


func begin_pair(mode: String) -> void:
	pairing = mode
	old_seats = seats
	input.reset()
	seats = Seats.new()
	change("pair")
	if mode == "repair":
		sea.frozen = true
		mixer.quiet = true


func bind_key(code: int) -> void:
	var event := seats.pair(code)
	match event:
		"reserved":
			tip("Choose a letter, Space or a gamepad button.")
		"unknown":
			tip("Use a button from the row. Choose Back to change it.")
		"full":
			tip("All ten seats are in use.")
		"captain":
			notice = ""
		"existing":
			tip("Already joined. Each player needs a different button.")
		_:
			mixer.station(seats.devices.find(code))
			notice = ""
			if seats.pairing_phase == 1 and not seats.confirmed.has(false):
				confirm_hold = .56
	hud.queue_redraw()


func pair_done() -> void:
	if seats.devices.size() < 2 or seats.confirmed.has(false):
		return
	var n := seats.devices.size()
	if pairing == "lab":
		old_seats = null
		laboratory.launch(self)
		return
	if pairing == "repair" and lab:
		if n != lab.crew:
			tip("Keep the same crew size. Choose Change buttons to try again.")
			seats.confirmed.fill(false)
			return
		old_seats = null
		seats.clear_answers()
		change("lab", .38)
		animation = lab.count / 8. + .28
		return
	if pairing == "radio":
		old_seats = null
		radio.start(self)
		return
	if pairing == "field":
		old_seats = null
		field.start(self)
		return
	if pairing == "repair" and survey:
		if n != survey.crew:
			tip("Keep the same crew size. Use Change buttons to try again.")
			seats.confirmed.fill(false)
			return
		old_seats = null
		seats.clear_answers()
		change("survey", .38)
		return
	if pairing == "repair":
		if n != voyage.crew:
			if not voyage.change_players(n):
				tip("Keep the current crew size during a storm run.")
				return
			channel = null
			checkpoint()
		old_seats = null
		seats.clear_answers()
		if channel:
			change("race", .38)
		else:
			show_step()
	else:
		start(pairing == "resume", pairing == "challenge")
	old_seats = null


func start(resume_game: bool, challenge := false) -> void:
	if slot == "solo":
		seats.solo()
	var n := seats.devices.size()
	if resume_game:
		voyage = slots[slot]
		if not voyage.finished:
			voyage.change_players(n)
	else:
		voyage = Voyage.new(n, challenge, randi_range(3, 2000000000) if challenge else 1)
	checkpoint()
	mixer.play("open")
	show_step()


func checkpoint() -> void:
	if voyage and not voyage.challenge:
		if radio.story.archive:
			radio.story.save(self)
			return
		slots[slot] = voyage
		if not saves.save_game(slot, voyage):
			not_written[slot] = true
			error_state = saves.fault
		else:
			not_written.erase(slot)
			error_state = ""


func retry_saves() -> bool:
	for key: String in not_written.keys():
		if saves.save_game(key, slots[key]):
			not_written.erase(key)
	error_state = "Could not save. Keep the game open and check the disk." if not_written.has(slot) else ""
	hud.queue_redraw()
	return not_written.is_empty()


func _weather() -> void:
	var v := voyage
	var s := v.step
	var rain := .17 if s.area == 5 else .0
	var mist := .0
	var night := .92 if s.area == 6 else .0
	if s.area == 4:
		mist = .22 if v.model.logbook.size() > 30 else .68
	if s.kind == "cargo":
		var f := v.day() if not v.pending else v.pending.f as Dictionary
		if f.fog:
			mist = .78
		if v.pending:
			rain = .95 if not f.hit and f.actual == "storm" else (.78 if f.actual == "storm" else .0)
	elif s.id == "boast" and v.pending:
		rain = 1.
	elif s.id == "mission":
		rain = .42
	elif s.kind == "leg" and s.area == 5:
		rain = .54
	if s.kind == "finish":
		night = .79
	mixer.target_intensity = 1. if s.area == 5 else .0
	sea.lantern_count = (
		v.lanterns
		if not v.challenge
		else 1 + int(v.signals >= v.possible * .5) + int(v.signals >= v.possible * .85)
	)
	sea.lamp_on = s.id == "boast" and not v.pending
	sea.stage(s.area, v.crew, rain, mist, night, channel, false, s.kind == "finish")
	if radio.story.running(self) or radio.story.archive:
		sea.enchant(false)
	if s.kind == "cargo" and s.stream == "g4":
		sea.contest(s.day, v.front_earned, v.rival_earned, v.crew, v.pending)
	elif sea.racing:
		sea.racing = false
	if s.kind == "cargo" and v.pending:
		sea.freight(v.pending.stakes)


func show_step() -> void:
	channel = null
	seats.clear_answers()
	audit_count = 0
	hints = false
	marks.clear()
	record_broken = false
	result_fx = ""
	var v := voyage
	var s := v.step
	hints = s.kind == "count" and not v.pending and v.attempts() >= 2
	change("finish" if v.finished else "play", .36)
	_weather()
	if v.finished:
		if v.challenge and v.crew == 1 and v.points > settings.best:
			record_broken = true
			settings.best = v.points
			if not saves.save_options(settings):
				tip(saves.fault)
		award(Collection.RUN if v.challenge else Collection.VOYAGE)
		mixer.play("home")
	elif v.pending:
		var miss: bool = v.pending.retry or (s.kind == "cargo" and v.pending.delta < 0)
		mixer.play("oops" if miss else "right", .78)
		if sea.rain_target > .6:
			mixer.play("thunder", .46)
	elif s.kind in ["choice", "talk"]:
		mixer.play(s.who, .54)
	elif s.kind == "audit":
		mixer.play("depart")
	radio.mentor.enter(self)
	radio.story.start_step(self)


func requires_vote() -> bool:
	return not voyage.pending and voyage.step.kind in ["choice", "count", "cargo"]


func select(i: int, value: int) -> void:
	if hud.block > 0 or not requires_vote() or i < 0 or i >= voyage.crew:
		return
	if value < 0 or value >= voyage.options_for(i):
		return
	seats.choose(i, value)
	mixer.station(i)
	notice = ""
	if voyage.step.kind == "cargo":
		var loads: Array = voyage.legal_loads()
		sea.freight(seats.values.map(func(val): return 0 if val < 0 else loads[val]))
	# Keep D-pad focus on a tile or +/- so repeated taps keep counting.
	# Other choices move to the confirmation button.
	if voyage.step.kind != "count" or not hud.nav:
		hud.focus_id = "commit" if voyage.crew == 1 else ""
	hud.queue_redraw()


func tap_seat(i: int) -> void:
	if hud.block > 0 or panel or i < 0 or i >= seats.devices.size():
		return
	if screen == "race":
		if begin_time > .0:
			return
		if channel.tap(i):
			mixer.station(i)
			if channel.manual():
				mixer.play("depart", .49, Mixer.transpose(6))
			seats.press_age[i] = 0.
			hud.queue_redraw()
		elif channel.elevated() and channel.raised_at < 0:
			tip("High ring! Jump when the halo turns gold.", .72)
		elif not channel.manual() and not channel.fired[i]:
			tip("Wait for the gold ring.", .58)
		return
	if screen != "play":
		return
	if requires_vote():
		if voyage.step.kind == "count" and voyage.crew == 1:
			action("count_more")
		else:
			select(i, (seats.values[i] + 1) % voyage.options_for(i))
		return
	if voyage.step.kind == "audit" and audit_count < 100:
		audit_count = 100
		hud.change_screen(.36)
		return
	if voyage.crew == 1:
		advance()
	else:
		seats.tap(i, 1)
		mixer.station(i)
		hud.queue_redraw()


func advance() -> void:
	if screen != "play" or panel:
		return
	if not voyage.pending and voyage.step.kind == "audit" and audit_count < 100:
		action("show_all")
		return
	if (requires_vote() or (voyage.crew > 1 and not radio.helm.enabled)) and not seats.all_chosen:
		tip("Choose first." if voyage.crew == 1 else "Everyone needs to press their own button.")
		return
	if not voyage.pending and voyage.step.kind == "leg":
		mixer.speak("")
		channel = Channel.new(voyage, settings.slow or (radio.mentor.campaign(self) and radio.mentor.slow))
		begin_time = 1.55
		change("race", .14)
		_weather()
		sea.boat.hop = .0
		seats.clear_answers()
		mixer.play("depart")
		last_active = false
		return
	var outcome: Array = seats.values.duplicate() if requires_vote() else []
	var evidence := {}
	if requires_vote() and voyage.step.kind == "count":
		evidence = {"tiles": marks.duplicate(), "hint": hints}
	if voyage.commit(outcome, evidence):
		checkpoint()
		show_step()
	else:
		tip("The crew record is full. Return to port.", 5.)


func _race(dt: float) -> void:
	if begin_time > 0.:
		begin_time = maxf(0., begin_time - dt)
		hud.queue_redraw()
		return
	if radio.story.watch_bow(self):
		hud.queue_redraw()
		return
	var event := channel.advance(dt)
	var now_active := channel.jump_window() if channel.manual() else channel.active()
	if now_active and not last_active:
		mixer.play("flag", .39)
	last_active = now_active
	if event == "done":
		var values := channel.result.duplicate()
		if voyage.commit(values):
			checkpoint()
			show_step()
		else:
			open("pause")
			tip("Could not record the leg.")
		return
	if event in ["hit", "partial", "miss", "rock"]:
		result_fx = event
		fx_time = .79
		mixer.play("coin" if event == "hit" else ("splash" if event == "rock" else "flag"), .78)
		if event == "rock":
			sea.boat.bump = 1.
	hud.queue_redraw()


func _process(dt: float) -> void:
	radio.sync(self, dt)
	mixer.wet = sea.storm
	if notice_time > 0:
		notice_time -= dt
		if notice_time <= 0.:
			notice = ""
			hud.queue_redraw()
	if panel:
		seats.tick(dt, false)
		if panel == "chord":
			hud.queue_redraw()
		return
	if radio.helm.on_hold:
		hud.queue_redraw()
		return
	radio.mentor.poll(self, dt)
	if radio.study.showing():
		if radio.study.lab:
			radio.study.lab.elapsed = minf(3., radio.study.lab.elapsed + dt)
		hud.queue_redraw()
		return
	animation += dt
	if screen == "title" and radio.invitation and not sea.reduced:
		hud.queue_redraw()
	fx_time = maxf(0., fx_time - dt)
	if screen == "lab":
		laboratory.update(self, dt)
		return
	if screen == "survey":
		field.update(self, dt)
		return
	var group := screen == "play" and voyage.crew > 1
	var waiting := group and requires_vote()
	seats.timeout = 2. if waiting else .47
	var can_auto: bool = group and not radio.helm.enabled and (not waiting or not settings.manual_confirm)
	if seats.tick(dt, can_auto) and hud.block <= 0.:
		advance()
		return
	if screen == "pair":
		if seats.captain_ready(dt):
			action("pair")
		if confirm_hold > 0.:
			confirm_hold -= dt
			if confirm_hold <= 0.:
				pair_done()
		hud.queue_redraw()
	elif screen == "race":
		_race(dt)
	elif screen == "play":
		if voyage.step.kind == "audit" and audit_count < 100:
			var n := mini(100, floori(maxf(.0, animation - .24) * 12.5))
			if n / 10 != audit_count / 10:
				mixer.play("tick", .58)
			audit_count = n
			if audit_count == 100:
				mixer.play("right")
				hud.change_screen(.35)
		if group or voyage.step.kind == "audit" or animation < .6 or voyage.pending or radio.mentor.campaign(self):
			hud.queue_redraw()
	elif screen == "finish" and (animation < 7. or radio.story.running(self)):
		hud.queue_redraw()


func action(id: String) -> void:
	if hud.block > 0. or not id:
		return
	if (
		radio.helm.enabled
		and not panel
		and (
			id in ["commit", "advance", "up", "down", "jump", "tap", "field_confirm", "field_more", "field_boost"]
			or id.begins_with("tile")
		)
	):
		return
	if not id.begins_with("select") and id not in ["advance", "commit", "tap", "jump"]:
		mixer.play("pick", .38)
	if id.begins_with("ask_") and panel in ["radio_tools", "teach"] and radio.mentor.active(self):
		back()
		radio.command(self, id.trim_prefix("ask_"))
		return
	match id:
		"other_games":
			if screen == "title" and radio.bridge:
				radio.invitation = not radio.invitation
				to_title()
		"yard":
			visit_yard()
		"paint0", "paint1", "paint2", "paint3", "paint4", "paint5":
			choose_paint(int(id.right(1)))
		"equip":
			apply_paint()
		"spin_left", "spin_right":
			sea.yard_rotation += PI * .25 * (1. if id == "spin_left" else -1.)
		"solo", "crew":
			choose_slot(id)
		"crews":
			open("crews")
		"chord":
			seats.begin_chord_test()
			open("chord")
		"berth1", "berth2", "berth3", "berth4":
			choose_slot(Saves.CREWS[int(id.right(1)) - 1], true)
		"cargo_lab":
			laboratory.launch(self)
		"lab0", "lab1", "lab2":
			laboratory.select(self, 0, int(id.right(1)))
		"lab_confirm":
			laboratory.advance(self)
		"lab_report":
			laboratory.leave(self)
		"lab_help":
			open("lab_help")
		"radio", "radio_tools", "radio_book", "teach":
			open(id)
		"teach_solo", "teach_crew":
			radio.mentor.enabled = true
			panel_stack.clear()
			panel = ""
			choose_slot("solo" if id == "teach_solo" else "crew")
		"teach_quiet":
			radio.mentor.quiet = not radio.mentor.quiet
			hud.queue_redraw()
		"radio_join":
			radio.join_voyage(self)
		"radio_voice":
			radio.toggle(self)
		"radio_repeat":
			radio.command(self, "repeat")
		"radio_solo":
			slot = "solo"
			radio.start(self)
		"radio_crew":
			slot = "crew"
			begin_pair("radio")
		"explore":
			open("expedition")
		"field_solo":
			slot = "solo"
			field.start(self)
		"field_crew":
			slot = "crew"
			begin_pair("field")
		"field0", "field1", "field2":
			field.select(self, 0, int(id.right(1)))
		"field_confirm":
			field.advance(self)
		"field_more":
			survey.start_sailing()
			field.step(self)
		"field_boost":
			field.tap(self, 0)
		"guide", "notebook", "trials":
			open(id)
		"run":
			open("storm")
		"run_solo":
			slot = "solo"
			start(false, true)
		"run_crew":
			slot = "crew"
			begin_pair("challenge")
		"quit", "settings", "credits", "pause", "help", "journal", "new", "leave", "report", "licenses":
			open(id)
		"exit":
			shutdown()
		"retry_save":
			if retry_saves():
				tip("All voyages saved on this device.")
			else:
				tip("Still unable to save. Check free space or permissions.", 5.)
		"back", "resume", "radio_close", "journal_done", "back_settings", "help_done", "chord_done", "lab_back", "yard_done", "trial_back":
			back()
		"home":
			if field == radio:
				radio.leave(self)
			else:
				to_title()
		"continue":
			if not_written.has(slot):
				error_state = "This voyage is in memory only. Retry saving before quitting."
			if slots[slot].finished:
				voyage = slots[slot]
				show_step()
			elif slot == "solo":
				start(true)
			else:
				begin_pair("resume")
		"fresh":
			if slot == "solo":
				start(false)
			else:
				begin_pair("fresh")
		"mute", "motion", "high", "slow", "fullscreen", "manual_confirm":
			option(id)
		"music+", "music-", "sound+", "sound-":
			option(id.left(-1), 1 if id.ends_with("+") else -1)
			mixer.play("pip", .63)
		"park_mouse":
			park_mouse = not park_mouse
			hud.queue_redraw()
		"repair":
			begin_pair("repair")
		"undo":
			confirm_hold = .0
			seats.roll_back()
			hud.change_screen()
		"pair":
			if seats.verify():
				hud.change_screen(.32)
				notice = ""
			else:
				tip("Two different buttons start a crew.")
		"hint":
			hints = not hints
			hud.queue_redraw()
		"show_all":
			audit_count = 100
			hud.change_screen(.27)
		"commit", "advance":
			advance()
		"tap", "jump":
			tap_seat(0)
		"up", "down":
			if channel and channel.manual():
				channel.steer(channel.selected + (-1 if id == "up" else 1))
		"count_more", "count_less":
			var n := voyage.options_for(0)
			marks.clear()
			var start_value := seats.values[0] if seats.values[0] >= 0 else 0
			select(0, clampi(start_value + (1 if id == "count_more" else -1), 0, n - 1))
		"reset_count":
			marks.clear()
			select(0, 0)
		"replay":
			if voyage.challenge:
				start(false, true)
			else:
				open("new")
		"select0", "select1", "select2", "select3":
			select(0, int(id.right(1)))
		_:
			if id.begins_with("tile"):
				var tile := int(id.trim_prefix("tile"))
				if tile in marks:
					marks.erase(tile)
				else:
					marks.append(tile)
				select(0, marks.size())
			else:
				assert(false, "unhandled command " + id)


func shutdown() -> void:
	_pointer(false)
	set_process_input(false)
	set_process(false)
	mixer.shutdown()
	# Give the audio backend one buffer to relinquish Ogg playback resources.
	await get_tree().create_timer(.48).timeout
	get_tree().quit()
