extends SceneTree
## Frame presentation sample for the actual, windowed renderer. Does not speed
## up game time. Suspended or hidden windows will be visible in peak_us.
const Fixture := preload("res://../tests/voyage_fixture.gd")
var a
var rows := []
var output: String
var sample_count := 240
var offscreen := false
var undrawn := 0
var elapsed_ticks := 0
var hidden := 0


func _initialize() -> void:
	run.call_deferred()


func stage(id: String) -> void:
	a.to_title()
	match id:
		"title":
			pass
		"shipyard":
			a.visit_yard()
		"survey":
			Fixture.pair(a, 10)
			a.field.start(a)
			a.survey.start_sailing()
			a.field.step(a)
		"rings":
			Fixture.pair(a, 1)
			a.voyage = Fixture.at("breakers")
			a.show_step()
			a.hud.block = .0
			a.advance()
			a.begin_time = 0.
		"match", "audit", "g4_4", "finish":
			Fixture.pair(a, 10)
			a.voyage = Fixture.at(id, 10)
			if id == "g4_4":
				a.voyage.commit(Fixture.every(10, 3))
			a.show_step()
		_:
			push_error("Unknown benchmark scene")


func _process(_dt: float) -> bool:
	elapsed_ticks += 1
	if not DisplayServer.window_can_draw():
		undrawn += 1
	if not DisplayServer.window_is_focused():
		hidden += 1
	if offscreen:
		RenderingServer.force_draw.call_deferred(false, 1. / 60.)
	return false


func sample(id: String) -> void:
	var frames: Array[float] = []
	var started := Time.get_ticks_usec()
	stage(id)
	var transition := Time.get_ticks_usec() - started
	for i in 42:
		await RenderingServer.frame_post_draw
	undrawn = 0
	elapsed_ticks = 0
	hidden = 0
	var last := Time.get_ticks_usec()
	var begin := last
	var slow := 0
	for i in sample_count:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var elapsed := now - last
		frames.append(elapsed)
		slow += int(elapsed > 33334)
		last = now
	frames.sort()
	var row := {
		"scene": id,
		"samples": frames.size(),
		"process_ticks": elapsed_ticks,
		"not_drawable_ticks": undrawn,
		"unfocused_ticks": hidden,
		"fps": snappedf(sample_count * 1e6 / (last - begin), .01),
		"p50_us": frames[floori(.5 * sample_count)],
		"p95_us": frames[floori(.95 * sample_count)],
		"p99_us": frames[floori(.99 * sample_count)],
		"peak_us": frames[-1],
		"above_33ms": slow,
		"transition_cpu_us": transition,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"texture_bytes": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
	}
	rows.append(row)
	var data := {
		"device": RenderingServer.get_video_adapter_name(),
		"rendering": "offscreen" if offscreen else "window",
		"engine": Engine.get_version_info().string,
		"platform": OS.get_name(),
		"quality": "high" if a.settings.high else "low",
		"window": [root.size.x, root.size.y],
		"fps_limit": Engine.max_fps,
		"scenes": rows
	}
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "  ") + "\n")
	file.close()
	print(id, "  ", row.fps, " fps  p95 ", row.p95_us / 1000., " ms  >33ms ", slow, "  draws ", row.draw_calls)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		sample_count = clampi(int(args[1]), 120, 600)
	offscreen = "offscreen" in args
	var folder := ProjectSettings.globalize_path("res://../build/performance")
	DirAccess.make_dir_recursive_absolute(folder)
	a = load("res://scenes/main.tscn").instantiate()
	a.testing = true
	a.test_slot = folder.path_join("profile-" + str(Time.get_ticks_usec()))
	root.add_child(a)
	a.set_process_input(false)
	if args.size() > 0 and args[0] == "low":
		a.option("high")
	var preset: String = "high" if a.settings.high else "low"
	preset += "-offscreen" if offscreen else "-window"
	output = folder.path_join("%dx%d-%s.json" % [root.size.x, root.size.y, preset])
	print("Capturing ", root.size, " ", preset)
	for id in ["title", "survey", "match", "rings", "audit", "g4_4", "finish", "shipyard"]:
		await sample(id)
	print("PASS: ", rows.size() * sample_count, " render intervals")
	await a.shutdown()
