extends "res://../tests/playthrough.gd"
const Fixture := preload("res://../tests/voyage_fixture.gd")


func act(id: String) -> void:
	click(id)
	await draw_view(.54)


func fresh() -> void:
	a = load("res://scenes/main.tscn").instantiate()
	a.testing = true
	a.test_slot = run_root
	root.add_child(a)
	u = a.hud
	u.testing = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	await draw_view()


func start() -> void:
	path = ProjectSettings.globalize_path("res://../build/yard")
	DirAccess.make_dir_recursive_absolute(path)
	run_root = path.path_join("profile-" + str(Time.get_ticks_usec()))
	screenshot = "selected"
	await fresh()
	await snap("title", true)
	await act("yard")
	check(a.screen == "yard" and a.settings.medals == Collection.FIRST, "default boat or rewards")
	await snap("start", true)
	var hull = a.sea.boat.finish
	var first: PackedColorArray = hull.base[0].surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	for i in range(1, 6):
		await act("paint" + str(i))
		await snap("boat" + str(i), true)
		check(
			hull.active == i and a.sea.escort.finish.active == i and hull.decoration.visible, "both hulls painted"
		)
		var current: PackedColorArray = hull.fittings[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		check(current != first and current.size() == first.size(), "did not paint the actual mesh")
		check(
			(
				current.has(Collection.SWATCHES[i][0])
				or current.has(Collection.SWATCHES[i][1])
				or current.has(Collection.SWATCHES[i][2])
			),
			"paint missing from hull"
		)
		if i >= 2:
			check(not u.targets.has("equip"), "can equip a locked boat")
			a.apply_paint()
			check(a.screen == "yard" and not a.settings.paint, "equipped a locked boat")
	await act("spin_right")
	await snap("turn", true)
	var theta: float = a.sea.yard_rotation
	key(KEY_Q)
	await draw_view(.4)
	check(a.sea.yard_rotation != theta, "turn boat keyboard")
	a.input.mouse(a, Vector2(875, 348), true)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(1400, 340)
	drag.relative = Vector2(525, -8)
	root.push_input(drag, true)
	a.input.mouse(a, drag.position, false)
	await draw_view(.5)
	check(a.sea.yard_rotation > 2., "turn boat drag")
	await act("back")
	check(hull.active == 0, "cancel kept preview")
	await act("yard")
	await act("paint1")
	await act("equip")
	check(a.saves.options().paint == 1 and a.settings.paint == 1, "did not persist finish")
	for i in range(2, 6):
		a.award(i)
		a.award(i)
	await draw_view(.75)
	await snap("new", true)
	check(a.settings.medals == Collection.mask(), "missed or duplicated awards")
	await act("yard")
	await act("paint4")
	await snap("unlocked", true)
	await act("equip")
	a.mixer.shutdown()
	a.queue_free()
	await process_frame
	await process_frame
	await fresh()
	check(
		a.settings.medals == 63 and a.settings.paint == 4 and a.sea.boat.finish.active == 4,
		"cosmetics after restart"
	)
	check(a.saves.game("solo") == null and a.saves.game("crew") == null, "new save from paint")
	await snap("back", true)
	Fixture.pair(a, 10)
	a.voyage = Fixture.at("g4_3", 10)
	a.show_step()
	await draw_view(.82)
	await snap("duel", true)
	print(
		"PASS: " if not errors else "FAIL: ",
		checks,
		" checks, ",
		errors,
		" errors previewing, equipping and restoring paint"
	)
	await a.shutdown()
