extends Node3D
## A pair of lantern rays patrol the channels outside the teaching buoys.
## Each has a single mesh with a deformable wing surface, horns and a tail.
const Kit := preload("res://world/mesh_kit.gd")
const BLUE := Color("4c5999")
const FIN := Color("6588ce")
const AQUA := Color("7feded")
const PEARL := Color("e3fff1")
const GOLD := Color("ffda78")
var rays: Array[MeshInstance3D] = []
var inks: Array[ShaderMaterial] = []


func _init() -> void:
	var k := Kit.new()
	k.oval(Vector3.ZERO, Vector3(.86, .178, .395), BLUE, 12, 6)
	k.oval(Vector3(.368, -.067, 0.), Vector3(.52, .123, .342), PEARL, 9, 5)
	for d in [-1., 1.]:
		wing(k, d)
		var head := Vector3(.67, .03, .20 * d)
		k.rod(head, head + Vector3(.34, .07, .125 * d), .14, AQUA, 6, .065)
		k.oval(head + Vector3(.32, .07, .125 * d), Vector3.ONE * .079, PEARL)
		k.oval(Vector3(.525, .115, .206 * d), Vector3.ONE * .093, Color("123a59"))
		k.oval(Vector3(.565, .177, .221 * d), Vector3.ONE * .041, PEARL)
	for i in 10:
		var current := Vector3(-.66 - i * .176, -.047, 0)
		k.rod(current, current + Vector3(-.176, 0., 0.), .051 - i * .0031, AQUA, 5, .048 - i * .0031)
	k.oval(Vector3(-2.42, -.047, .0), Vector3(.175, .075, .082), GOLD)
	# A four-point star on the mantle, following the curve of the back.
	var top := Vector3(-.03, .217, 0)
	for j in 8:
		k.tri(top, point(j), point(j + 1), GOLD if j % 2 else PEARL)
	var mesh := k.build(null)
	for i in 2:
		var ink := ShaderMaterial.new()
		ink.shader = preload("res://fx/skyray.gdshader")
		inks.append(ink)
		var ray := MeshInstance3D.new()
		ray.mesh = mesh
		ray.material_override = ink
		ray.name = "LanternRay%d" % i
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ray.extra_cull_margin = 1.5
		add_child(ray)
		rays.append(ray)


func point(j: int) -> Vector3:
	var r := .31 if j % 2 == 0 else .1
	return Vector3(-.03 + cos(j * PI * .25) * r, .186, sin(j * PI * .25) * r * .85)


func fin_point(d: float, f: float, g: float) -> Vector3:
	var width := 1.42 * pow(1. - f, .73) + .054
	return Vector3(.642 - f * f * 1.13 - g * width, .127 * sin(PI * g) - f * .081, d * (.225 + f * 1.433))


func wing(k: Kit, d: float) -> void:
	for i in 9:
		var f := float(i) / 9.
		for j in 6:
			var g := float(j) / 6.
			var ink := AQUA if j == 0 or i == 8 else FIN if j < 4 else BLUE
			if j == 5:
				ink = PEARL if i in [2, 3, 6, 7] else AQUA
			k.quad(
				fin_point(d, f, g),
				fin_point(d, f + 1. / 9., g),
				fin_point(d, f + 1. / 9., g + 1. / 6.),
				fin_point(d, f, g + 1. / 6.),
				ink
			)
		if i in [1, 3, 4, 6]:
			var spot := fin_point(d, f, .42) + Vector3.UP * .027
			k.oval(spot, Vector3(.086, .03, .047), GOLD if i == 3 else PEARL, 5, 3)


func swim(sea, active) -> void:
	for i in 2:
		var ray := rays[i]
		var time: float = float(i) * 3.4 + (0. if sea.reduced else sea.motion_time)
		var side := 1. if i else -1.
		var a := time * .46 + side * 1.69
		var x := (8.89 + 1.97 * cos(a)) * side
		var z := 1.33 * sin(a)
		var lift := smoothstep(.0, 3.8, active.pilot.pos.distance_to(Vector2(x, z)))
		var f := (.60 if i == 0 else .48) * lift
		ray.visible = f > .06
		ray.scale = Vector3.ONE * maxf(.05, f)
		ray.position = Vector3(x, .78 + .18 * sin(time * 1.6), z)
		ray.rotation.y = atan2(-1.33 * cos(a), -side * 1.97 * sin(a))
		ray.rotation.x = .21 * sin(a + .43)
		inks[i].set_shader_parameter("tide", time)
		inks[i].set_shader_parameter("flutter", .0 if sea.reduced else 1.)


func soar(sea) -> void:
	# Two closed paths, with a bank into the turn and a travelling fin stroke.
	for i in 2:
		var clock: float = 0. if sea.reduced else sea.motion_time
		var theta: float = clock * (.196 if i else .284) + (.85 if i else 2.1)
		var radius := Vector3(1.72, .44, .8) if i else Vector3(2.6, .77, 1.04)
		var centre := Vector3(7.26, 2.23, 6.18) if i else Vector3(.82, 8.86, -.95)
		var ray := rays[i]
		ray.position = centre + radius * Vector3(cos(theta), sin(theta * 2. + .74), sin(theta))
		ray.rotation = Vector3(
			.24 + .25 * sin(theta),
			atan2(-radius.z * cos(theta), -radius.x * sin(theta)),
			.12 * cos(theta * 2. + .74)
		)
		ray.scale = Vector3.ONE * (.68 if i else .87)
		inks[i].set_shader_parameter("tide", clock * .87 + i * 1.8)
		inks[i].set_shader_parameter("flutter", .0 if sea.reduced else 1.)
