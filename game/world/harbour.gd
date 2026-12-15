extends RefCounted
## Static architecture, wharves and hand-dressed cliffs. Local y=0 is sea level.
const Kit := preload("res://world/mesh_kit.gd")
const RED := Color("eb5340")
const TOMATO := Color("c83a39")
const INK := Color("163750")
const RAIL := Color("255064")
const TEAL := Color("178688")
const SALT := Color("fff3cc")
const COPPER := Color("b75d36")
const BRASS := Color("fab13a")
const PINE := Color("1c8063")
const MINT := Color("6ec65a")
const WOOD := Color("b26b45")
const BARK := Color("684038")
const WHEAT := Color("ffdd91")
const ROCKS := [Color("867378"), Color("9b7f72"), Color("856f6b"), Color("655b64"), Color("635669")]
const LEAVES := [Color("7bbd32"), Color("40ac40"), Color("25894a"), Color("a5ce3e"), Color("29a768")]
const BOARDS := [Color("c67f49"), Color("b96842"), Color("de9459"), Color("dc8855")]
var k := Kit.new()
var rng := RandomNumberGenerator.new()


func _init(seed_number := 52) -> void:
	rng.seed = seed_number


func pick(items: Array) -> Color:
	return items[rng.randi() % items.size()]


func range_f(a: float, b: float) -> float:
	return rng.randf_range(a, b)


func lighthouse(at: Vector3, size: float = 1.0) -> void:
	k.push(at, Vector3.ZERO, Vector3.ONE * size)
	k.cylinder(Vector3(0, .13, 0), 1.48, 1.39, .26, INK, 20)
	k.cylinder(Vector3(0, .39, 0), 1.33, 1.26, .32, RAIL, 20)
	var base := .53
	for band in 5:
		var col := SALT if band % 2 == 0 else RED
		k.cylinder(Vector3(0, base + .455, 0), 1.21 - band * .097, 1.21 - (band + 1) * .097, .916, col, 20)
		base += .91
	k.push(Vector3.ZERO, Vector3(0, -.52, 0))
	k.box(Vector3(0, 1.07, 1.147), Vector3(.68, 1.27, .123), COPPER)
	k.box(Vector3(0, 1.02, 1.224), Vector3(.52, 1.13, .095), TEAL)
	k.rod(Vector3(0, 1.38, 1.19), Vector3(0, 1.38, 1.31), .118, BRASS, 10)
	k.box(Vector3(0, 1.86, 1.22), Vector3(.96, .12, .52), INK, Vector3(.17, 0, 0))
	k.box(Vector3(0, .41, 1.44), Vector3(1.03, .21, .46), RAIL)
	k.box(Vector3(0, .21, 1.67), Vector3(1.26, .21, .55), WOOD)
	k.pop()
	for band in 3:
		for i in 4:
			k.push(Vector3.ZERO, Vector3(0, -.24 + i * PI * .5 + (.5 if band == 1 else 0.), 0))
			var pos := Vector3(0, 2.08 + band * 1.08, 1.036 - band * .116)
			k.box(pos, Vector3(.36, .56, .095), INK, Vector3(-.10, 0, 0))
			k.box(pos + Vector3(0, 0, .06), Vector3(.205, .39, .045), WHEAT, Vector3(-.10, 0, 0))
			k.box(pos + Vector3(0, -.30, .08), Vector3(.45, .08, .22), RAIL)
			k.pop()
	k.cylinder(Vector3(0, 5.13, 0), .78, 1.13, .26, RAIL, 20)
	k.cylinder(Vector3(0, 5.32, 0), 1.2, 1.2, .16, INK, 20)
	k.cylinder(Vector3(0, 5.43, 0), 1.19, 1.19, .08, BRASS, 20)
	k.cylinder(Vector3(0, 5.58, 0), .74, .74, .28, INK, 16)
	for i in 16:
		var a := i * TAU / 16.
		k.cylinder(Vector3(1.08 * cos(a), 5.696, 1.08 * sin(a)), .032, .032, .51, RAIL, 5)
	k.torus(Vector3(0, 5.95, 0), 1.085, .045, INK, Vector3.ZERO, 16)
	k.cylinder(Vector3(0, 6.17, 0), .632, .632, 1., Color("1d4357"), 12)
	k.cylinder(Vector3(0, 6.2, 0), .65, .65, .56, Color("265272"), 12)
	for i in 8:
		var a := (i + .5) * TAU / 8.
		k.cylinder(Vector3(.68 * cos(a), 6.22, .68 * sin(a)), .048, .048, 1.02, INK, 5)
	k.cylinder(Vector3(0, 6.72, 0), .85, .89, .105, INK, 20)
	k.cylinder(Vector3(0, 6.87, 0), 1.07, .84, .225, RED, 20)
	k.cylinder(Vector3(0, 7.23, 0), .84, .19, .51, TOMATO, 20)
	k.cylinder(Vector3(0, 7.60, 0), .205, .09, .27, INK, 10)
	k.oval(Vector3(0, 7.77, 0), Vector3.ONE * .14, BRASS)
	k.cylinder(Vector3(0, 8.09, 0), .041, .025, .68, INK, 6)
	pennant(Vector3(0, 8.42, 0), 1.22, RED)
	k.pop()


func pennant(at: Vector3, span: float, col: Color) -> void:
	var v := Vector3(span * .51, span * .069, span * .15)
	var w := Vector3(span * .267, span * -.167, span * -.083)
	var down := Vector3.DOWN * span * .39
	k.quad(at, at + down, at + v + down, at + v, col)
	k.quad(at + v, at + v + down, at + down, at, col)
	k.tri(at + v, at + v + down, at + v + w * 1.94, col)
	k.tri(at + v + w * 1.94, at + v + down, at + v, col)


func cottage(at: Vector3, rotation: float, size: float, roof: Color, walls: Color = SALT) -> void:
	k.push(at, Vector3(0, rotation, 0), Vector3.ONE * size)
	k.box(Vector3(0, .14, 0), Vector3(2.3, .28, 1.98), RAIL)
	k.box(Vector3(0, .93, 0), Vector3(2.12, 1.56, 1.84), walls)
	k.box(Vector3(0, 1.65, 0), Vector3(2.35, .16, 2.03), BARK)
	for side in [-1, 1]:
		k.push(Vector3.ZERO, Vector3(0, PI if side == -1 else 0., 0))
		k.tri(Vector3(-1.04, 1.71, .92), Vector3(1.04, 1.71, .92), Vector3(0, 2.64, .92), walls)
		k.box(Vector3(.66, 1., .936), Vector3(.50, .66, .09), INK)
		k.box(Vector3(.66, 1., .995), Vector3(.37, .505, .04), WHEAT)
		k.box(Vector3(.66, .96, 1.02), Vector3(.45, .045, .03), BARK)
		k.box(Vector3(.66, .65, 1.04), Vector3(.62, .089, .28), COPPER)
		k.box(Vector3(-.26, .76, .95), Vector3(.75, 1.22, .09), BARK)
		k.box(Vector3(-.26, .725, 1.), Vector3(.57, 1.15, .06), TEAL)
		k.box(Vector3(-.26, 1.40, 1.17), Vector3(1.07, .1, .75), roof, Vector3(.19, 0, 0))
		k.box(Vector3(-.26, .17, 1.15), Vector3(.9, .17, .51), WOOD)
		k.box(Vector3(-.26, .067, 1.38), Vector3(1.06, .115, .42), BARK)
		k.rod(Vector3(0, 2.03, .91), Vector3(0, 2.03, 1.03), .198, INK, 10)
		k.rod(Vector3(0, 2.03, 1.), Vector3(0, 2.03, 1.05), .13, WHEAT, 10)
		for j in [-1, 1]:
			k.box(Vector3(j * 1.07, .90, .91), Vector3(.104, 1.68, .10), WOOD)
			k.box(Vector3(-1.071, .945, j * .375), Vector3(.084, .65, .47), INK)
			k.box(Vector3(-1.115, .945, j * .375), Vector3(.04, .52, .343), WHEAT)
		k.push(Vector3(.64, 2.13, 0), Vector3(0, 0, -.73))
		k.box(Vector3.ZERO, Vector3(1.84, .171, 2.49), roof)
		k.box(Vector3(0, -.045, 1.22), Vector3(1.85, .245, .17), walls)
		for j in 4:
			k.box(Vector3(-.67 + j * .446, .085, 0), Vector3(.071, .067, 2.3), roof.darkened(.11))
		k.pop()
		k.pop()
	k.box(Vector3(0, 2.785, 0), Vector3(.22, .158, 2.63), roof.lightened(.09))
	k.box(Vector3(.65, 2.52, -.61), Vector3(.37, .96, .40), COPPER)
	k.box(Vector3(.65, 3., -.61), Vector3(.51, .17, .51), BARK)
	k.pop()


func palm(base: Vector3, h: float, lean: Vector3, wind := .0) -> void:
	k.push(base, Vector3(0, wind, 0), Vector3.ONE * h)
	var p := Vector3.ZERO
	for i in 8:
		var t := (i + 1) / 8.
		var q := Vector3.UP * t + lean * t * t
		k.rod(p, q, .065 - i * .0035, BOARDS[(i + 1) % 4], 7, .057 - i * .0035)
		p = q
	for i in 10:
		var a := i * TAU * .382
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var bend := range_f(.15, .42)
		var length := range_f(.43, .62)
		var droop := .48 if i % 2 == 0 else .26
		var left := p
		var right := p
		var middle := p
		var col: Color = LEAVES[i % LEAVES.size()]
		for j in 5:
			var t := (j + 1) / 5.
			var top := p + d * length * t + Vector3.UP * (t * bend + .16 * sin(t * PI) - droop * t * t)
			var half := sin(t * PI) * .117
			var l := top + side * half - Vector3.UP * half * .48
			var r := top - side * half - Vector3.UP * half * .48
			k.quad(middle, left, l, top, col)
			k.quad(top, l, left, middle, col.darkened(.14))
			k.quad(middle, top, r, right, col.lightened(.06))
			k.quad(right, r, top, middle, col.darkened(.22))
			left = l
			right = r
			middle = top
	for i in 3:
		k.oval(p + Vector3(.07 * cos(i * 2.), -.07, .07 * sin(i * 2.)), Vector3(.061, .073, .061), BARK, 6, 4)
	k.pop()


func spruce(p: Vector3, h: float, icy: bool) -> void:
	k.push(p, Vector3.ZERO, Vector3.ONE * h)
	k.cylinder(Vector3(0, .22, 0), .061, .045, .44, BARK, 7)
	for i in 3:
		var r := .259 - i * .052
		var col := Color("487d83") if icy else Color("238157")
		k.cylinder(Vector3(0, .40 + i * .201, 0), r, 0, .56, col.lightened(i * .048), 8, i)
		if icy:
			k.cylinder(Vector3(0, .484 + i * .201, 0), r * .82, 0, .428, Color("d9fcf3"), 8, i)
	k.pop()


func pier(at: Vector3, angle: float, length: int, width := 2.0, light := true) -> void:
	k.push(at, Vector3(0, angle, 0))
	for i in length:
		k.box(Vector3(0, .485, i * .331), Vector3(width + range_f(-.064, .064), .14, .32), pick(BOARDS))
	for s in [-1.0, 1.0]:
		var x: float = (width * .5 - .098) * s
		k.box(Vector3(x, .34, (length - 1) * .165), Vector3(.19, .21, length * .33), BARK)
		var last := Vector3.ZERO
		for i in range(length - 1, -1, -5):
			var p := Vector3(x, .33, i * .331)
			k.cylinder(p, .125, .122, 1.21, BARK, 8)
			k.cylinder(p + Vector3.UP * .61, .127, .127, .026, WHEAT, 8)
			k.cylinder(p + Vector3.UP * .407, .134, .134, .12, WOOD, 8)
			if last != Vector3.ZERO:
				k.rope(last, p + Vector3.UP * .48, .142, .022, WHEAT, 6)
			elif light:
				k.cylinder(p + Vector3.UP * .91, .054, .049, .77, INK, 6)
				k.cylinder(p + Vector3.UP * 1.316, .159, .115, .33, Color("ffec86"), 6)
				k.cylinder(p + Vector3.UP * 1.54, .232, .051, .159, RAIL, 6)
			last = p + Vector3.UP * .48
	k.pop()


func barrel(pos: Vector3, size := 1.) -> void:
	k.push(pos, Vector3.ZERO, Vector3.ONE * size)
	k.cylinder(Vector3(0, .17, 0), .23, .26, .34, WOOD, 10)
	k.cylinder(Vector3(0, .51, 0), .26, .23, .34, COPPER, 10)
	k.cylinder(Vector3(0, .677, 0), .213, .213, .03, WHEAT, 10)
	for y in [.12, .54]:
		k.cylinder(Vector3(0, y, 0), .253, .253, .063, RAIL, 10)
	k.pop()


func crate(p: Vector3, size := 1., edge := WHEAT) -> void:
	k.push(p, Vector3.ZERO, Vector3.ONE * size)
	k.box(Vector3.ZERO, Vector3(.59, .59, .59), WOOD)
	for i in 4:
		k.push(Vector3.ZERO, Vector3(0, i * PI / 2., 0))
		k.box(Vector3(0, 0, .301), Vector3(.71, .073, .036), edge, Vector3(0, 0, .785))
		k.box(Vector3(.26, 0, .28), Vector3(.073, .61, .074), edge)
		for j in [-1, 1]:
			k.box(Vector3(0, j * .26, .28), Vector3(.6, .082, .068), edge)
		k.pop()
	k.pop()


func bunting(a: Vector3, b: Vector3, sag: float, flags: int) -> void:
	k.rope(a, b, sag, .018, BARK, 10)
	for i in flags:
		var f := (i + .5) / flags
		var p := a.lerp(b, f) + Vector3.DOWN * (4 * f * (1. - f) * sag)
		var side := (b - a) / flags * .32
		var bottom := p + Vector3(.096, -side.length() * 2.75, .125)
		var ink: Color = [RED, BRASS, TEAL, SALT][i % 4]
		k.tri(p - side, bottom, p + side, ink)
		k.tri(p + side, bottom, p - side, ink)


func bank(center: Vector3, radius: Vector2, top: float, snow: bool, cliff := false) -> void:
	k.push(center, Vector3.ZERO, Vector3(radius.x, 1, radius.y))
	var base_col := Color("91d0ed") if snow else (ROCKS[2] if cliff else Color("efb468"))
	var rim := Color("d2f8ff") if snow else (Color("84ba32") if cliff else Color("ffe29b"))
	k.cylinder(Vector3(0, top * .43 - .17, 0), 1.07, .93, top * .86 + .34, base_col, 19)
	k.cylinder(Vector3(0, top * .915, 0), .97, .865, top * .184 + .02, rim, 19)
	if not snow and not cliff:
		k.cylinder(Vector3(0, top - .037, 0), .778, .706, .18, Color("94c94a"), 18)
	k.pop()
	for i in 27 if cliff else 16:
		var a := i * TAU / (27 if cliff else 16) + range_f(-.11, .11)
		var r := Vector3(cos(a), 0, sin(a))
		var anchor := center + Vector3(radius.x * r.x, 0, radius.y * r.z)
		var h := top * range_f(.60, 1.)
		if cliff:
			var w := range_f(.38, .87)
			k.cylinder(
				anchor + Vector3.UP * h * .42 - r * .25,
				w * 1.21,
				w * .83,
				h * 1.1,
				pick(ROCKS) if not snow else base_col,
				7,
				a
			)
			k.cylinder(anchor + Vector3.UP * h * .96 - r * .25, w * .89, w * .72, .18, rim, 7, a)
		elif i % 4 == 0:
			k.oval(
				anchor - r * .14,
				Vector3(.66, .39, .56),
				pick(ROCKS) if not snow else base_col,
				7,
				4,
				Vector3(0, a, 0)
			)
	for i in 26:
		var a := i * TAU / 26.
		var p := center + Vector3(cos(a) * radius.x * .739, top, sin(a) * radius.y * .739)
		if not snow and (i % 6 < 4):
			var h := range_f(.19, .51)
			k.oval(p, Vector3(h * 1.2, h, h), pick(LEAVES), 7, 4)
			for j in 3:
				var q := p + Vector3(range_f(-h, h), h * .57, h * .47)
				k.oval(q, Vector3(.09, .115, .09), pick([SALT, BRASS, RED]), 5, 3)


func home() -> void:
	bank(Vector3.ZERO, Vector2(6.8, 4.27), .64, false)
	bank(Vector3(.21, 0, -.71), Vector2(2.65, 2.61), 2.32, false, true)
	lighthouse(Vector3(.14, 2.32, -.99))
	cottage(Vector3(-3.67, .64, .07), -.55, 1., RED)
	cottage(Vector3(3.73, .64, .23), -.84, 1.22, TEAL)
	cottage(Vector3(4.22, .64, -1.88), -.54, .94, RED, WHEAT)
	for i in 11:
		var f := i / 10.
		k.box(
			Vector3(-.77 - f * 1.3, 2.24 - f * 1.55, .99 + f * 1.87),
			Vector3(1., .26, .46),
			BOARDS[i % 4],
			Vector3(0, -.59, 0)
		)
	pier(Vector3(-2., 0, 3.), -.57, 9, 1.71)
	pier(Vector3(3.21, 0, 2.43), -.54, 11, 2.22)
	barrel(Vector3(1.58, .551, 4.01))
	barrel(Vector3(1.36, .551, 4.51), .84)
	crate(Vector3(2.72, .93, 4.66), 1.2)
	palm(Vector3(-5.4, .49, .88), 3.16, Vector3(-.28, 0, .05))
	palm(Vector3(-5., .5, -1.12), 4.216, Vector3(-.19, 0, -.10))
	palm(Vector3(5.3, .54, .48), 4.48, Vector3(.24, 0, 0))
	palm(Vector3(1.42, .61, 2.55), 2.66, Vector3(.32, 0, .06))
	for i in 4:
		var p := Vector3(-1.54 + i * 1.05, 2.34, 1.13)
		k.cylinder(p, .067, .061, 1.24, BARK, 6)
		if i:
			k.rope(p + Vector3.UP * .43, p + Vector3(-1.05, .43, 0), .15, .032, WHEAT, 5)
	bunting(Vector3(-4.11, 3.24, .62), Vector3(-.45, 4.08, .33), .77, 8)
	bunting(Vector3(.94, 4.11, .27), Vector3(3.25, 3.51, 1.13), .55, 6)
	for i in 23:
		var a := range_f(.48, 2.64)
		var p := Vector3(6. * cos(a), .086, 4. * sin(a))
		if 1.01 < a and a < 2.17:
			continue
		k.oval(p, Vector3(1.15, range_f(.45, .91), .73), pick(ROCKS), 6, 4)


# Region scenery. Each port has a silhouette that also identifies it from sea.
func wharf() -> void:
	bank(Vector3.ZERO, Vector2(7.9, 4.25), .68, false)
	k.cylinder(Vector3(1, 2.68, -1.), 1.38, .914, 4.13, SALT, 12)
	k.cylinder(Vector3(1, 5.14, -1.), 1.31, .13, .99, RED, 12)
	k.cylinder(Vector3(1, 4.72, -1.), 1.32, 1.32, .131, INK, 12)
	k.box(Vector3(1, 1.58, .26), Vector3(.85, 1.78, .22), TEAL)
	for i in 6:
		k.push(Vector3(1., 3.98, -1.), Vector3(0, TAU * i / 6. - .13, 0))
		k.box(Vector3(.0, -.18, 1.03), Vector3(.35, .7, .14), RAIL)
		k.box(Vector3(.0, -.18, 1.11), Vector3(.25, .56, .06), WHEAT)
		k.pop()
	pier(Vector3(-1.74, 0, 2.18), -.24, 15, 2.36)
	cottage(Vector3(-2.16, .71, .49), .2, 1.2, Color("207c98"), WHEAT)
	cottage(Vector3(4.23, .71, .1), -.56, 1.27, TOMATO)
	cottage(Vector3(-4.78, .69, -.4), .4, .91, RED)
	for i in 7:
		spruce(Vector3(2.15 * i - 6.32, .59, -1.92), range_f(3.5, 6.7), false)
	palm(Vector3(5.8, .68, 1.2), 4.4, Vector3(.32, 0, 0))
	palm(Vector3(-6.1, .68, 1.8), 3.3, Vector3(-.31, 0, 0))
	bunting(Vector3(-2.24, 3.85, 1.12), Vector3(1., 2.85, 1.5), .73, 9)
	for i in 4:
		barrel(Vector3(-2.3 - i * .2, .55, 3.14 + i * .76), 1.08)
	crate(Vector3(-1.8, .95, 5.67), 1.31)
	k.torus(Vector3(-1.82, .46, 6.98), .31, .095, RED, Vector3(PI / 2, 0, 0), 16, SALT)


func mill() -> void:
	for i in 4:
		k.push(Vector3.ZERO, Vector3(0, 0, PI * .5 * i))
		k.box(Vector3(.0, 1.58, .0), Vector3(.11, 3.22, .155), WOOD)
		k.box(Vector3(.19, 1.99, -.018), Vector3(.46, 2.11, .072), SALT)
		k.box(Vector3(.19, 2.84, .019), Vector3(.492, .32, .044), RED)
		for j in 6:
			k.box(Vector3(.18, 1.01 + j * .39, .031), Vector3(.51, .037, .05), COPPER)
		k.pop()
	k.rod(Vector3(0, 0, -1.28), Vector3(0, 0, .18), .235, RAIL, 12)
	k.rod(Vector3(0, 0, .16), Vector3(0, 0, .29), .16, BRASS, 12)


func warehouses() -> void:
	bank(Vector3.ZERO, Vector2(7.6, 3.93), .76, false)
	for i in 4:
		var x: float = 3.0 * i - 4.65
		cottage(
			Vector3(x, .75, -.42 + range_f(-.42, .63)),
			range_f(-.65, .35),
			range_f(.89, 1.28),
			[TEAL, RED, RAIL, TOMATO][i]
		)
		pier(Vector3(x, 0, 2.25), .0, 9, 1.74, i % 2 == 0)
		for j in 2:
			crate(Vector3(x + .315, .90, 3.61 + j * .69), 1.1)
			barrel(Vector3(x - .37, .53, 3.66 + j * .65))
		k.cylinder(Vector3(x, 2.71, 1.79), .085, .063, 4.21, BARK, 8)
		pennant(Vector3(x, 4.76, 1.79), 1., [RED, BRASS, MINT, SALT][i])
		if i:
			bunting(Vector3(x - 3., 4.23, 1.79), Vector3(x, 4.23, 1.79), .69, 8)
	for i in [-1, 1]:
		palm(Vector3(i * 6., .52, .35), 5.34, Vector3(i * .34, 0, 0))


func observatory() -> void:
	bank(Vector3.ZERO, Vector2(6.68, 4.17), .85, false)
	bank(Vector3(1.1, 0, -.69), Vector2(3.32, 2.11), 1.86, false, true)
	k.cylinder(Vector3(.6, 3.33, -.46), 2.15, 1.86, 3.02, TEAL, 16)
	k.cylinder(Vector3(.6, 4.86, -.46), 2.06, 2.06, .39, BRASS, 16)
	k.oval(Vector3(.6, 4.9, -.46), Vector3(1.98, 1.96, 1.98), Color("3b5179"), 18, 12)
	for i in 12:
		k.push(Vector3(.6, 3.38, -.46), Vector3(0, i * TAU / 12., 0))
		k.box(Vector3(.0, 0., 1.98), Vector3(.095, 2.67, .11), SALT)
		k.box(Vector3(.53, .72, 1.976), Vector3(.68, .69, .09), INK)
		k.box(Vector3(.53, .72, 2.02), Vector3(.56, .59, .06), WHEAT)
		k.pop()
	var p := Vector3(.6, 5.18, -.46)
	var dir := Vector3(-.68, .61, .36).normalized()
	k.rod(p, p + dir * 3.24, .47, INK, 12, .67)
	k.rod(p + dir * 3.11, p + dir * 3.48, .73, BRASS, 12)
	k.rod(p + dir * 3.4, p + dir * 3.54, .58, Color("86e6e6"), 12)
	k.rod(Vector3(.6, 3.44, 1.45), Vector3(.6, 3.44, 1.92), 1.1, BRASS, 24)
	k.rod(Vector3(.6, 3.44, 1.92), Vector3(.6, 3.44, 1.95), .96, SALT, 24)
	for i in 12:
		k.push(Vector3(.6, 3.44, 1.98), Vector3(0, 0, TAU * i / 12.))
		k.box(Vector3(.0, .81, 0), Vector3(.068, .146, .052), RAIL)
		k.pop()
	k.between(Vector3(.6, 3.44, 2), Vector3(.19, 3.85, 2), .095, .079, INK)
	k.between(Vector3(.6, 3.44, 2), Vector3(1.21, 3.74, 2), .089, .072, INK)
	cottage(Vector3(-3.46, .85, .61), .42, 1.32, TEAL)
	pier(Vector3(-.41, 0, 2.24), -.25, 12)
	for i in 9:
		spruce(Vector3(4. + i * .18, .86, range_f(-1.76, 1.2)), range_f(2.34, 5.4), false)


func frozen_cove() -> void:
	bank(Vector3.ZERO, Vector2(7.88, 4.29), .84, true)
	bank(Vector3(-2.7, .0, -.69), Vector2(2.6, 2.71), 1.72, true, true)
	cottage(Vector3(-2.14, 1.76, .05), .4, 1.26, Color("bbdfed"), RED)
	for i in 17:
		spruce(Vector3(range_f(-.61, 6.3), .78, range_f(-2.5, 1.01)), range_f(2.91, 6.), true)
	for i in 7:
		var p := Vector3(range_f(-7.2, 7.2), 0, range_f(-4.75, -2.9))
		var h := range_f(3.7, 9.27)
		k.cylinder(p + Vector3.UP * h * .48, 2.4, .36, h, Color("80bce3"), 6)
		k.cylinder(p + Vector3.UP * h * .855, .965, .154, h * .34, Color("dcf5ff"), 6)
	pier(Vector3(-1.93, 0, 1.73), -.37, 13)
	for i in 13:
		var p := Vector3(range_f(-7., 8.), .02, range_f(3.67, 6.))
		k.cylinder(p, range_f(.29, .98), range_f(.1, .86), .32, Color("c8fafa"), 7)


func brass_rig() -> void:
	bank(Vector3.ZERO, Vector2(6.61, 3.77), .80, false)
	for i in 6:
		var x: float = i * 2. - 5.
		var h := range_f(2.81, 6.8)
		k.cylinder(Vector3(x, h * .52, -1), .78, .55, h, RAIL, 9)
		k.cylinder(Vector3(x, h - .46, -1), .62, .59, .52, RED, 9)
		k.cylinder(Vector3(x, h, -1), .66, .76, .23, INK, 9)
	for i in [-1, 1]:
		k.cylinder(Vector3(i * 1.33, 2.401, .65), .31, .24, 3.42, COPPER, 9)
		cottage(Vector3(i * 3.69, .77, .96), -.48 * i, 1.11, RAIL, BRASS)
	pier(Vector3(0, 0, 2.), 0., 10)
	gloss(Vector3(0, 4.12, 1.2), 1.12)


func gloss(p: Vector3, size: float) -> void:
	k.push(p, Vector3.ZERO, Vector3.ONE * size)
	k.rod(Vector3(0, 0, -.23), Vector3(0, 0, .25), 2.3, INK, 24)
	k.rod(Vector3(0, 0, .25), Vector3(0, 0, .48), 2.081, BRASS, 24)
	k.rod(Vector3(0, 0, .48), Vector3(0, 0, .56), 1.73, SALT, 24)
	for i in 20:
		k.push(Vector3.ZERO, Vector3(0, 0, TAU * i / 20.))
		k.box(Vector3(0, 2.27, .11), Vector3(.44, .47, .66), BRASS)
		k.oval(Vector3(0, 1.91, .50), Vector3.ONE * .092, COPPER, 6, 4)
		if i < 6 or i > 14:
			k.box(Vector3(0, 1.52, .57), Vector3(.094, .25, .07), RED)
		k.pop()
	k.rod(Vector3(0, .41, .61), Vector3(1.27, .97, .61), .10, RED, 8, .044)
	k.rod(Vector3(0, .41, .57), Vector3(0, .41, .68), .23, INK, 12)
	for i in [-1, 1]:
		k.oval(Vector3(i * .61, -.25, .578), Vector3(.15, .28, .095), INK)
		k.box(Vector3(i * .65, .06, .68), Vector3(.75, .15, .11), INK, Vector3(.0, .0, .41 * i))
	k.box(Vector3(0, -.98, .62), Vector3(.86, .13, .12), INK)
	k.pop()
