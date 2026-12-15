extends RefCounted
## Low-poly model builder. A whole island or boat hull shares one draw call.
## Colour values are authored in sRGB. CCW modelling coordinates are converted
## once at the triangle boundary to Godot's clockwise front-face convention.
var points := PackedVector3Array()
var colors := PackedColorArray()
var normals := PackedVector3Array()
var pose := Transform3D.IDENTITY
var stack: Array[Transform3D] = []


func push(at: Vector3, angles := Vector3.ZERO, sizes := Vector3.ONE) -> void:
	stack.append(pose)
	pose *= Transform3D(Basis.from_euler(angles) * Basis.from_scale(sizes), at)


func pop() -> void:
	pose = stack.pop_back()


func tri(a: Vector3, b: Vector3, c: Vector3, ink: Color) -> void:
	var p := pose * a
	var q := pose * b
	var r := pose * c
	var n := (q - p).cross(r - p).normalized()
	if n.length_squared() < 0.01:
		return
	points.append(p)
	points.append(r)
	points.append(q)
	for i in 3:
		colors.append(ink)
		normals.append(n)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: Color) -> void:
	tri(a, b, c, ink)
	tri(a, c, d, ink)


func box(at: Vector3, size: Vector3, ink: Color, euler := Vector3.ZERO) -> void:
	var b := Basis.from_euler(euler)
	var x := b.x * size.x * 0.5
	var y := b.y * size.y * 0.5
	var z := b.z * size.z * 0.5
	for s in [-1.0, 1.0]:
		var p: Vector3 = at + z * s
		var h: Vector3 = x * s
		quad(p - h - y, p + h - y, p + h + y, p - h + y, ink)
		p = at + h
		var l: Vector3 = z * s
		quad(p + l - y, p - l - y, p - l + y, p + l + y, ink)
		p = at + y * s
		quad(p - h + z, p + h + z, p + h - z, p - h - z, ink)


func between(p: Vector3, q: Vector3, width: float, depth: float, ink: Color) -> void:
	var delta := q - p
	if delta.length_squared() > 0.000001:
		box(
			(p + q) * 0.5,
			Vector3(width, delta.length(), depth),
			ink,
			Quaternion(Vector3.UP, delta.normalized()).get_euler()
		)


func cylinder(at: Vector3, bottom: float, top: float, height: float, ink: Color, sides := 12, phase := 0.0) -> void:
	var y := Vector3.UP * height * 0.5
	var r := Vector3(cos(phase), 0, sin(phase))
	for i in sides:
		var a := phase + (i + 1) * TAU / sides
		var t := Vector3(cos(a), 0, sin(a))
		quad(at - y + r * bottom, at + y + r * top, at + y + t * top, at - y + t * bottom, ink)
		if top > 0.0:
			tri(at + y, at + y + t * top, at + y + r * top, ink)
		if bottom > 0.0:
			tri(at - y, at - y + r * bottom, at - y + t * bottom, ink)
		r = t


func rod(p: Vector3, q: Vector3, width: float, ink: Color, sides := 6, end_width := -1.0) -> void:
	var delta := q - p
	if delta.length_squared() < 0.000001:
		return
	push((p + q) * 0.5, Quaternion(Vector3.UP, delta.normalized()).get_euler())
	cylinder(Vector3.ZERO, width, width if end_width < 0.0 else end_width, delta.length(), ink, sides)
	pop()


func oval(at: Vector3, r: Vector3, ink: Color, sides := 8, steps := 5, lean := Vector3.ZERO) -> void:
	push(at, lean, r)
	var row := PackedVector3Array()
	for j in steps + 1:
		var v := j * PI / steps
		var layer := PackedVector3Array()
		for i in sides:
			var a := (i + 0.5 * (j % 2)) * TAU / sides
			layer.append(Vector3(sin(v) * cos(a), -cos(v), sin(v) * sin(a)))
		if j:
			for i in sides:
				var k := (i + 1) % sides
				if j % 2:
					tri(row[i], layer[i], row[k], ink)
					tri(row[k], layer[i], layer[k], ink)
				else:
					tri(row[i], layer[i], layer[k], ink)
					tri(row[i], layer[k], row[k], ink)
		row = layer
	pop()


func torus(
	at: Vector3,
	radius: float,
	tube: float,
	ink: Color,
	rotation := Vector3.ZERO,
	sides := 18,
	accent := Color.TRANSPARENT
) -> void:
	push(at, rotation)
	for i in sides:
		var a := i * TAU / sides
		var b := (i + 1) * TAU / sides
		var r := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		var col := accent if accent.a > 0.0 and i % 4 == 0 else ink
		for j in 6:
			var v := j * TAU / 6.0
			var w := (j + 1) * TAU / 6.0
			var lo := radius + tube * cos(v)
			var hi := radius + tube * cos(w)
			var low := Vector3.UP * tube * sin(v)
			var high := Vector3.UP * tube * sin(w)
			quad(r * lo + low, r * hi + high, q * hi + high, q * lo + low, col)
	pop()


func rope(a: Vector3, b: Vector3, sag: float, width: float, col: Color, sections := 8) -> void:
	var last := a
	for i in sections:
		var t := float(i + 1) / sections
		var p := a.lerp(b, t) + Vector3.DOWN * (4 * t * (1 - t) * sag)
		rod(last, p, width, col, 4)
		last = p


func build(material: Material) -> ArrayMesh:
	assert(stack.is_empty())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, material)
	return m


func place(parent: Node, material: Material, label: String, location := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = build(material)
	m.name = label
	m.position = location
	parent.add_child(m)
	return m
