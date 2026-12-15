extends Node3D

const Kit := preload("res://world/mesh_kit.gd")
const Harbour := preload("res://world/harbour.gd")
const Soundings := preload("res://world/soundings.gd")
const Survey := preload("res://core/survey.gd")
const Beacon := preload("res://world/beacon.gd")
const Vessel := preload("res://world/vessel.gd")
const Rival := preload("res://world/rival.gd")
const Markers := preload("res://world/markers.gd")
const Channel := preload("res://core/channel.gd")

var soundings: Soundings
var paint := ShaderMaterial.new()
var water := ShaderMaterial.new()
var air := ShaderMaterial.new()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var light := Environment.new()
var clock := 0.0
var frozen := false
var reduced := false
var reefs := PackedVector4Array()
var home := Vector3(5.98, 0, -2.79)
var beacon := Beacon.new()
var distant_shore: MeshInstance3D
var cold_shore: MeshInstance3D
var group_mode := false
var lantern_count := 3
var lamp_on := true
var rival := Rival.new()
var racing := false
var wave_progress := 0.
var race_margin := 0.
var closing := 0.
var race_elapsed := .0
var sailed := .0
var victory_push := 0.
var boat := Vessel.new()
var cloud_bank := Node3D.new()
var escort := Vessel.new()
var markers := Markers.new()
var ports: Array[Node3D] = []
var mill: MeshInstance3D
var course: Channel
var region := 0
var menu := true
var airborne
var spell := false
var yard := false
var yard_rotation := -.21
var twilight := 0.
var storm := 0.
var fog := 0.
var night_target := .0
var rain_target := .0
var mist_target := .0
var lit := false
var motion_time := 0.
var target_pose := Vector3.ZERO
var tilt := .224
var zoom := 22.
var focus := Vector3(.0, 3.95, .0)
var heading := -.21
var fog_colors := [
	Color("a6ddec"),
	Color("d5edec"),
	Color("a0ddec"),
	Color("ffd0a3"),
	Color("b2d8e9"),
	Color("708aab"),
	Color("899ad1")
]
var land_widths := [6.9, 8., 7.7, 6.8, 8., 6.8, 6.9]
var cold := .0


func _ready() -> void:
	paint.shader = preload("res://fx/paint.gdshader")
	water.shader = preload("res://fx/water.gdshader")
	air.shader = preload("res://fx/sky.gdshader")
	var environment := WorldEnvironment.new()
	environment.environment = light
	light.background_mode = Environment.BG_SKY
	light.sky = Sky.new()
	light.sky.sky_material = air
	light.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	light.sky.radiance_size = Sky.RADIANCE_SIZE_32
	light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	light.ambient_light_color = Color("b7ccff")
	light.ambient_light_energy = .565
	light.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	add_child(environment)
	sun.rotation_degrees = Vector3(-43, -55, 0)
	sun.light_color = Color("ffeed8")
	sun.light_energy = 1.06
	sun.shadow_enabled = true
	sun.shadow_opacity = .81
	sun.directional_shadow_max_distance = 46.
	sun.directional_shadow_blend_splits = true
	add_child(sun)
	add_child(camera)
	camera.far = 172.
	camera.near = .18
	camera.current = true
	look(Vector3(0., 3.95, 0.), 22., .224, 41.)
	var ocean := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(252, 174)
	plane.subdivide_width = 154
	plane.subdivide_depth = 128
	plane.material = water
	ocean.mesh = plane
	ocean.position.z = -51.
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)
	reefs.resize(8)
	reefs.fill(Vector4(150, 150, 1, 1))
	reefs[0] = Vector4(home.x, home.z, 6.91, 4.32)
	var h := Harbour.new()
	h.home()
	ports.append(h.k.place(self, paint, "Beacon Cay", home))
	for i in range(1, 6):
		ports.append(null)
	ports.append(ports[0])
	ports[0].add_child(beacon)
	beacon.build(paint)
	horizon()
	add_child(boat)
	boat.build(paint, false)
	boat.position = Vector3(0.87, 0, 5.20)
	boat.rotation.y = -.21
	boat.scale = Vector3.ONE * 1.26
	add_child(escort)
	escort.build(paint, true)
	escort.visible = false
	add_child(rival)
	rival.build(paint)
	add_child(markers)
	markers.setup(paint)
	target_pose = boat.position
	water.set_shader_parameter("coast", reefs)
	water.set_shader_parameter(
		"boat",
		PackedVector4Array([Vector4(0.87, 5.20, 1.26, .83), Vector4(100, 100, 1, 0), Vector4(100, 100, 1, 0)])
	)


func look(target: Vector3, distance: float, tilt: float, fov: float, yaw := 0.) -> void:
	camera.fov = fov
	camera.position = target + Vector3(0, sin(tilt), cos(tilt)).rotated(Vector3.UP, yaw) * distance
	camera.look_at(target)


func horizon() -> void:
	var scenery := Harbour.new(108)
	for i in 22:
		var p := Vector3(-67 + i * 6 + scenery.range_f(-2, 2), 0, scenery.range_f(-61, -37))
		var h := scenery.range_f(3., 10.) * (.62 + .38 * sin(i * .92))
		var r := scenery.range_f(4., 10.)
		var ink := scenery.pick([Color("33909b"), Color("4c7b94"), Color("3c857c")])
		scenery.k.cylinder(p + Vector3.UP * (h * .45 - .49), r, r * .325, h, ink, 7, i)
		scenery.k.oval(p + Vector3.UP * (h * .9 - .5), Vector3(r * .39, h * .21, r * .45), ink, 7, 4)
	for i in 8:
		var p := Vector3(-52 + i * 14, 0, scenery.range_f(-33, -18))
		var r := scenery.range_f(3., 7.)
		scenery.k.cylinder(p, r, r * .64, 1.1, Harbour.WHEAT, 10)
		scenery.k.cylinder(p + Vector3.UP * .42, r * .75, r * .56, .78, Harbour.PINE, 8)
		for j in 4:
			scenery.palm(
				p + Vector3(scenery.range_f(-r * .5, r * .5), .65, .39 * j),
				scenery.range_f(2., 4.3),
				Vector3(scenery.range_f(-.5, .42), 0, 0)
			)
	distant_shore = scenery.k.place(self, paint, "Sea stacks")
	scenery.k = Kit.new()
	for i in 24:
		var p := Vector3(-70 + i * 6., 0., scenery.range_f(-56, -26))
		var h := scenery.range_f(2., 11.)
		var size := scenery.range_f(3., 7.)
		scenery.k.cylinder(p + Vector3.UP * (h * .31 - .5), size, size * .43, h * .69, Color("81acc7"), 6, i)
		scenery.k.cylinder(p + Vector3.UP * (h * .82 - .55), size * .483, .18, h * .47, Color("e4faff"), 6, i)
	for i in 13:
		var p := Vector3(-44. + i * 7., 0., scenery.range_f(-25., -14.))
		var w := scenery.range_f(1.3, 3.4)
		scenery.k.oval(p, Vector3(w, .79, w * .89), Color("d4f6fc"), 6, 4)
		if i % 3 == 0:
			scenery.k.cylinder(p + Vector3.UP * 1.6, w * .8, .25, 3.26, Color("bceaff"), 5)
	cold_shore = scenery.k.place(self, paint, "Distant pack ice")
	cold_shore.visible = false
	add_child(cloud_bank)
	var k := Kit.new()
	for i in 15:
		var p := Vector3(-53 + i * 7.6, scenery.range_f(10., 21.), scenery.range_f(-44., -17.))
		for j in 7:
			var r := scenery.range_f(.88, 2.2)
			k.oval(p + Vector3(j * 1.72, r * .46, 2. * sin(j * 5.)), Vector3(r * 1.62, r, r), Color("fffaf0"), 9, 6)
		k.oval(p + Vector3(5.3, 0, 0), Vector3(8.23, .74, 2.98), Color("fffaf0"))
	var clouds := k.place(cloud_bank, paint, "Trade wind")
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func port(area: int) -> Node3D:
	if ports[area] == null:
		var h := Harbour.new(52 + area)
		match area:
			1:
				h.wharf()
			2:
				h.warehouses()
			3:
				h.observatory()
			4:
				h.frozen_cove()
			5:
				h.brass_rig()
		ports[area] = h.k.place(self, paint, "Shore" + str(area))
		if area == 1:
			h.k = Kit.new()
			h.mill()
			mill = h.k.place(ports[1], paint, "Clockwork vanes", Vector3(1, 3.99, .61))
	return ports[area]


func _coast(p: Vector3) -> void:
	ports[region].position = p
	reefs[0] = Vector4(p.x, p.z, land_widths[region], 4.26)
	water.set_shader_parameter("coast", reefs)


func stage(
	area: int,
	seats: int,
	rain: float = 0.,
	mist: float = 0.,
	night: float = 0.,
	sailing: Channel = null,
	title := false,
	end := false
) -> void:
	if soundings and soundings.active:
		soundings.stage(null, self)
		camera.set_perspective(41., .18, 172.)
	port(region).visible = false
	rival.visible = false
	boat.hop = .0
	if area != 5 or course or sailing or title:
		racing = false
	course = sailing
	region = area
	menu = title
	spell = false
	if airborne:
		airborne.visible = false
	water.set_shader_parameter("starlight", 0.)
	air.set_shader_parameter("aurora", 0.)
	yard = false
	group_mode = seats > 1
	lit = end or title or (area == 0 and lamp_on)
	distant_shore.visible = area != 4
	cold_shore.visible = area == 4
	beacon.set_level((maxi(1, lantern_count) if end else 3) if lit else 0, title or reduced)
	night_target = night
	rain_target = rain
	mist_target = mist
	cold = 1. if area == 4 else 0.
	escort.visible = seats >= 7 and not title
	markers.start(course)
	var stay := port(area)
	stay.visible = true
	boat.load_oil(0)
	escort.load_oil(0)
	if title:
		_coast(home)
		target_pose = Vector3(.87, 0, 5.20)
	elif course:
		_coast(Vector3(15., 0, -11.6))
		target_pose = Vector3(-4.25, 0., 0.)
	else:
		var returning := area in [0, 6]
		_coast(Vector3(5.97, 0, -6.63) if returning else Vector3(4.77, 0, -7.28))
		target_pose = Vector3(3.18 if escort.visible else 4., 0, 1.77)
		if group_mode:
			target_pose.z -= 1.18
			target_pose.x += .45
	if course or reduced:
		_frame(1.)


func enchant(welcome: bool) -> void:
	spell = true
	if welcome:
		night_target = .92
		twilight = .92
		if not airborne:
			airborne = preload("res://world/skyrays.gd").new()
			add_child(airborne)
		airborne.visible = true
	else:
		night_target = maxf(night_target, .48 if course else .30)
	water.set_shader_parameter("starlight", .86 if welcome else .61)
	air.set_shader_parameter("aurora", 1. if welcome else .72)


func paint_boats(id: int) -> void:
	boat.finish.show(id)
	escort.finish.show(id)


func visit_yard() -> void:
	stage(1, 1, .0, .0, .0, null, true)
	yard = true
	yard_rotation = -.21
	_coast(Vector3(-3.5, .0, -15.3))
	if reduced:
		_frame(1.)


func expedition(s: Survey) -> void:
	stage(2, s.crew, .0, .0, .0)
	port(region).visible = false
	if not soundings:
		soundings = Soundings.new()
		add_child(soundings)
		soundings.build(paint)
	soundings.stage(s, self)


func contest(day: int, crew_total: int, gloss_total: int, players: int, receipt: Dictionary) -> void:
	var initial := not racing
	racing = true
	rival.visible = true
	var lead: float = float(crew_total - gloss_total) / maxi(1, players)
	race_margin = tanh(lead * .176)
	wave_progress = (day % 6 + int(not receipt.is_empty())) / 6.
	if initial or reduced:
		closing = race_margin
		race_elapsed = wave_progress
		rival.position = Vector3(5., 0., -2.24)
		rival.scale = Vector3.ONE * .927
	if receipt:
		victory_push = 1.
		rival.kick = float(receipt.rival_delta < 0)
		boat.bump = float(receipt.delta < 0)
		escort.bump = boat.bump
	else:
		victory_push = .0
	if reduced:
		_frame(1.)


func freight(amounts: Array) -> void:
	var count := amounts.size()
	var split := ceili(count * .5) if escort.visible else count
	for ship in 2 if escort.visible else 1:
		var total := 0
		var n := 0
		for i in range(0 if not ship else split, split if not ship else count):
			total += maxi(0, amounts[i])
			n += 1
		var v := boat if not ship else escort
		v.load_oil(ceili(float(total) / maxi(n, 1)))


func weather(dt: float) -> void:
	var rate := 1. if reduced else (1. - exp(-dt * 3.9))
	storm = lerpf(storm, rain_target, rate)
	fog = lerpf(fog, mist_target, rate)
	twilight = lerpf(twilight, night_target, rate)
	var haze: Color = fog_colors[region]
	haze = haze.lerp(Color("536c8c"), storm * .94).lerp(Color("b9d7e5"), fog * .82).lerp(
		Color("2b3867"), twilight * .94
	)
	var top: Color = Color("168bd9").lerp(Color("75a7d2"), cold).lerp(Color("384567"), storm).lerp(
		Color("172249"), twilight
	)
	if spell:
		haze = haze.lerp(Color("7162af"), .45 if menu else .18)
		top = top.lerp(Color("17104c"), .92 if menu else .4)
	if region == 3:
		top = top.lerp(Color("9877b0"), .94)
	for mat in [paint, water]:
		mat.set_shader_parameter("haze", haze)
		mat.set_shader_parameter("mist", fog)
		mat.set_shader_parameter("night", twilight)
	water.set_shader_parameter("squall", storm)
	water.set_shader_parameter("shoal", Color("32decb").lerp(Color("9ad7f0"), cold))
	water.set_shader_parameter(
		"middle", Color("02b1ca").lerp(Color("479aca"), cold).lerp(Color("465da2"), storm * .64)
	)
	air.set_shader_parameter("zenith", top)
	air.set_shader_parameter("horizon", haze.lightened(.118 * (1. - twilight)))
	air.set_shader_parameter("night", twilight)
	air.set_shader_parameter("disc_visibility", clampf(1. - storm * 1.34 - fog, 0., 1.) * (.0 if menu else 1.))
	sun.light_energy = 1.06 - .43 * storm - .38 * twilight
	sun.light_color = (
		Color("ffeed8")
		. lerp(Color("a9bcff"), storm)
		. lerp(Color("fecc95"), .42 if region == 3 else .0)
		. lerp(Color("99baff"), twilight * .89)
	)
	light.ambient_light_color = Color("b7ccff").lerp(Color("637caa"), twilight)
	light.ambient_light_energy = .565 + .06 * storm


func _frame(dt: float) -> void:
	if soundings and soundings.active:
		soundings.update(self, dt)
		return
	var t := motion_time
	var ease := 1. if reduced or course else (1. - exp(-dt * 6.4))
	var at := Vector3(0., 3.95, 0.) if menu else Vector3(0., 2.62, .0)
	var dist := 22. if menu else 17.2
	var angle := .224 if menu else .305
	var size := 1.26 if menu else (1.04 if escort.visible else 1.49)
	var yaw: float = -.20 if menu else -.27
	var roll := 0.
	var speed := .30 if menu else .17
	if not menu and not course and region in [0, 6]:
		at.y = 3.83 if region == 6 else 3.49
		dist = 19.64
		angle = .224
		size *= 1.03
		if group_mode:
			target_pose.z = -.57 if escort.visible else .15
	if yard:
		at = Vector3(0., 2.39, .0)
		dist = 14.5
		angle = .26
		target_pose = Vector3(3.40, .0, .26)
		yaw = yard_rotation
		size = 1.92
		speed = .07
		water.set_shader_parameter("travel", .0)
	elif racing:
		ease = 1. if reduced else 1. - exp(-dt * 4.8)
		closing = lerpf(closing, race_margin, 1. if reduced else 1. - exp(-dt * 2.34))
		race_elapsed = lerpf(race_elapsed, wave_progress, 1. if reduced else 1. - exp(-dt * 2.1))
		victory_push = maxf(0., victory_push - dt * .89)
		at = Vector3(.0, 1.58, .0)
		dist = 19.6
		angle = .515
		yaw = -.054
		speed = .56 + victory_push * .68
		size = .757 if escort.visible else (1.02 if group_mode else 1.14)
		target_pose = Vector3(4.7 + closing * 1.26, 0., 3.62 if not group_mode else 2.99)
		if escort.visible:
			target_pose.x -= .42
			target_pose.z -= .99
		var opponent := Vector3(6.07 - closing * 1.69, .0, -3.01)
		rival.position = rival.position.lerp(opponent, ease)
		rival.rotation.y = yaw
		rival.speed = speed
		rival.animate(t, dt, storm, reduced)
		_coast(Vector3(17.41 - race_elapsed * 27., 0, -22.83))
		sailed += dt * speed * 3.56 * (.0 if reduced else 1.)
		water.set_shader_parameter("travel", sailed + race_elapsed * 14.)
	elif course:
		var prog: float = (course.index + course.phase) / course.count
		at = Vector3(.0, .563, .0)
		dist = 17.45
		angle = .72
		target_pose.x = -4.21
		target_pose.z = (course.position - 1.) * Channel.LANES
		yaw = (course.position - course.selected) * .31
		roll = yaw * .4
		size = .807 if escort.visible else 1.
		speed = 1.
		_coast(Vector3(14.8 - prog * 21.8, 0, -11.96))
		water.set_shader_parameter("travel", (course.index + course.phase) * Channel.WIDTH)
		markers.update(t, target_pose.x, reduced)
		boat.hop = course.jump
		boat.jump_height = 1.18 if course.raised_at >= .0 else .66
	else:
		boat.hop = .0
		water.set_shader_parameter("travel", .0)
		if not reduced:
			at.x += .17 * sin(t * .233)
			at.y += .074 * sin(t * .42)
	focus = focus.lerp(at, ease)
	tilt = lerpf(tilt, angle, ease)
	zoom = lerpf(zoom, dist, ease)
	look(focus, zoom, tilt, 41.)
	heading = lerpf(heading, yaw, 1. - exp(-dt * 11.) if not reduced else 1.)
	var track := PackedVector4Array(
		[Vector4(100., 100., 1., 0.), Vector4(100., 100., 1., 0.), Vector4(100., 100., 1., 0.)]
	)
	if racing:
		track[2] = Vector4(rival.position.x, rival.position.z, 1.19, speed)
	for ship in 2 if escort.visible else 1:
		var v := boat if ship == 0 else escort
		var pos := target_pose
		if escort.visible:
			if racing:
				pos += Vector3(1.8, .0, -.68) if ship else Vector3(-.47, .0, 1.18)
			elif course:
				pos += Vector3(-.44, 0., -1.08) if ship else Vector3(.18, 0., 1.08)
			else:
				pos += Vector3(2.18, 0., -1.58) if ship else Vector3(-.37, 0., .99)
		if menu and not yard and not reduced:
			pos.x += .223 * cos(t * .34)
		v.position = v.position.lerp(pos, ease)
		v.rotation.y = heading
		v.rotation.x = roll
		v.speed = speed
		v.scale = v.scale.lerp(Vector3.ONE * size, ease)
		v.animate(t, dt, storm, reduced)
		track[ship] = Vector4(v.position.x, v.position.z, v.scale.x, speed)
	water.set_shader_parameter("boat", track)
	water.set_shader_parameter("wake_dir", Vector2(cos(-heading), sin(-heading)))


func _process(delta: float) -> void:
	if frozen:
		return
	clock += delta
	motion_time += delta * (.12 if reduced else 1.)
	weather(delta)
	if beacon.is_visible_in_tree():
		beacon.update(delta)
		var origin := beacon.centre(0)
		var energy := beacon.strength(0) * twilight
		water.set_shader_parameter("lantern", Vector3(origin.x, origin.z, energy))
		paint.set_shader_parameter("lit", energy)
	else:
		water.set_shader_parameter("lantern", Vector3.ZERO)
		paint.set_shader_parameter("lit", .0)
	_frame(delta)
	if airborne and airborne.visible:
		airborne.soar(self)
	water.set_shader_parameter("clock", motion_time)
	air.set_shader_parameter("clock", motion_time)
	cloud_bank.position.x = sin(motion_time * .036) * 5.1
	if mill and mill.is_visible_in_tree():
		mill.rotation.z = -motion_time * .285
