extends SceneTree
## Store photography using the actual 3D cast, type and water materials.
const Sea := preload("res://world/sea.gd")
const FORMAT := {
	"header": Vector2i(920, 430),
	"main": Vector2i(1232, 706),
	"vertical": Vector2i(748, 896),
	"small": Vector2i(462, 174),
	"library-capsule": Vector2i(600, 900),
	"library-hero": Vector2i(3840, 1240),
	"library-logo": Vector2i(1280, 660),
}
var page: SubViewport
var sea: Sea
var output: String


class Masthead:
	extends "res://ui/hud.gd"

	func _draw() -> void:
		begin_frame()
		host = {"discovery": false, "radio": {"invitation": false, "bridge": false}}
		title()


class CoverEffects:
	extends "res://ui/spray.gd"

	func _draw() -> void:
		t = 3.9
		var wide := size.x > size.y
		var unit := size.y * .002
		var ship := sea.boat
		exhaust(ship)
		var origin := project(ship.to_global(Vector3(.0, .0, .0)))
		var half := origin.distance_to(project(ship.to_global(Vector3(1.5, 0., 0.))))
		if size.x > 500:
			for i in 3:
				var x := (
					size.x * (.506 if size.x > 3. * size.y else (.593 if wide else .2)) + (i - 1.1) * unit * 38.
				)
				var y := size.y * (.119 if wide else .478) - sin(i * 1.92 + .05) * unit * 16. - i * 7. * unit
				var w := unit * (.64 + i * .158)
				var v := Vector2(x, y)
				var wing: float = -5. - i * 2
				var points := PackedVector2Array(
					[
						v + Vector2(-14, wing + 2.) * w,
						v + Vector2(-6, wing) * w,
						v,
						v + Vector2(6, wing) * w,
						v + Vector2(14, wing + 2.) * w
					]
				)
				draw_polyline(points, Color("29738ed9"), 4.6 * w, true)
				draw_polyline(points, PAPER, 2.3 * w, true)
		for i in 56:
			var seed := seeds[i]
			var side: float = 1. if i < 26 else -1.
			var dx := seed.x * .66
			var vec := Vector2(side * (.864 + dx * .82), .104 - .05 * side - dx * .04)
			var pos := origin + vec * half
			var ball := half * (.013 + .05 * seed.y) * (1.17 - dx)
			var h := seed.w * dx * .37 * half
			draw_circle(pos + Vector2.UP * h, ball, Color("b8faff", .69 - dx * .48), true, -1, true)
			draw_circle(
				pos + Vector2.UP * (h + ball * .22), ball * .73, Color("f7ffff", .96 - dx * .38), true, -1, true
			)
		for i in 14:
			var point := Vector2(dots[i].x / 1600., .754 + dots[i].y / 1330.) * size
			if point.distance_to(origin) < half * 1.1:
				continue
			spark(point, unit * (2. + seeds[i].y * 6.), Color("ffffe6ce"))
		var lamp := project(sea.beacon.centre(0))
		halo(lamp, unit * 49., Color("ffab47ad"))
		halo(lamp, unit * 24., Color("fff6b6d1"))
		spark(lamp, unit * 18., PAPER)


func _initialize() -> void:
	run.call_deferred()


func logo(x: float, y: float, width: float) -> void:
	var k := width / 666.
	var paper := Control.new()
	page.add_child(paper)
	paper.clip_contents = true
	paper.position = Vector2(page.size.x * x, page.size.y * y) - Vector2(333., 173.) * k
	paper.size = Vector2(666., 346.) * k
	var ink := Masthead.new()
	paper.add_child(ink)
	ink.position = Vector2(-30., -87.) * k
	ink.scale = Vector2.ONE * k

	ink.set_process(false)


func stage(
	eye: Vector3, distance: float, tilt: float, island: Vector2, ship: Vector2, size: float, yaw: float
) -> void:
	sea = Sea.new()
	page.add_child(sea)
	sea.stage(0, 1, 0., 0., 0., null, true)
	sea._process(1.35)
	sea.set_process(false)
	sea.look(eye, distance, tilt, 41.)
	sea._coast(Vector3(island.x, 0, island.y))
	if page.size.x < page.size.y:
		sea.port(0).scale.y = .68 if page.size.x > 700 else .741
	else:
		sea.air.set_shader_parameter("disc_visibility", 1.)
	var spray := CoverEffects.new()
	spray.sea = sea
	page.add_child(spray)
	spray.set_process(false)
	var boat := sea.boat
	boat.scale = Vector3.ONE * size
	boat.position = Vector3(ship.x, 0, ship.y)
	boat.rotation.y = yaw
	boat.rotation.x = -.045
	boat.speed = 1.
	boat.animate(4.39, .3, 0., false)
	boat.deck.rotation.z = .13
	boat.bot.rotation.y = .47
	boat.bot.rotation.z = .06
	boat.bot.scale = Vector3.ONE * 1.079
	var no_wake := Vector4(100., 100., 1., 0.)
	sea.water.set_shader_parameter(
		"boat", PackedVector4Array([Vector4(ship.x, ship.y, size, 1.), no_wake, no_wake])
	)
	sea.water.set_shader_parameter("wake_dir", Vector2(cos(-yaw), sin(-yaw)))


func layout(id: String) -> void:
	match id:
		"header":
			stage(Vector3(0, 3.92, 0), 22., .224, Vector2(13.4, -8.2), Vector2(5.34, 4.28), 2.19, -.395)
			logo(.286, .459, 492.)
		"main":
			stage(Vector3(0, 3.95, 0), 22., .224, Vector2(10.12, -8.35), Vector2(4.23, 4.47), 2.11, -.36)
			logo(.30, .424, 701.)
		"vertical":
			stage(Vector3(0, 6.24, 0), 25.4, .144, Vector2(5.14, -12.1), Vector2(-.38, 4.18), 2.51, -.399)
			logo(.5, .220, 704.)
		"library-capsule":
			stage(Vector3(0, 5.82, 0), 24.6, .163, Vector2(3.36, -9.28), Vector2(-.22, 3.86), 2.17, -.395)
			logo(.5, .189, 570.)
		"small":
			stage(Vector3(0, 3.95, 0), 22., .22, Vector2(24.48, -7.4), Vector2(-14.05, 4.5), 1.41, -.21)
			logo(.5, .502, 330.)
		"library-hero":
			stage(Vector3(0, 3.01, 0), 22.5, .23, Vector2(8.14, -7.89), Vector2(-1.2, 4.23), 2.58, -.34)
		"library-logo":
			logo(.5, .5, 1280.)


func run() -> void:
	output = ProjectSettings.globalize_path("res://../build/showcase/art")
	DirAccess.make_dir_recursive_absolute(output)
	for id in FORMAT:
		page = SubViewport.new()
		page.size = FORMAT[id]
		page.own_world_3d = true
		page.transparent_bg = id == "library-logo"
		page.msaa_3d = Viewport.MSAA_4X
		page.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(page)
		layout(id)
		for i in 3:
			await process_frame
			RenderingServer.force_draw.call_deferred(false, 1. / 60.)
			await RenderingServer.frame_post_draw
		var result := page.get_texture().get_image()
		if result.get_size() != page.size or result.save_png(output.path_join(id + ".png")) != OK:
			push_error("Failed to render " + id)
			quit(1)
			return
		if id == "header":
			result.save_png(output.path_join("library-header.png"))
		print("ART ", id, " ", page.size)
		page.queue_free()
		await process_frame
	quit()
