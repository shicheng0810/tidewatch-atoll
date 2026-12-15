extends Node3D
## One skiff in the moving lane. Hull points along +X, deck normal +Y.
const Harbour := preload("res://world/harbour.gd")
const Boatyard := preload("res://world/boatyard.gd")
const Kit := preload("res://world/mesh_kit.gd")
const AQUA := Color("14989d")
const DARK := Color("112e44")
const RIM := Color("ffc34c")
const WHITE := Color("fff2c7")
const RED := Color("ef4b33")
const WOOD := Color("b46a3d")
const GLASS := Color("43ead5")

var finish := Boatyard.new()

var deck := Node3D.new()
var bot := Node3D.new()
var ship_flag: Node3D
var eyes := Node3D.new()
var flipper := Node3D.new()
var cargo: Array[MeshInstance3D] = []
var speed := 0.0
var heave := 0.0
var bump := 0.0
var hop := 0.0
var jump_height := .66
var loading := [0., 0., 0.]
var crates := 0
var second := false
var world_material: Material


func build(material: Material, twin: bool) -> void:
	world_material = material
	second = twin
	add_child(deck)
	var h := Harbour.new()
	var k := h.k
	var gunwale := Color("de5b40") if twin else AQUA
	var contour := [
		Vector2(-1.54, -.54),
		Vector2(-.9, -.738),
		Vector2(.42, -.78),
		Vector2(1.21, -.531),
		Vector2(1.86, 0),
		Vector2(1.21, .531),
		Vector2(.42, .78),
		Vector2(-.9, .738),
		Vector2(-1.54, .54)
	]
	var hatches := [
		[-.33, .74, DARK],
		[.09, .952, RED],
		[.14, .975, WHITE],
		[.46, 1., gunwale],
		[.535, 1.03, DARK],
		[.60, 1.035, RIM]
	]
	var ring := []
	for band: Array in hatches:
		var coords := []
		for q: Vector2 in contour:
			var rise := .175 * pow(maxf(0, q.x - .48) / 1.38, 2) + (.069 if q.x < -1. else 0.)
			coords.append(Vector3(q.x * band[1], band[0] + rise, q.y * band[1]))
		for i in coords.size():
			if not ring.is_empty():
				k.quad(ring[i - 1], coords[i - 1], coords[i], ring[i], band[2])
		ring = coords
	for i in ring.size():
		k.tri(Vector3(0, .58, 0), ring[i], ring[i - 1], Harbour.BOARDS[i % 4])
	# Pilothouse and brass fittings.
	k.box(Vector3(-.51, .714, 0), Vector3(1.35, .285, 1.197), DARK)
	k.box(Vector3(-.51, .90, 0), Vector3(1.294, .276, 1.13), WHITE)
	k.box(Vector3(-.495, 1.249, 0), Vector3(1.217, .513, 1.075), Color("10506a"))
	for s in [-1., 1.]:
		for x in [-1.068, -.54, .079]:
			k.box(Vector3(x, 1.234, .534 * s), Vector3(.086, .558, .083), WHITE)
		for x in [-.807, -.235]:
			k.box(Vector3(x, 1.35, .54 * s), Vector3(.35, .044, .012), Color("90f7eb"), Vector3(0, 0, .16))
		for x in [-1.2, -.25, .53]:
			k.rod(Vector3(x, .343, s * .681), Vector3(x, .343, s * .79), .124, DARK, 10)
			k.rod(Vector3(x, .343, s * .789), Vector3(x, .343, s * .803), .088, WHITE, 10)
		k.torus(Vector3(-.753, .834, .666 * s), .238, .067, RED, Vector3(PI / 2, 0, 0), 16, WHITE)
		k.rope(Vector3(-1.42, .712, s * .57), Vector3(.762, .684, s * .704), .31, .021, WHITE, 12)
	k.box(Vector3(-.53, 1.518, 0), Vector3(1.496, .125, 1.38), DARK)
	k.box(Vector3(-.53, 1.598, 0), Vector3(1.528, .069, 1.404), gunwale)
	k.box(Vector3(-.53, 1.682, 0), Vector3(1.28, .105, 1.223), RIM)
	k.cylinder(Vector3(-.837, 1.99, 0), .184, .185, .614, DARK, 12)
	k.cylinder(Vector3(-.837, 2.09, 0), .19, .19, .128, RED, 12)
	k.cylinder(Vector3(-.837, 2.288, 0), .219, .219, .1, DARK, 12)
	k.cylinder(Vector3(-.17, 2.19, 0), .049, .03, 1.28, Harbour.BARK, 8)
	k.cylinder(Vector3(-.17, 2.25, 0), .063, .063, .105, WHITE, 7)
	k.oval(Vector3(-.17, 2.846, 0), Vector3.ONE * .073, RIM)
	k.rope(Vector3(-.17, 2.74, -.01), Vector3(1.59, .86, 0), .13, .017, Harbour.BARK, 9)
	h.bunting(Vector3(-.2, 2.635, .03), Vector3(-1.44, 1.01, .347), .26, 5)
	k.cylinder(Vector3(-1.44, .831, .347), .044, .044, .55, Harbour.BARK, 6)
	k.rod(Vector3(1.29, .689, 0), Vector3(2.07, .883, 0), .061, WOOD, 8)
	for s in [-1., 1.]:
		k.cylinder(Vector3(1.188, .81, .493 * s), .039, .039, .38, DARK, 6)
		k.rod(Vector3(1.188, .98, .493 * s), Vector3(1.77, .848, 0), .023, WHITE, 5)
	var hull := k.place(deck, material, "Spray and salt")
	h.k = Kit.new()
	h.k.push(Vector3.ZERO, Vector3(0, PI, 0))
	h.pennant(Vector3.ZERO, .69, RED if not twin else AQUA)
	h.k.pop()
	ship_flag = h.k.place(deck, material, "Burgee", Vector3(-.17, 2.755, 0.))
	deck.add_child(flipper)
	flipper.position = Vector3(-1.543, .227, 0.)
	var wheel := Kit.new()
	wheel.rod(Vector3(0, 0, -.57), Vector3(0, 0, .57), .111, DARK)
	for s in [-.48, .48]:
		wheel.torus(Vector3(0, 0, s), .361, .039, RED, Vector3(PI / 2, 0, 0), 12)
	for i in 8:
		wheel.push(Vector3.ZERO, Vector3(0, 0, TAU * i / 8.))
		wheel.box(Vector3(0, .294, 0), Vector3(.067, .18, .932), Harbour.COPPER)
		wheel.pop()
	var stern := wheel.place(flipper, material, "Sternwheel")
	finish.attach(deck, hull, ship_flag, stern, twin)
	deck.add_child(bot)
	bot.position = Vector3(.784, 1.325, .17)
	build_pixel()
	for i in 3:
		var c := Harbour.new()
		c.crate(Vector3.ZERO, .72, RIM)
		var crate := c.k.place(deck, material, "Freight%d" % i, Vector3(-.95 + .48 * i, .828, .737))
		crate.visible = false
		cargo.append(crate)


func build_pixel() -> void:
	var k := Kit.new()
	k.cylinder(Vector3(0, .0, 0), .44, .44, .58, GLASS, 12, PI / 12)
	for i in [-1., 1.]:
		k.cylinder(Vector3(0, i * .294, 0), .501, .501, .082, DARK, 12, PI / 12)
		k.cylinder(Vector3(0, i * .344, 0), .513, .513, .084, RIM, 12, PI / 12)
		k.box(Vector3(i * .433, 0, 0), Vector3(.046, .59, .096), DARK)
		k.oval(Vector3(i * .534, -.12, 0), Vector3(.108, .143, .11), RIM)
		k.oval(Vector3(i * .231, -.48, 0), Vector3(.091, .136, .091), GLASS)
	k.cylinder(Vector3(0, .437, 0), .506, .313, .14, RIM, 12, PI / 12)
	k.cylinder(Vector3(0, .536, 0), .225, .196, .08, WOOD, 12)
	k.cylinder(Vector3(0, -.424, 0), .30, .456, .11, DARK, 12)
	k.torus(Vector3(0, .677, 0), .14, .034, DARK, Vector3(PI / 2, 0, 0), 12)
	k.rod(Vector3(-.063, -.102, .434), Vector3(.0, -.141, .434), .023, DARK)
	k.rod(Vector3(.063, -.102, .434), Vector3(.0, -.141, .434), .023, DARK)
	k.place(bot, world_material, "Pixel")
	bot.add_child(eyes)
	eyes.position = Vector3(0, .025, .403)
	k = Kit.new()
	for s in [-1., 1.]:
		k.oval(Vector3(.163 * s, 0, .009), Vector3(.056, .092, .045), DARK, 9, 6)
		k.oval(Vector3(.169 * s - .013, .038, .054), Vector3.ONE * .016, Color.WHITE, 6, 4)
	k.place(eyes, world_material, "Blink")


func load_oil(n: int) -> void:
	crates = n
	for i in cargo.size():
		if not cargo[i].visible and i < n:
			loading[i] = .32
		cargo[i].visible = i < n


func animate(t: float, dt: float, squall: float, reduced: bool) -> void:
	var strength := .18 if reduced else 1.0
	var phase := t + (2.3 if second else .0)
	var wave := (.8 + squall + speed * .35) * strength
	bump = maxf(.0, bump - dt * 1.7)
	for i in cargo.size():
		if loading[i] > 0:
			loading[i] = maxf(.0, loading[i] - dt)
			var f: float = loading[i] / .32
			cargo[i].position.y = .828 + f * f * .62 * strength
			cargo[i].rotation.z = sin(f * PI) * .22 * strength
	deck.position.y = (
		sin(phase * 2.42) * .059 * wave - crates * .018 + heave + sin(hop * PI) * jump_height * strength
	)
	deck.rotation.x = .045 * sin(phase * 1.41) * wave + .12 * bump * sin(phase * 25.) * strength
	deck.rotation.z = .037 * cos(phase * 2.34) * wave + speed * .03 - sin(hop * TAU) * .11 * strength
	bot.position.y = 1.424 + .08 * sin(3.8 * phase) * strength
	bot.rotation.y = .26 + sin(phase * 1.7) * .19 * strength
	bot.rotation.z = .091 * sin(phase * 2.33) * strength
	eyes.scale.y = clampf(absf(fmod(phase, 3.61) - 1.45) * 16., .06, 1.)
	ship_flag.rotation.y = .18 * sin(phase * 7.) * strength
	flipper.rotation.z -= dt * (speed * 7.5 + .57) * strength
