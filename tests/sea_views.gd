extends SceneTree
const Sea := preload("res://world/sea.gd")
const Voyage := preload("res://core/voyage.gd")
const Channel := preload("res://core/channel.gd")


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var sea := Sea.new()
	root.add_child(sea)
	var v := Voyage.new(1)
	v.cursor = 2
	for i in 8:
		var race := i in [0, 7]
		var c := Channel.new(v) if race else null
		if race:
			c.phase = .378
			c.position = 1
		sea.stage(
			i if i < 7 else 4,
			10 if i in [4, 7] else 1,
			.78 if i == 5 else .0,
			.55 if i == 4 else .0,
			1. if i == 6 else .0,
			c
		)
		sea.freight([3, 2, 3, 2, 2, 2, 2, 1, 1, 1])
		sea._process(1.6)
		for j in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frame.save_png(ProjectSettings.globalize_path("res://../build/port%d.png" % i))
	quit()
