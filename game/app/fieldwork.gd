extends RefCounted
## The expedition is a short, self-contained experiment. It has no access to
## campaign slots and cannot change prior lesson answers or high scores.
const Survey := preload("res://core/survey.gd")
const Seats := preload("res://app/stations.gd")
const Collection := preload("res://core/collection.gd")
var stick := Vector2.ZERO
var journal := []


func start(a) -> void:
	if a.slot == "solo":
		a.seats.solo()
	journal.clear()
	a.survey = Survey.new(a.seats.devices.size(), randi_range(1, 2000000000))
	a.sea.expedition(a.survey)
	step(a)


func step(a) -> void:
	var s: Survey = a.survey
	a.change("survey", .32)
	a.seats.clear_answers()
	a.seats.release_all()
	stick = Vector2.ZERO
	a.sea.rain_target = .0
	a.sea.mist_target = .0
	if s.phase == "receipt":
		a.sea.rain_target = .88 if s.samples[-1][2] == "storm" else .0
		a.mixer.play("coin" if s.last_match else "flag")
	elif s.phase == "results":
		a.award(Collection.SURVEY)
		a.mixer.play("home")
	elif s.phase == "sail":
		a.mixer.play("depart", .58)
	elif s.phase == "predict":
		a.mixer.play("pixel")
	else:
		a.mixer.play("open")


func vote(s: Survey) -> bool:
	return s.phase in ["results", "predict"] or (s.phase == "sail" and s.chosen == -1 and s.crew > 1)


func select(a, i: int, value: int) -> void:
	var s: Survey = a.survey
	if i < 0 or i >= s.crew or value < 0 or value > 2 or a.hud.block > 0:
		return
	if s.phase == "sail" and s.crew == 1:
		if s.navigate([value]):
			a.mixer.play("flag", .69)
			a.hud.nav = false
		return
	if not vote(s) or (s.phase == "results" and value > 1):
		return
	a.seats.choose(i, value)
	a.mixer.station(i)
	if s.crew == 1:
		a.hud.focus_id = "field_confirm"
	a.hud.queue_redraw()


func tap(a, i: int) -> void:
	var s: Survey = a.survey
	if i < 0 or i >= s.crew or a.hud.block > 0 or a.panel:
		return
	if s.phase == "sail" and (s.chosen >= 0 or s.crew == 1):
		if s.boost(i):
			a.seats.press_age[i] = .0
			a.mixer.station(i)
	elif vote(s):
		select(a, i, (a.seats.values[i] + 1) % (2 if s.phase == "results" else 3))
	elif s.crew == 1:
		advance(a)
	else:
		a.seats.tap(i, 1)
		a.mixer.station(i)


func advance(a) -> void:
	var s: Survey = a.survey
	var st: Seats = a.seats
	if a.hud.block > 0. or a.panel:
		return
	if s.phase == "sail" and (s.chosen >= 0 or s.crew == 1):
		return
	if (vote(s) or s.crew > 1) and not st.all_chosen:
		a.tip("Choose first." if s.crew == 1 else "Every player needs to press.")
		return
	if s.phase == "sail":
		if s.navigate(st.values):
			st.clear_answers()
			a.mixer.play("depart")
			a.hud.change_screen(.16)
		return
	if s.phase == "predict":
		if not s.test(st.values):
			return
		journal.append([s.set_no + 1, s.forecast.exact, s.outcome.prior, s.outcome.after])
		if journal.size() > 5:
			journal.pop_front()
	elif s.phase == "results":
		if st.values.count(1) * 2 > s.crew:
			a.to_title()
			return
		s.start_sailing()
	else:
		s.acknowledge()
	step(a)


func update(a, dt: float) -> void:
	var s: Survey = a.survey
	var st: Seats = a.seats
	var waiting := vote(s)
	st.timeout = 2. if waiting else .47
	var moving := s.phase == "sail" and (s.chosen >= 0 or s.crew == 1)
	var auto: bool = s.crew > 1 and not moving and (not waiting or not a.settings.manual_confirm)
	if st.tick(dt, auto) and a.hud.block <= 0.:
		advance(a)
		return
	if s.phase == "sail":
		var target := Vector2.ZERO
		if s.crew == 1 and a.hud.block <= 0. and not a.radio.helm.enabled:
			target = keyboard(st)
			if stick.length_squared() > .069:
				target = stick
		if s.frame(dt, target, a.settings.slow):
			step(a)
	a.hud.queue_redraw()


func keyboard(st: Seats) -> Vector2:
	var h := st.held
	var dx := int(h.has(KEY_D) or h.has(KEY_RIGHT)) - int(h.has(KEY_A) or h.has(KEY_LEFT))
	var dy := int(h.has(KEY_S) or h.has(KEY_DOWN)) - int(h.has(KEY_W) or h.has(KEY_UP))
	return Vector2(dx, dy).normalized()


func key(a, code: int, joy: int, accept: bool) -> bool:
	var s: Survey = a.survey
	var st: Seats = a.seats
	if s.crew > 1:
		var i := st.devices.find(code)
		if i >= 0:
			tap(a, i)
		elif accept and st.all_chosen:
			advance(a)
		return true
	if s.phase == "sail":
		if code >= KEY_1 and code <= KEY_3:
			select(a, 0, code - KEY_1)
		elif code == KEY_SPACE or joy == JOY_BUTTON_A:
			tap(a, 0)
		elif joy == JOY_BUTTON_B:
			a.open("pause")
		elif joy in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP]:
			select(a, 0, [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT].find(joy))
		return true
	if code == KEY_SPACE:
		a.hud.nav = false
		tap(a, 0)
		return true
	if s.phase == "predict":
		if code >= KEY_1 and code <= KEY_3:
			select(a, 0, code - KEY_1)
			return true
		if accept and not a.hud.nav:
			advance(a)
			return true
	return false


func axis(a, e: InputEventJoypadMotion) -> bool:
	var s: Survey = a.survey
	if s.crew > 1:
		return true
	if s.phase != "sail":
		return false
	stick[e.axis] = e.axis_value
	return true
