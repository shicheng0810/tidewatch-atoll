extends Node3D
## GLOSS's brass paddle steamer. Its cargo and heading follow the rival's
## public strategy. Its position depends only on the two settled race totals.
const Harbour := preload("res://world/harbour.gd")
const Kit := preload("res://world/mesh_kit.gd")
const D := Color("183250")
const PLATE := Color("f29932")
const EDGE := Color("ffcc51")
const PLUM := Color("703657")
const CRIMSON := Color("e34336")
const PALE := Color("fff4c6")
var deck := Node3D.new()
var wheels := Node3D.new()
var dial := Node3D.new()
var speed := .66
var happy := true
var kick := .0


func build(material: ShaderMaterial) -> void:
	add_child(deck)
	deck.add_child(wheels)
	deck.add_child(dial)
	var h := Harbour.new(33)
	var k := h.k
	var contour := [
		Vector2(-1.92, -.58),
		Vector2(-1.32, -.83),
		Vector2(.73, -.79),
		Vector2(1.59, -.58),
		Vector2(2.36, 0),
		Vector2(1.59, .58),
		Vector2(.73, .79),
		Vector2(-1.32, .83),
		Vector2(-1.92, .58)
	]
	var shell := []
	for band in [
		[-.35, .76, PLUM], [.12, 1., D], [.29, 1.02, CRIMSON], [.66, 1., PLATE], [.74, 1.021, PALE], [.86, 1.05, D]
	]:
		var ring := []
		for v in contour:
			var rise := maxf(.0, v.x - .71) * .213
			ring.append(Vector3(v.x * band[1], band[0] + rise, v.y * band[1]))
		if not shell.is_empty():
			for j in ring.size():
				k.quad(shell[j - 1], ring[j - 1], ring[j], shell[j], band[2])
		shell = ring
	for j in shell.size():
		k.tri(Vector3(.0, .85, .0), shell[j], shell[j - 1], Harbour.BOARDS[j % 4])
	k.box(Vector3(-.86, 1.21, .0), Vector3(1.54, .74, 1.30), PLUM)
	k.box(Vector3(-.86, 1.58, .0), Vector3(1.73, .12, 1.51), D)
	k.box(Vector3(-.86, 1.714, .0), Vector3(1.54, .172, 1.33), PLATE)
	for i in 3:
		h.crate(Vector3(-1.47 + i * .564, 1.202, .64), .847, EDGE)
	for j in 2:
		var x: float = -1.29 + j * .62
		k.cylinder(Vector3(x, 2., -.27), .182, .226, .8, D, 10)
		k.cylinder(Vector3(x, 2.25, -.27), .227, .242, .185, CRIMSON, 10)
		k.cylinder(Vector3(x, 2.44, -.27), .245, .284, .202, D, 10)
		k.cylinder(Vector3(x, 2.554, -.27), .287, .293, .071, EDGE, 10)
	for s in [-1., 1.]:
		for i in 5:
			var x := i * .54 - 1.54
			var p: Vector3 = Vector3(x, .493, .826 * s)
			k.rod(p, p + Vector3.BACK * .051 * s, .108, D, 9)
			k.rod(p + Vector3.BACK * .05 * s, p + Vector3.BACK * .075 * s, .065, EDGE, 8)
		k.rod(Vector3(.24, .58, s * .746), Vector3(.24, .58, s * 1.03), .26, D, 10)
	k.cylinder(Vector3(1., 1.34, 0), .41, .29, .72, D, 10)
	k.box(Vector3(1.31, 1.23, 0), Vector3(1., .113, .73), CRIMSON, Vector3(0, 0, .24))
	k.oval(Vector3(2.29, 1.27, 0), Vector3.ONE * .146, EDGE, 6, 4)
	k.place(deck, material, "Brass boiler")
	h.k = Kit.new()
	h.gloss(Vector3.ZERO, .403)
	h.k.place(dial, material, "GLOSS")
	dial.position = Vector3(1.01, 2.13, .0)
	dial.rotation.y = .11
	wheels.position = Vector3(.24, .58, .0)
	k = Kit.new()
	for s in [-1., 1.]:
		var core: Vector3 = Vector3(.0, .0, s * 1.046)
		k.rod(core, core + Vector3.BACK * s * .097, .183, EDGE, 9)
		k.torus(core, .647, .091, PLUM, Vector3(PI / 2, 0, 0), 12)
		for i in 10:
			k.push(core, Vector3(0, 0, TAU * i * .1))
			k.box(Vector3(0, .703, 0), Vector3(.21, .184, .38), PLATE)
			k.box(Vector3(0, .35, 0), Vector3(.12, .615, .109), EDGE)
			k.pop()
	k.place(wheels, material, "Twin paddles")
	visible = false


func animate(t: float, dt: float, storm: float, reduced: bool) -> void:
	var strength := .0 if reduced else 1.
	var wave: float = strength * (.93 + .68 * storm)
	kick = maxf(.0, kick - dt * 1.25)
	deck.position.y = sin(t * 2.154 + 2.49) * .083 * wave
	deck.rotation.z = cos(t * 1.86) * .039 * wave - .13 * kick * strength
	deck.rotation.x = sin(t * 3.) * .037 * wave
	wheels.rotation.z -= dt * speed * 4.28 * strength
	dial.rotation.z = sin(t * 3.13) * .074 * wave + sin(t * 14.) * kick * .20 * strength
	dial.position.y = 2.08 + sin(t * 3.18) * .06 * strength - .20 * kick
	dial.rotation.y = .084 + sin(t * .92) * .156 * strength
