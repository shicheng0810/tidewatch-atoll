extends "res://../tests/playthrough.gd"
## The controller path may use only ordinary joypad events. Time is advanced
## between inputs to exercise the same UI and repeat suppression as a real pad.
const A := JOY_BUTTON_A
const B := JOY_BUTTON_B
const UP := JOY_BUTTON_DPAD_UP
const DOWN := JOY_BUTTON_DPAD_DOWN
const LEFT := JOY_BUTTON_DPAD_LEFT
const RIGHT := JOY_BUTTON_DPAD_RIGHT


class IsolatedPad:
	extends Node

	# Real desktop focus can move the pointer over the test window.
	func _input(event: InputEvent) -> void:
		if not event is InputEventJoypadButton and not event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()


func joy(button: int) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.device = 0
		ev.button_index = button
		ev.pressed = down
		root.push_input(ev, true)


func axis(id: int, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = 0
	ev.axis = id
	ev.axis_value = value
	root.push_input(ev, true)


func push(button: int, dt := .43) -> void:
	joy(button)
	await draw_view(dt)


func pick(index: int) -> void:
	for j in index:
		await push(RIGHT, .12)
	await push(A, .12)
	check(a.seats.values[0] == index, "controller chose wrong option " + str(index) + " focus " + u.focus_id)
	await push(A)


func leg() -> void:
	var id: String = a.voyage.step.id
	await push(A, 1.74)
	if not check(a.screen == "race", "could not start channel"):
		return
	var channel = a.channel
	var steps := 0
	while a.screen == "race" and steps < 600:
		steps += 1
		var w: Dictionary = channel.waves[channel.index]
		if channel.manual() and w.lane != channel.selected:
			joy(DOWN if channel.selected < w.lane else UP)
		if channel.jump_window() and channel.raised_at < 0.:
			joy(A)
		if channel.active() and not channel.manual() and not channel.fired[0] and w.wanted:
			joy(A)
		if channel.index == 0 and channel.phase > .33 and channel.phase < .36:
			await draw_view(.0)
			await snap(id, true)
		tick(.097)
	await draw_view()
	check(a.screen == "play" and a.voyage.pending.right == channel.count, "channel miss with controller")


func campaign() -> void:
	await push(A)
	check(a.screen == "play" and u.controller, "solo A did not launch")
	await push(JOY_BUTTON_START)
	check(a.panel == "pause", "Start did not pause")
	await push(B)
	check(a.panel == "", "B did not return")
	while a.screen == "play" and step_no < 100 and not errors:
		step_no += 1
		var v: Voyage = a.voyage
		var s := v.step
		if v.pending or s.kind == "talk":
			await push(A)
		elif s.kind == "choice":
			await pick(s.answer)
		elif s.kind == "leg":
			await leg()
		elif s.kind == "cargo":
			await pick(v.legal_loads().find(v.model.recommended(v.day())))
		elif s.kind == "count":
			await push(A, .13)
			await push(A, .13)
			check(a.seats.values[0] == 2 and not v.pending, "focused plus committed instead of counting")
			await push(JOY_BUTTON_Y, .11)
			check(a.seats.values[0] == 1, "decrement")
			for j in v.correct_count(0) - 1:
				joy(JOY_BUTTON_X)
				tick(.11)
			await draw_view()
			await snap(s.id, true)
			await push(JOY_BUTTON_RIGHT_SHOULDER)
			check(v.pending and not v.pending.retry, "RB count commit")
		elif s.kind == "audit":
			await push(A)
			if v.cursor == 17:
				await push(A)
		else:
			check(false, "unhandled step " + s.kind)
	if not check(a.screen == "finish" and a.voyage.finished, "could not reach final page"):
		return
	await push(A)
	check(a.panel == "report", "report did not open")
	await push(B)
	await push(DOWN)
	await push(A)
	check(a.screen == "title", "could not return to title")


func free_sail() -> void:
	axis(JOY_AXIS_LEFT_Y, .92)
	await draw_view(.23)
	axis(JOY_AXIS_LEFT_Y, .94)
	await draw_view(.21)
	check(u.focus_id == "crew", "one stick move advanced more than once")
	axis(JOY_AXIS_LEFT_Y, .0)
	await push(DOWN)
	if u.focus_id == "run":
		await push(LEFT)
	check(u.focus_id == "explore", "free sail not reachable")
	await push(A)
	await push(A)
	if not check(a.screen == "survey", "survey did not start"):
		return
	await push(A)
	var m = a.survey
	var start_pos: Vector2 = m.pilot.pos
	axis(JOY_AXIS_LEFT_X, .88)
	await draw_view(.45)
	axis(JOY_AXIS_LEFT_X, .0)
	check(start_pos.distance_to(m.pilot.pos) > .3, "stick did not sail")
	await push(B)
	check(a.panel == "pause", "no survey pause")
	await push(A)
	for i in 4:
		var index: int = m.buoys.find(m.goal)
		await push([LEFT, UP, RIGHT][index], .17)
		check(m.chosen == index, "D-pad chose wrong buoy")
		await push(A, .18)
		if i == 0:
			await snap("survey", true)
		var n_frames := 0
		while m.phase == "sail" and n_frames < 150:
			tick(.07)
			n_frames += 1
		await draw_view()
		if not check(m.phase == "receipt" and m.last_match, "did not reach target"):
			return
		await push(A)
	check(m.phase == "predict", "prediction missing")
	await pick(m.leader())
	check(m.phase == "results" and m.outcome.right == 1, "survey result missing")
	await push(RIGHT)
	await push(A)
	check(a.screen == "title", "could not leave survey")


func radio() -> void:
	for i in 3:
		await push(DOWN)
	if not check(u.focus_id == "radio", "radio not reachable"):
		return
	await push(A)
	await push(A)
	if not check(a.survey and a.survey.phase == "claim", "radio did not open"):
		return
	var m = a.survey
	await pick(0)
	for i in 3:
		if i == 2:
			await pick(m.EXPECTED[m.route])
			await pick(m.EXPECTED[m.route])
		await pick(i)
		if not check(m.phase == "sail", "cannot get to radio sailing"):
			return
		var flag: int = m.buoys.find(m.goal)
		await push([LEFT, UP, RIGHT][flag], .09)
		check(m.chosen == flag, "radio D-pad")
		await push(A, .15)
		tick(8.)
		await draw_view()
		if not check(m.phase == "receipt", "radio did not dock"):
			return
		await push(A)
	check(m.phase == "results", "radio could not finish")
	await pick(1)
	check(a.screen == "title", "radio could not close")


func start() -> void:
	path = ProjectSettings.globalize_path("res://../build/gamepad")
	DirAccess.make_dir_recursive_absolute(path)
	screenshot = "selected"
	a = load("res://scenes/main.tscn").instantiate()
	a.testing = true
	a.test_slot = path.path_join("test-" + str(Time.get_ticks_usec()))
	root.add_child(a)
	root.add_child(IsolatedPad.new())
	u = a.hud
	u.testing = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	await draw_view()
	await campaign()
	if not errors:
		await free_sail()
	if not errors:
		await radio()
	print("PASS: " if not errors else "FAIL: ", checks, " checks, ", errors, " errors with only a controller")
	await a.shutdown()
