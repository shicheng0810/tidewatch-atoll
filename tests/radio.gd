extends "res://../tests/playthrough.gd"
const Fixture := preload("res://../tests/voyage_fixture.gd")
const Inquiry := preload("res://core/inquiry.gd")


func act(id: String) -> void:
	click(id)
	await draw_view(.49)


func choose(options: Array) -> void:
	if n == 1:
		await act("field" + str(options[0]))
		check(a.seats.values == options, "solo choice")
		await act("field_confirm")
	else:
		crew_cycle(options)
		await draw_view(.45)
		if a.settings.manual_confirm:
			check(a.seats.all_chosen, "manual vote auto committed")
			await act("field_confirm")


func dock(s: Inquiry, wrong: bool) -> void:
	var opt := (s.buoys.find(s.goal) + int(wrong)) % 3
	if n == 1:
		await act("field" + str(opt))
	else:
		await choose(Fixture.every(n, opt))
	if s.phase == "sail":
		for k in keys:
			key(k)
			tick(.024)
	for i in 100:
		if s.phase != "sail":
			break
		tick(.10)
	await draw_view(.54)
	check(s.phase == ("miss" if wrong else "receipt"), "navigation did not reach the right state")


func full(count: int) -> void:
	n = count
	keys = Seats.DEFAULT_KEYS.slice(0, n)
	a.settings.manual_confirm = n == 5
	await act("radio")
	if not a.radio.voice:
		await act("radio_voice")
	await snap("01-welcome", true)
	await act("radio_crew" if n > 1 else "radio_solo")
	if n > 1:
		for k in keys:
			key(k)
		await draw_view()
		key(KEY_ENTER)
		await draw_view(.6)
		for k in keys:
			key(k)
		await draw_view(1.05)
	if not check(a.screen == "survey" and a.survey is Inquiry, "radio did not start"):
		return
	var s: Inquiry = a.survey
	check(a.radio.voice and a.mixer.speech.playing, "offline voice prompt")
	await snap("02-claim" + str(n), true)
	var old = a.radio.revision
	for invalid in [
		"[]",
		"{}",
		'{"revision":0,"action":"ice"}',
		JSON.stringify({"action": "finish", "revision": old}),
		JSON.stringify({"action": "ice", "revision": old, "vote": 0})
	]:
		check(not a.radio.receive(a, invalid), "untrusted command changed the game")
	check(a.radio.revision == old and s.opening.is_empty(), "accepted a ballot from the radio")
	check(a.radio.receive(a, JSON.stringify({"action": "slow_repeat", "revision": old})), "slow replay")
	check(
		a.mixer.slow_repeat and a.mixer.speech.stream.resource_path == "res://audio/slow/claim.ogg", "slower take"
	)
	check(a.mixer.speech.pitch_scale == 1. and s.opening.is_empty(), "unmodified pitch and choice")
	await act("radio_repeat")
	check(a.radio.revision > old, "replay")
	check(
		not a.mixer.slow_repeat and a.mixer.speech.stream.resource_path == "res://audio/radio/claim.ogg",
		"return to ordinary voice"
	)
	if n == 1:
		await act("radio_tools")
		await snap("03-tools", true)
		await act("ask_slow_repeat")
		check(a.mixer.slow_repeat and not a.panel and s.opening.is_empty(), "F2 slower reading")
		await act("radio_tools")
		await act("ask_twins")
		check(s.chosen_route and s.route == "twins", "route request")
	if n == 10:
		var packet := JSON.stringify({"revision": a.radio.revision, "action": "ice"})
		check(a.radio.receive(a, packet), "new radio input")
		check(not a.radio.receive(a, packet), "repeated radio input")
		await draw_view()
		check(a.sea.cold == 1 and s.route == "ice", "ice not applied")
	await choose(Fixture.every(n, 0 if n == 1 else 2))
	if not check(s.phase == "load", "no route"):
		return
	check(s.route == ("twins" if n == 1 else "wind" if n == 5 else "ice"), "branch")
	for leg in 3:
		if leg == 2:
			check(s.phase == "review", "no reflection")
			await snap("09-review" + str(n), true)
			await choose(Fixture.every(n, (Inquiry.EXPECTED[s.route] + 1) % 3))
			if not check(s.phase == "coach", "no coach"):
				return
			await snap("09-coach", true)
			await field_next()
			await choose(Fixture.every(n, Inquiry.EXPECTED[s.route]))
			check(s.phase == "transfer" and s.first_try == 0 and s.route != s.first_route, "no transfer")
			await snap("10-transfer" + str(n), true)
			await choose(Fixture.every(n, Inquiry.EXPECTED[s.route]))
		await snap("04-cargo" + str(n), true)
		var cargo := Fixture.every(n, leg)
		for i in n:
			cargo[i] = (leg + i) % 3
		await choose(cargo)
		if not check(s.phase == "sail", "did not set sail"):
			return
		await snap("05-sail" + str(n), true)
		if leg == 0:
			var packet := JSON.stringify({"revision": a.radio.revision, "action": "thin"})
			await act("pause")
			check(not a.radio.receive(a, packet) and not a.mixer.speech.playing, "reply through pause")
			await act("radio_book")
			await snap("help", true)
			await act("back")
			await act("resume")
			check(not a.radio.receive(a, packet), "late reply after pause")
			var next := "thin" if n > 1 else "ice"
			key(KEY_F2)
			await draw_view()
			await act("ask_" + next)
			check(s.next_route == next and s.goods == cargo, "mid leg change")
			await dock(s, true)
			await snap("06-miss" + str(n), true)
			await field_next()
			check(s.hints and s.phase == "sail", "no help")
			await snap("07-clues" + str(n), true)
		await dock(s, false)
		if errors:
			return
		await snap("08-receipt" + str(n) + "-" + str(leg), true)
		await field_next()
	if not check(s.phase == "results", "results missing"):
		return
	await snap("11-report" + str(n), true)
	await act("notebook")
	await snap("12-book" + str(n), true)
	await act("radio_close")
	await choose(Fixture.every(n, 1))
	check(a.screen == "title" and a.survey == null and not a.mixer.speech.playing, "did not return to port")


func linked(count: int) -> void:
	n = count
	Fixture.pair(a, n)
	a.voyage = Fixture.at("boast", n)
	a.checkpoint()
	a.show_step()
	await draw_view()
	if n == 1:
		await act("select1")
	else:
		key(Seats.DEFAULT_KEYS[0])
	var before = a.voyage.pack()
	var choices = a.seats.values.duplicate()
	await act("pause")
	await act("radio_join")
	check(a.screen == "survey" and a.survey is Inquiry, "in-voyage radio")
	await act("pause")
	await act("leave")
	await act("home")
	check(a.panel == "pause" and a.screen == "play", "lost return screen")
	check(a.seats.values == choices, "radio discarded in-progress votes")
	check(a.saves.game(a.slot).pack() == before and a.voyage.pack() == before, "radio mutated voyage")
	await act("resume")
	check(a.seats.values == choices, "resume lost choices")
	await act("pause")
	await act("leave")
	await act("home")


func start() -> void:
	path = ProjectSettings.globalize_path("res://../build/radio-" + str(root.size.x))
	DirAccess.make_dir_recursive_absolute(path)
	a = load("res://scenes/main.tscn").instantiate()
	screenshot = "selected"
	a.testing = true
	a.test_slot = path.path_join("isolated-" + str(Time.get_ticks_usec()))
	root.add_child(a)
	u = a.hud
	u.testing = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	await draw_view()
	await snap("00-title", true)
	for count in [1, 5, 10]:
		await full(count)
		if errors:
			break
		await linked(count)
		if errors:
			break
	print(
		"PASS: " if not errors else "FAIL: ",
		checks,
		" radio checks, ",
		errors,
		" errors, small text ",
		tiny.keys().slice(0, 5)
	)
	await a.shutdown()
