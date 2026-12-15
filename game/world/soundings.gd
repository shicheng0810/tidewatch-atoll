extends Node3D
## A miniature archipelago on the same sea as the campaign. World XZ maps
## one-to-one to pilot space. The windward half of the chart is in winter.
const SkyRays := preload("res://world/skyrays.gd")
const Inquiry := preload("res://core/inquiry.gd")
const Harbour := preload("res://world/harbour.gd")
const Kit := preload("res://world/mesh_kit.gd")
const Survey := preload("res://core/survey.gd")
const Pilot := preload("res://core/pilot.gd")
const FLAGS := [Color("fc7357"), Color("63efd3"), Color("ffcd47")]
const NAVY := Color("163750")
const SAND := Color("fff5c2")
var stations: Array[MeshInstance3D] = []
var reefs := PackedVector4Array()
var active: Survey
var rays: SkyRays


func build(paint: Material) -> void:
	var h := Harbour.new(441)
	for i in 2:
		var r: Vector3 = Pilot.REEFS[i]
		reefs.append(Vector4(r.x, r.y, r.z, r.z))
		h.k.push(Vector3(r.x, 0, r.y))
		h.bank(Vector3.ZERO, Vector2.ONE * r.z, .55, i == 1)
		if i == 0:
			h.cottage(Vector3(-.41, .56, .13), -.44, .55, Harbour.RED)
			h.palm(Vector3(.51, .49, -.70), 2.15, Vector3(.31, 0, -.12))
			h.palm(Vector3(.78, .49, .28), 1.21, Vector3(.28, 0, .27))
			h.barrel(Vector3(.35, .65, 1.), .46)
		else:
			h.spruce(Vector3(-.69, .55, -.27), 2.51, true)
			h.spruce(Vector3(-.92, .55, .42), 1.53, true)
			h.cottage(Vector3(.37, .55, -.13), .27, .51, Harbour.TEAL)
			h.crate(Vector3(.33, .78, .78), .59)
		for j in 6:
			var a := TAU * j / 6.
			var p := Vector3(cos(a) * r.z, .09, sin(a) * r.z)
			h.k.oval(p, Vector3(.46, .33, .39), h.pick(Harbour.ROCKS), 6, 4)
		h.k.pop()
	for side in [-1., 1.]:
		for edge in 3:
			var x: float = side * [14.5, 17.04, 15.65][edge]
			var z: float = [-8.02, .47, 8.26][edge]
			var cold: bool = side > 0.
			h.bank(Vector3(x, 0, z), Vector2(3.25, 3.27), .62, cold)
			reefs.append(Vector4(x, z, 3.25, 3.27))
			for j in 4:
				var p := Vector3(x + h.range_f(-1.52, 1.41), .6, z + h.range_f(-2.09, 2.1))
				if cold:
					h.spruce(p, h.range_f(1.71, 3.37), true)
				else:
					h.palm(p, h.range_f(1.72, 3.1), Vector3(h.range_f(-.32, .28), 0, .12))
			if edge == 0:
				h.cottage(
					Vector3(x - side * 1.3, .62, z + 1.22), -side * .64, .82, Harbour.TEAL if cold else Harbour.RED
				)
			for j in 11:
				var a := j / 11. * TAU
				var p := Vector3(x + 3.21 * cos(a), .04, z + 3.08 * sin(a))
				h.k.oval(p, Vector3(.83, .48, .77), Color("bfedfb") if cold else h.pick(Harbour.ROCKS), 7, 4)
	for i in 27:
		var x := i - 13.
		for side in [-1., 1.]:
			var p := Vector3(x, 0, side * h.range_f(9.38, 12.01))
			var s := h.range_f(.68, 1.57)
			h.k.oval(p, Vector3(s, .57, s * .84), Color("bce8f4") if x > 0. else h.pick(Harbour.ROCKS), 6, 4)
	h.k.place(self, paint, "Crosswind Sound")
	for i in 3:
		h.k = Kit.new()
		var k := h.k
		k.cylinder(Vector3.ZERO, .75, .68, .52, NAVY, 12)
		k.cylinder(Vector3(0, .31, 0), .69, .48, .18, FLAGS[i], 12)
		k.cylinder(Vector3(0, .43, 0), .5, .37, .14, SAND, 12)
		k.cylinder(Vector3(0, .94, 0), .15, .15, 1.05, NAVY, 8)
		k.cylinder(Vector3(0, .84, 0), .156, .156, .32, FLAGS[i], 8)
		k.cylinder(Vector3(0, 1.42, 0), .27, .33, .15, NAVY, 8)
		k.oval(Vector3(0, 1.63, .0), Vector3.ONE * .286, FLAGS[i], 9, 5)
		var node := k.place(self, paint, "Station %d" % i)
		stations.append(node)
	visible = false


func stage(s: Survey, sea) -> void:
	active = s
	var magical := s is Inquiry
	sea.water.set_shader_parameter("starlight", 1. if magical else 0.)
	if magical:
		if not rays:
			rays = SkyRays.new()
			add_child(rays)
		sea.night_target = .73
	if rays:
		rays.visible = magical
	visible = s != null
	if not active:
		return
	sea.camera.set_orthogonal(18.4, .1, 180.)
	var tilt := .903
	sea.camera.position = Vector3(0, sin(tilt), cos(tilt)) * 24.
	sea.camera.look_at(Vector3.ZERO)
	sea.water.set_shader_parameter("coast", reefs)
	sea.water.set_shader_parameter("travel", .0)
	sea.escort.visible = active.crew >= 7
	update(sea, .0)


func update(sea, dt: float) -> void:
	var t: float = sea.motion_time
	if rays and rays.visible:
		rays.swim(sea, active)
	var pilot := active.pilot
	var h := pilot.heading
	var wake := PackedVector4Array()
	for i in 2:
		if i and not sea.escort.visible:
			wake.append(Vector4(100, 100, 1, 0))
			continue
		var vessel = sea.boat if not i else sea.escort
		var p := pilot.pos
		var scale_factor := .76 if not i else .52
		if i:
			var tail: Vector2 = Vector2(-1.88, .87).rotated(-h)
			if not Pilot.water(p + tail):
				tail = Vector2(-1.88, -.87).rotated(-h)
			if not Pilot.water(p + tail):
				tail = Vector2(.0, 1.32 if p.y < .0 else -1.32)
			p += tail
		vessel.position = Vector3(p.x, 0, p.y)
		vessel.rotation.y = h
		vessel.rotation.x = 0.
		vessel.scale = Vector3.ONE * scale_factor
		vessel.speed = .19 + pilot.moving * .83
		vessel.animate(t, dt, sea.storm, sea.reduced)
		# Keep Pixel looking toward the class, even when the bow points north.
		vessel.bot.rotation.y = -h + .11
		wake.append(Vector4(p.x, p.y, scale_factor, vessel.speed))
	wake.append(Vector4(100, 100, 1, 0))
	sea.water.set_shader_parameter("boat", wake)
	sea.water.set_shader_parameter("wake_dir", Vector2(cos(-h), sin(-h)))
	for i in 3:
		var node := stations[i]
		var p: Vector2 = active.positions[i]
		node.position = Vector3(p.x, .078 + .084 * sin(t * 2.74 + i * 1.53), p.y)
		node.rotation.z = sin(t * 2.12 + i * 2.) * .076
		node.visible = active.phase == "sail" or active.phase == "brief" or i == active.chosen
