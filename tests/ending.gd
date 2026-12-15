extends SceneTree
## Probe the boundary of each shrinking firework. A subpixel, transparent
## polygon can collapse to identical vertices with single-precision rendering.
const Voyage := preload("res://core/voyage.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.testing = true
	main.test_slot = "res://../build/qa/finale-" + str(Time.get_ticks_usec())
	root.add_child(main)
	main.set_process(false)
	main.voyage = Voyage.new(5, true, 42)
	var results := []
	results.resize(50)
	results.fill(1)
	for leg in 3:
		if not main.voyage.commit(results) or not main.voyage.commit([]):
			push_error("Could not initialise the last screen")
			quit(1)
			return
	main.show_step()
	var frames := 0
	for burst in 4:
		for age in [.0, .5, .92, .98, .999, .99999, .9999999, 1., 1.00001]:
			main.animation = (age + 1. - burst * .29) / .62
			main.hud.queue_redraw()
			await process_frame
			RenderingServer.force_draw.call_deferred(false, 1. / 60.)
			await RenderingServer.frame_post_draw
			frames += 1
	print("PASS: ", frames, " firework edge frames rendered")
	await main.shutdown()
