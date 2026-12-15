extends Node3D
## Reusable lane scenery. Course coordinates are derived from the same
## simulation phase that accepts presses and checks for contact.
const Kit := preload("res://world/mesh_kit.gd")
const Harbour := preload("res://world/harbour.gd")
const Channel := preload("res://core/channel.gd")
const INK := Harbour.INK
const SUN := Color("ffc43a")
const SAND := Color("fff7d6")
const GREEN := Color("47f9b1")
const CORAL := Color("f94232")
const ICE := Color("5bc6f5")
var prefabs := {}
var hulls: Array[MeshInstance3D] = []
var rocks: Array[MeshInstance3D] = []
var foam: Array[MeshInstance3D] = []
var guides: Array[MeshInstance3D] = []
var active: Channel
var world_material: Material


func setup(paint: Material) -> void:
	world_material = paint
	var k := Kit.new()
	k.oval(Vector3(0, .21, 0), Vector3(.91, .67, .73), Color("564e5f"), 6, 4)
	k.oval(Vector3(.29, .38, -.1), Vector3(.49, .67, .63), Color("786770"), 7, 4, Vector3(0, 0, .38))
	k.oval(Vector3(-.67, .12, .24), Vector3(.34, .31, .27), Color("a77f71"), 6, 4)
	k.rod(Vector3(0, .81, .33), Vector3(0, 1.7, .33), .042, INK)
	k.box(Vector3(0, 1.51, .34), Vector3(.79, .79, .118), INK, Vector3(-.46, 0, .785))
	k.box(Vector3(0, 1.545, .413), Vector3(.697, .697, .116), CORAL, Vector3(-.46, 0, .785))
	k.box(Vector3(0, 1.662, .453), Vector3(.113, .352, .126), SAND, Vector3(-.46, 0, 0))
	k.oval(Vector3(0, 1.419, .57), Vector3.ONE * .078, SAND)
	prefabs.rock = k.build(paint)
	for kind in ["pages", "signal", "ice", "skip", "rings"]:
		k = Kit.new()
		k.cylinder(Vector3(0, .128, 0), .68, .627, .27, INK, 14)
		var c: Color = {"pages": SUN, "rings": GREEN, "ice": ICE, "skip": Harbour.RED, "signal": SUN}[kind]
		k.cylinder(Vector3(0, .328, 0), .618, .48, .197, c, 14)
		k.cylinder(Vector3(0, .441, 0), .46, .387, .11, SAND, 14)
		k.push(Vector3(0, 1.31, 0), Vector3(-.566, 0, 0))
		match kind:
			"pages":
				k.torus(Vector3.ZERO, .884, .053, SUN, Vector3(PI / 2, 0, 0), 24)
				k.push(Vector3.ZERO, Vector3(0, 0, -.158))
				k.box(Vector3.ZERO, Vector3(.89, 1.16, .17), Harbour.COPPER)
				k.box(Vector3(0, 0, .09), Vector3(.82, 1.12, .06), SAND)
				for i in [-1., 1.]:
					k.rod(Vector3(-.534, .541 * i, .117), Vector3(.534, .541 * i, .117), .093, SUN, 8)
				for i in 3:
					k.box(Vector3(-.049, .262 - .186 * i, .157), Vector3(.525 - .04 * i, .065, .043), INK)
				k.rod(Vector3(.207, -.264, .16), Vector3(.207, -.264, .234), .159, CORAL, 9)
				k.pop()
			"rings":
				k.torus(Vector3.ZERO, .573, .198, Color("fc542e"), Vector3(PI / 2, 0, 0), 16, SAND)
				k.torus(Vector3.ZERO, .813, .043, SUN, Vector3(PI / 2, 0, 0), 16)
			"ice", "skip":
				k.rod(Vector3(0, 0, -.14), Vector3(0, 0, .12), .741, INK, 16)
				k.rod(
					Vector3(0, 0, .122),
					Vector3(0, 0, .15),
					.65,
					Color("1378c1") if kind == "ice" else Color("eb5c21"),
					16
				)
				if kind == "ice":
					for i in 6:
						k.push(Vector3.ZERO, Vector3(0, 0, i * TAU / 6.))
						k.box(Vector3(0, .268, .193), Vector3(.078, .557, .108), SAND)
						for s in [-1., 1.]:
							k.box(
								Vector3(.074 * s, .36, .194),
								Vector3(.071, .22, .112),
								SAND,
								Vector3(0, 0, -.82 * s)
							)
						k.pop()
				else:
					k.rod(Vector3(0, 0, .175), Vector3(0, 0, .232), .297, SUN, 11)
					for i in 8:
						k.push(Vector3.ZERO, Vector3(0, 0, i * TAU / 8.))
						k.box(Vector3(0, .465, .22), Vector3(.092, .183, .104), SUN)
						k.pop()
			"signal":
				k.cylinder(Vector3.ZERO, .059, .047, 1.83, INK, 6)
				k.oval(Vector3(0, .934, 0), Vector3.ONE * .109, SUN)
				k.box(Vector3(.48, .557, 0), Vector3(.96, .565, .075), Harbour.RED)
				k.box(Vector3(.473, .555, .04), Vector3(.343, .567, .055), SAND)
		k.pop()
		prefabs[kind] = k.build(paint)
	k = Kit.new()
	k.torus(Vector3.ZERO, 1.02, .043, Color("c9fff5"), Vector3.ZERO, 22)
	prefabs.ripple = k.build(paint)
	k = Kit.new()
	for lane in 3:
		k.oval(Vector3(0, .093, (lane - 1) * Channel.LANES), Vector3(.165, .039, .064), Color("d7fff2"), 6, 3)
	prefabs.guide = k.build(paint)
	for i in 4:
		hulls.append(_mesh(prefabs.pages))
		rocks.append(_mesh(prefabs.rock))
		foam.append(_mesh(prefabs.ripple))
	for i in 26:
		guides.append(_mesh(prefabs.guide))
	visible = false


func _mesh(data: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = data
	add_child(node)
	return node


func start(leg: Channel) -> void:
	active = leg
	visible = active != null


func update(t: float, boat_x: float, reduced: bool) -> void:
	if not visible or not active:
		return
	var move_t := t * (.15 if reduced else 1.)
	var lights := active.style in ["pages", "rings"]
	for i in guides.size():
		guides[i].visible = lights
		guides[i].position.x = i * .91 - 11.38 - fposmod((active.index + active.phase) * Channel.WIDTH, .91)
	for slot in 4:
		var i := active.index + slot - 1
		var prop := hulls[slot]
		var rock := rocks[slot]
		var ring := foam[slot]
		prop.visible = false
		rock.visible = false
		ring.visible = false
		if i < 0 or i >= active.count:
			continue
		var w: Dictionary = active.waves[i]
		var x := boat_x + active.x_for(i)
		if x > 17.5 or x < -15.:
			continue
		var kind: String = "skip" if active.style == "ice" and not w.wanted else active.style
		var z: float = (w.lane - 1) * Channel.LANES if kind != "signal" else 0.
		var past := i < active.index or (i == active.index and active.resolved)
		var got_item: bool = past and active.last.get("row", -1) == i and active.last.caught > 0 and w.wanted
		var lift: float = clampf((active.index + active.phase - i - Channel.CROSS) * 4., 0., 1.) if got_item else 0.
		prop.visible = lift < .98 and (not past or x > boat_x - 4.)
		prop.mesh = prefabs[kind]
		prop.position = Vector3(x, (1.17 if w.high else .04) + .07 * sin(move_t * 3.42 + i) + lift * 1.48, z)
		prop.rotation.y = .195 * sin(move_t * 1.93 + i * 1.47)
		prop.rotation.z = .066 * sin(move_t * 2.26 + i)
		prop.scale = Vector3.ONE * (1. - lift * .97)
		ring.visible = prop.visible
		ring.position = Vector3(x, .132, z)
		ring.scale = Vector3.ONE * (.964 + .108 * sin(move_t * 3. + i))
		if lights:
			rock.visible = true
			rock.position = Vector3(x, .0, (w.rock - 1) * Channel.LANES)
