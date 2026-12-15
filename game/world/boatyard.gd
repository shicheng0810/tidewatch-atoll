extends RefCounted
## Reuse static meshes when a player tries a different finish. Swaps only the
## authored hull, trim and rail swatches. Pixel, the log and cargo stay legible.
const Finishes := preload("res://core/collection.gd")
const Kit := preload("res://world/mesh_kit.gd")
const BRASS := Color("ffc045")
const NAVY := Color("102f48")
const WHITE := Color("fff5ce")
var variants: Dictionary = {}
var base: Array = []
var fittings: Array[MeshInstance3D] = []
var decoration := MeshInstance3D.new()
var material: Material
var escort := false
var active := -1


func attach(parent: Node3D, hull: MeshInstance3D, flag: MeshInstance3D, wheel: MeshInstance3D, twin: bool) -> void:
	fittings = [hull, flag, wheel]
	for node in fittings:
		base.append(node.mesh)
	material = base[0].surface_get_material(0)
	escort = twin
	parent.add_child(decoration)
	decoration.position = Vector3(1.827, .854, .0)
	decoration.name = "Figurehead"
	variants[0] = [base[0], base[1], base[2], null]
	show(0)


func tinted(mesh: ArrayMesh, id: int) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var shades: Array = Finishes.SWATCHES[id]
	var changes := {
		Color("14989d").to_rgba32(): shades[0],
		Color("de5b40").to_rgba32(): shades[1] if escort else shades[0],
		Color("ef4b33").to_rgba32(): shades[0] if escort else shades[1],
		Color("ffc34c").to_rgba32(): shades[2]
	}
	for i in colors.size():
		var c := colors[i].to_rgba32()
		if changes.has(c):
			colors[i] = changes[c]
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, material)
	return result


func show(id: int) -> void:
	if id == active or id < 0 or id >= Finishes.TITLES.size():
		return
	if not variants.has(id):
		var parts := []
		for model: ArrayMesh in base:
			parts.append(tinted(model, id))
		parts.append(figurehead(id))
		variants[id] = parts
	for i in fittings.size():
		fittings[i].mesh = variants[id][i]
	decoration.mesh = variants[id][3]
	decoration.visible = id != 0
	active = id


func figurehead(id: int) -> ArrayMesh:
	var k := Kit.new()
	var center := Vector3(0, .29, 0)
	k.cylinder(Vector3(0, .024, 0), .119, .107, .083, BRASS, 10)
	k.cylinder(Vector3(0, .101, 0), .056, .049, .148, NAVY, 9)
	match id:
		1:
			var coral := Color("f75d42")
			k.oval(center, Vector3(.257, .157, .116), coral, 10, 6, Vector3(0, 0, .32))
			k.oval(center - Vector3(.03, 0, 0), Vector3(.067, .169, .128), WHITE)
			for s in [-1, 1]:
				k.oval(center + Vector3(.137, .065, s * .084), Vector3.ONE * .036, NAVY)
				k.oval(
					center + Vector3(-.254, .08 * s - .08, 0),
					Vector3(.096, .057, .06),
					BRASS,
					7,
					5,
					Vector3(0, 0, -.61 * s)
				)
			k.oval(center + Vector3(.0, .153, 0), Vector3(.132, .056, .047), BRASS)
		Finishes.SURVEY:
			for i in 5:
				var scale: float = [1., .52, .66, .5, .68][i]
				k.push(Vector3(0, .076, 0), Vector3(.74 if i else .0, PI * .5 * i, .0), Vector3.ONE * scale)
				k.cylinder(Vector3(0, .17, 0), .047, .134, .33, Color("3277ce") if i % 2 else Color("50d7e4"), 6)
				k.cylinder(Vector3(0, .403, 0), .134, .0, .143, Color("b8f8fc"), 6)
				k.pop()
		Finishes.RUN:
			k.oval(center, Vector3(.17, .184, .14), Color("faad39"))
			k.rod(center + Vector3(.12, 0, 0), center + Vector3(.32, -.035, 0), .079, Color("ff6a2e"), 6, .009)
			for s in [-1, 1]:
				k.oval(center + Vector3(.085, .07, .099 * s), Vector3.ONE * .036, NAVY)
				for i in 4:
					var end := Vector3(-.24 - .052 * i, .46 - .083 * i, (.38 - .046 * i) * s)
					k.rod(center + Vector3(0, 0, s * .064), end, .086, BRASS if i % 2 == 1 else WHITE, 6, .023)
		Finishes.VOYAGE:
			k.cylinder(Vector3(0, .175, 0), .148, .122, .25, WHITE)
			k.cylinder(Vector3(0, .208, 0), .145, .135, .089, Color("f7492c"))
			k.cylinder(Vector3(0, .317, 0), .173, .173, .056, NAVY)
			k.cylinder(Vector3(0, .438, 0), .131, .126, .21, Color("ffdd91"), 8)
			k.cylinder(Vector3(0, .582, 0), .199, .03, .147, Color("f7492c"), 8)
			k.oval(Vector3(0, .662, 0), Vector3.ONE * .049, BRASS)
			for i in 4:
				k.cylinder(Vector3(.092, .435, .092).rotated(Vector3.UP, i * PI * .5), .014, .014, .207, NAVY, 6)
		Finishes.LAB:
			k.torus(center, .209, .036, BRASS, Vector3(PI / 2, 0, 0), 18)
			k.torus(center, .178, .019, Color("4aebce"), Vector3(PI / 2, 0, 0), 16)
			for i in 8:
				var ray := Vector3.UP.rotated(Vector3.FORWARD, TAU / 8. * i)
				k.rod(
					center,
					center + ray * (.288 if i % 2 == 0 else .176),
					.059,
					WHITE if i % 2 == 0 else BRASS,
					5,
					.005
				)
			k.oval(center, Vector3.ONE * .087, Color("0e7690"))
	return k.build(material)
