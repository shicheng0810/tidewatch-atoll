extends "res://../tests/playthrough.gd"
## Accelerated in-process endurance. The window, renderer, scene, caches, music,
## slots and input handlers live through consecutive voyages without a restart.
const Fixture := preload("res://../tests/voyage_fixture.gd")
var readings: Array[Dictionary] = []
var elapsed := 0.


func tick(seconds: float) -> void:
	elapsed += seconds
	super.tick(seconds)


func snapshot(cycle: int) -> void:
	# Movement and choices are advanced faster than the real audio callback.
	# Measure both the return frame and the same port after the last shot.
	var early := Performance.get_monitor(Performance.OBJECT_COUNT)
	var started := Time.get_ticks_msec()
	var pending := func() -> bool: return a.mixer.shots.any(func(p): return p.playing) or a.mixer.speech.playing
	# A minimized, untimed dummy audio driver may run well below real time.
	# Check playback completion, with a separate watchdog for a stuck loop.
	while pending.call() and Time.get_ticks_msec() - started < 12000:
		await process_frame
	check(not pending.call(), "still playing after the last one-shot effect")
	for _i in 4:
		await process_frame
	var row: Dictionary = {
		"port_frame_objects": early,
		"settle_ms": Time.get_ticks_msec() - started,
		"voyage": cycle,
		"crew": n,
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"texture_bytes": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
		"video_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"elapsed_real_s": Time.get_ticks_msec() * .001,
		"elapsed_sim_s": elapsed,
		"checks": checks,
		"errors": errors
	}
	print(
		"LOOP ",
		cycle,
		" seats ",
		n,
		" nodes ",
		row.nodes,
		" objects ",
		row.objects,
		" bytes ",
		row.static_bytes,
		" orphans ",
		row.orphans
	)
	readings.append(row)
	var file := FileAccess.open(path.path_join("loops.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(readings, "  ") + "\n")
	file.close()


func start() -> void:
	var args := OS.get_cmdline_user_args()
	var count := clampi(int(args[0]) if args.size() else 18, 6, 240)
	path = ProjectSettings.globalize_path("res://../build/endurance")
	DirAccess.make_dir_recursive_absolute(path)
	a = load("res://scenes/main.tscn").instantiate()
	a.testing = true
	a.test_slot = path.path_join("profile-" + str(Time.get_ticks_usec()))
	root.add_child(a)
	u = a.hud
	u.testing = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	await draw_view(.6)
	for j in count:
		n = [1, 5, 10][j % 3]
		keys = Seats.DEFAULT_KEYS.slice(0, n)
		Fixture.pair(a, n)
		a.start(false)
		await draw_view(.61)
		step_no = 0
		while a.screen != "finish" and step_no < 178 and errors == 0:
			if a.screen == "race":
				await sail()
			elif a.screen == "play":
				await turn()
			else:
				check(false, "unexpected state")
			await draw_view(.45)
			step_no += 1
		if not check(a.screen == "finish", "could not finish voyage " + str(j)):
			break
		check(a.voyage.report().seals.size() == 4, "missing transfer answers")
		click("report")
		await draw_view()
		click("journal_done")
		await draw_view()
		click("home")
		await draw_view()
		check(a.screen == "title", "return to port")
		await draw_view(.7)
		await snapshot(j + 1)
		if j >= 6:
			# Compare only after the first full warmup of all seats and scenes.
			var cur := readings[j]
			var base := readings[3 + j % 3]
			check(cur.orphans <= base.orphans, "orphan count grew")
			check(cur.nodes <= base.nodes + 3, "unbounded scene growth")
			check(cur.resources <= base.resources + 1, "resource count grew")
			check(cur.objects <= base.objects + 60, "objects survived return to port")
			check(cur.static_bytes <= base.static_bytes + 16777216, "native heap growth >16 MiB")
			check(cur.texture_bytes <= base.texture_bytes + 8388608, "texture growth >8 MiB")
		if errors:
			break
	check(readings.size() == count, "missing full voyages")
	print(
		"PASS: " if not errors else "FAIL: ",
		readings.size(),
		" consecutive voyages, ",
		checks,
		" checks, ",
		errors,
		" errors"
	)
	await a.shutdown()
