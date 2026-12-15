extends RefCounted
## Optional post-voyage practice. The exercise cannot write to a voyage slot.
const Trial := preload("res://core/cargo_lab.gd")
const Seats := preload("res://app/stations.gd")
const Collection := preload("res://core/collection.gd")


func launch(a) -> void:
	if not a.voyage or not a.voyage.finished or a.voyage.challenge:
		return
	if a.in_crew() and a.seats.devices.is_empty():
		a.begin_pair("lab")
		return
	if not a.in_crew():
		a.seats.solo()
	a.lab = Trial.new(a.voyage, a.seats.devices.size(), randi_range(1, 2000000000))
	enter(a)


func enter(a) -> void:
	var m: Trial = a.lab
	a.change("lab", .37)
	a.seats.clear_answers()
	a.sea.stage(2 if m.phase == "pack" else 3, m.crew)
	if m.phase == "results":
		a.award(Collection.LAB)
	a.mixer.target_intensity = .0
	a.mixer.play("depart" if m.phase == "run" else ("right" if m.phase == "results" else "marrow"))


func leave(a) -> void:
	a.lab = null
	a.seats.release_all()
	a.seats.clear_answers()
	a.change("finish")
	a._weather()
	a.animation = 7.
	a.open("report")


func select(a, i: int, value: int) -> void:
	var m: Trial = a.lab
	if a.hud.block > 0. or a.panel or m.phase == "run" or i < 0 or i >= m.crew or value < 0 or value >= 3:
		return
	a.seats.choose(i, value)
	a.mixer.station(i)
	if m.phase == "pack":
		a.sea.freight(a.seats.values.map(func(v): return v + 1))
	if m.crew == 1:
		a.hud.focus_id = "lab_confirm"
	a.hud.queue_redraw()


func tap(a, i: int) -> void:
	if a.hud.block > 0. or a.panel:
		return
	if a.lab.phase != "run":
		select(a, i, (a.seats.values[i] + 1) % 3)
	elif a.lab.crew == 1:
		advance(a)


func advance(a) -> void:
	var m: Trial = a.lab
	if a.hud.block > 0. or a.panel:
		return
	if m.phase == "run":
		m.run_to(Trial.SIZE)
		enter(a)
		return
	if not a.seats.all_chosen:
		a.tip("Choose first." if m.crew == 1 else "Every player needs to choose.")
		return
	if m.phase == "pack":
		if m.set_rule(a.seats.values):
			enter(a)
	else:
		if m.choose(a.seats.values) == "Report":
			leave(a)
		else:
			enter(a)


func key(a, code: int, accept: bool) -> bool:
	var m: Trial = a.lab
	if m.crew > 1:
		var seat: int = a.seats.devices.find(code)
		if seat >= 0:
			tap(a, seat)
		elif accept and (a.seats.all_chosen or m.phase == "run"):
			advance(a)
		return true
	if code == KEY_SPACE:
		a.hud.nav = false
		tap(a, 0)
		return true
	if code >= KEY_1 and code <= KEY_3:
		select(a, 0, code - KEY_1)
		return true
	if accept and not a.hud.nav:
		advance(a)
		return true
	return false


func update(a, dt: float) -> void:
	var m: Trial = a.lab
	var st: Seats = a.seats
	st.timeout = 2.
	if st.tick(dt, m.crew > 1 and not a.settings.manual_confirm and m.phase != "run") and a.hud.block <= .0:
		advance(a)
		return
	if m.phase == "run":
		var n: int = m.count
		m.run_to(floori(maxf(.0, a.animation - .28) * 8.))
		if m.phase == "results":
			enter(a)
			return
		if m.count / 5 != n / 5:
			a.mixer.play("tick", .52)
	a.hud.queue_redraw()
