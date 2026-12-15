extends Node3D
## Three independent Fresnel lamps. The tower is visible from the title and
## boot sequence, falls dark in the first storm, then returns on the voyage home.
const Kit := preload("res://world/mesh_kit.gd")
const Harbour := preload("res://world/harbour.gd")
const CENTRES := [Vector3(.14, 8.51, -.99), Vector3(-3.82, 2.26, 2.55), Vector3(3.85, 2.25, 2.37)]
var bulbs: Array[MeshInstance3D] = []
var glass: Array[StandardMaterial3D] = []
var charge: float = 3.
var level: int = 3


func build(paint: ShaderMaterial) -> void:
	var brackets := Kit.new()
	for i in 3:
		var k := Kit.new()
		var p: Vector3 = CENTRES[i]
		if not i:
			k.cylinder(Vector3.ZERO, .655, .655, .943, Color("ffe284"), 12)
			k.cylinder(Vector3.ZERO, .659, .659, .536, Color("fffdea"), 12)
		else:
			brackets.cylinder(p + Vector3.DOWN * 1.01, .104, .083, 1.41, Harbour.INK, 9)
			brackets.cylinder(p + Vector3.DOWN * .514, .158, .159, .28, Harbour.BRASS, 9)
			brackets.cylinder(p + Vector3.DOWN * .31, .377, .282, .19, Harbour.INK, 9)
			brackets.cylinder(p + Vector3.UP * .319, .412, .137, .265, Harbour.RED, 8)
			brackets.oval(p + Vector3.UP * .505, Vector3.ONE * .084, Harbour.BRASS, 7, 5)
			brackets.cylinder(p, .273, .273, .52, Harbour.RAIL, 8)
			for j in 4:
				var angle := j * PI * .5 + PI * .25
				brackets.cylinder(
					p + Vector3(cos(angle) * .29, 0, sin(angle) * .29), .031, .03, .57, Harbour.INK, 5
				)
			k.cylinder(Vector3.ZERO, .285, .285, .50, Color("fff1a2"), 8)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		var bulb := k.place(self, material, "Lamp %d" % i, p)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bulbs.append(bulb)
		glass.append(material)
	brackets.place(self, paint, "Quay posts")


func set_level(n: int, instant := false) -> void:
	level = clampi(n, 0, 3)
	if instant or level == 0:
		charge = float(level)
	update(.0)


func strength(index: int) -> float:
	return smoothstep(.0, .48, charge - index)


func centre(index: int) -> Vector3:
	return bulbs[index].global_position


func update(dt: float) -> void:
	charge = move_toward(charge, float(level), dt * 1.73)
	for i in 3:
		bulbs[i].visible = charge > i
		if bulbs[i].visible:
			glass[i].albedo_color = Color("325266").lerp(Color.WHITE, strength(i))
