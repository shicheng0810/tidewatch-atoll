extends SceneTree


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var scene := load("res://scenes/main.tscn") as PackedScene
	var app := scene.instantiate()
	app.testing = true
	app.test_slot = "res://../build/capture"
	root.add_child(app)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	print(
		"Frame ",
		frame.get_size(),
		" GPU ",
		RenderingServer.get_video_adapter_name(),
		" draws ",
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	)
	var name := OS.get_cmdline_user_args()[0]
	if frame.get_width() > 1600:
		frame.resize(1600, 900, Image.INTERPOLATE_LANCZOS)
	frame.save_png(ProjectSettings.globalize_path("res://../build/" + name + ".png"))
	app.shutdown()
