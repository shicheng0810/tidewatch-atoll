extends SceneTree
## Minimize only this isolated test window. The actual OS must notify gameplay
## of lost focus. Process ticks and displayed frames are counted independently.
const Fixture := preload("res://../tests/voyage_fixture.gd")
var app
var ticks := 0
var undrawn := 0
var displayed := 0
var unfocused := 0
var gap := 0
var last := 0
var measuring := false


func _initialize() -> void:
	run.call_deferred()


func _process(_dt: float) -> bool:
	if measuring:
		ticks += 1
		undrawn += int(not DisplayServer.window_can_draw())
		unfocused += int(not DisplayServer.window_is_focused())
	return false


func presented() -> void:
	var now := Time.get_ticks_usec()
	if measuring:
		displayed += 1
		gap = maxi(gap, now - last)
	last = now


func run() -> void:
	app = load("res://scenes/main.tscn").instantiate()
	app.testing = true
	app.test_slot = "res://../build/qa/focus-" + str(Time.get_ticks_usec())
	root.add_child(app)
	app.set_process_input(false)
	RenderingServer.frame_post_draw.connect(presented)
	await create_timer(.85).timeout
	Fixture.pair(app, 1)
	app.voyage = Fixture.at("rescue")
	app.show_step()
	app.hud.block = .0
	app.advance()
	app.begin_time = 0.
	app.testing = false
	await create_timer(.82).timeout
	var focus := DisplayServer.window_is_focused()
	var before: float = app.channel.phase
	print("Foreground ", focus, " phase ", before, " panel ", app.panel)
	measuring = true
	root.mode = Window.MODE_MINIMIZED
	await create_timer(.7).timeout
	var paused: float = app.channel.phase
	var held: bool = app.panel == "pause" and app.sea.frozen
	await create_timer(2.8).timeout
	var after: float = app.channel.phase
	root.mode = Window.MODE_WINDOWED
	await create_timer(1.34).timeout
	measuring = false
	var restored: float = app.channel.phase
	print(
		"Paused ",
		held,
		" phases ",
		[paused, after, restored],
		" ticks ",
		ticks,
		" unrenderable ",
		undrawn,
		" without focus ",
		unfocused,
		" drawn ",
		displayed,
		" peak_us ",
		gap
	)
	if focus and before > 0 and held and paused == after and after == restored:
		app.back()
		await create_timer(.7).timeout
		if app.channel.phase > restored:
			print("PASS: recovery from minimized window at ", app.channel.phase)
		else:
			printerr("FAIL: frozen after resuming")
	else:
		printerr("FAIL: minimize did not start from focus or lost motion state")
	await app.shutdown()
