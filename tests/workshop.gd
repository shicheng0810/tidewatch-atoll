extends "res://../tests/playthrough.gd"
const Fixture := preload("res://../tests/voyage_fixture.gd")


func act(id: String) -> void:
	click(id)
	await draw_view(.5)


func enter_picks(value: int) -> void:
	if n == 1:
		await act("lab" + str(value))
		check(a.seats.values[0] == value, "solo load")
		await act("lab_confirm")
	else:
		var chosen := Fixture.every(n, value)
		if value == 1 and a.lab.phase == "pack":
			chosen[-1] = 2
		crew_cycle(chosen)
		await draw_view(.55)
		if a.settings.manual_confirm:
			check(a.seats.all_chosen, "auto-confirmed in manual mode")
			await act("lab_confirm")


func test_size(count: int) -> void:
	n = count
	keys = Seats.DEFAULT_KEYS.slice(0, count)
	Fixture.pair(a, count)
	a.voyage = Fixture.at("finish", count, true)
	a.checkpoint()
	var previous = a.voyage.pack()
	a.show_step()
	await draw_view(.69)
	await act("report")
	if count == 5:
		await snap("report", true)
		a.settings.manual_confirm = true
	else:
		a.settings.manual_confirm = false
	if count == 10:
		# Reopening a completed voyage has no paired buttons yet.
		a.seats.reset()
		await act("cargo_lab")
		check(a.screen == "pair", "lab did not request re-pair")
		key(KEY_ESCAPE)
		await draw_view(.57)
		check(a.screen == "finish" and a.panel == "report", "cancel pairing left report")
	await act("cargo_lab")
	if count == 10:
		for code in keys:
			key(code)
		await draw_view()
		await act("pair")
		for code in keys:
			key(code)
		await draw_view(1.2)
	if not check(a.screen == "lab" and a.lab.crew == count, "lab launch"):
		return
	await act("lab_help")
	await snap("guide", true)
	await act("lab_back")
	var prefix := "crew%d-" % n
	for i in 3:
		if not check(a.lab.cursor == i and a.lab.phase == "pack", "wrong question"):
			return
		await snap(prefix + "rule" + str(i), true)
		await enter_picks(i)
	if not check(a.lab.phase == "run", "test animation did not start"):
		return
	await draw_view(2.)
	await snap(prefix + "testing", true)
	await act("pause")
	var partial: int = a.lab.count
	await draw_view(12.)
	check(a.lab.count == partial, "lost pause")
	if count > 1:
		await act("repair")
		key(KEY_ESCAPE)
		await draw_view(.6)
		check(a.panel == "pause" and a.lab.count == partial, "cancel changed exercise")
	await act("resume")
	await draw_view(8.)
	check(a.lab.phase == "results" and a.lab.count == 60, "test failed to end")
	check(Collection.owns(a.saves.options(), Collection.LAB), "Cargo lab award missing")
	await snap(prefix + "score", true)
	var old = a.lab.days.duplicate(true)
	await enter_picks(0)
	for i in 3:
		await enter_picks(2)
	await act("lab_confirm")
	check(a.lab.days == old and a.lab.reusing and a.lab.phase == "results", "repack drew new weather")
	await snap(prefix + "repack", true)
	await enter_picks(1)
	check(a.lab.days != old and not a.lab.reusing, "fresh request kept old days")
	await act("lab_confirm")
	await enter_picks(2)
	check(a.screen == "finish" and a.panel == "report" and not a.lab, "lab exit")
	check(a.saves.game(a.slot).pack() == previous and a.voyage.pack() == previous, "changed saved or open voyage")
	await act("journal_done")
	await act("home")


func start() -> void:
	path = ProjectSettings.globalize_path("res://../build/workshop")
	DirAccess.make_dir_recursive_absolute(path)
	a = load("res://scenes/main.tscn").instantiate()
	screenshot = "selected"
	a.testing = true
	a.test_slot = path.path_join("test-" + str(Time.get_ticks_usec()))
	root.add_child(a)
	u = a.hud
	u.testing = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	await draw_view()
	for count in [1, 5, 10]:
		await test_size(count)
		if errors:
			break
	print(
		"PASS: " if not errors else "FAIL: ",
		checks,
		" checks, ",
		errors,
		" errors replaying and redrawing outcomes. Small text ",
		tiny.keys().slice(0, 4)
	)
	await a.shutdown()
