extends Control
## Weather and optical effects go between the diorama and the interactive deck.
## All emitter origins are projected from actual meshes, including during travel.
const Sea := preload("res://world/sea.gd")
const PAPER := Color("fffdea")
const GOLD := Color("ffce62")
const COLD := Color("c8eeff")
var sea: Sea
var host
var glow := GradientTexture2D.new()
var seeds: PackedVector4Array
var dots: PackedVector2Array
var t := .0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0., .19, .36, .64, 1.])
	g.colors = PackedColorArray(
		[Color.WHITE, Color(1, 1, 1, .74), Color(1, 1, 1, .38), Color(1, 1, 1, .106), Color(1, 1, 1, 0)]
	)
	glow.gradient = g
	glow.width = 256
	glow.height = 256
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(.5, .5)
	glow.fill_to = Vector2(.5, 1.)
	var rng := RandomNumberGenerator.new()
	rng.seed = 482282
	for i in 260:
		seeds.append(Vector4(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	for i in 112:
		dots.append(Vector2(rng.randf() * 1610., rng.randf() * 315.))


func _process(_delta: float) -> void:
	if sea and not sea.frozen:
		queue_redraw()


func _draw() -> void:
	if not sea or not sea.camera.is_inside_tree():
		return
	t = sea.motion_time
	if host.screen == "survey" and host.field == host.radio:
		lagoon()
	if sea.spell and sea.menu:
		starflight()
	if sea.beacon.is_visible_in_tree():
		shine()
	if not sea.reduced:
		if host.screen != "survey" and not sea.course and sea.cold < .01 and sea.twilight < .1 and sea.storm < .35:
			gulls()
		exhaust(sea.boat)
		if sea.escort.visible:
			exhaust(sea.escort)
		if sea.racing:
			exhaust(sea.rival)
		if sea.course:
			foam()
		if sea.cold > .01 or sea.storm > .25:
			precipitation()
		if host.screen == "play" and host.voyage.pending and "delta" in host.voyage.pending:
			haul()


func project(p: Vector3) -> Vector2:
	return sea.camera.unproject_position(p)


func halo(p: Vector2, radius: float, c: Color) -> void:
	var r := Vector2.ONE * radius
	draw_texture_rect(glow, Rect2(p - r, r * 2.), false, c)


func spark(p: Vector2, span: float, col: Color) -> void:
	var path := PackedVector2Array()
	for i in 8:
		path.append(p + Vector2.UP.rotated(i * TAU / 8.) * span * (.20 if i % 2 else 1.))
	draw_colored_polygon(path, col)


func starflight() -> void:
	var now := 0. if sea.reduced else t
	for i in 84:
		var v := seeds[i]
		var p := Vector2(
			1600. * v.x + 14. * sin(now * .29 + v.y * 63.), 18. + fposmod(862. * v.y - now * (5. + 9. * v.z), 862.)
		)
		var c := GOLD if i % 5 == 0 else Color("97ffeb") if i % 3 == 0 else COLD
		var strength: float = (.47 + .31 * cos(v.z * 31. + now * 1.55)) * smoothstep(.0, .21, v.w)
		if i % 5 == 0:
			halo(p, 20. + v.z * 12., Color(c, strength * .56))
			spark(p, 6. + v.z * 6., Color(c, strength))
		else:
			draw_circle(p, 1.3 + v.z * 1.9, Color(c, strength))
	if not sea.airborne:
		return
	for ray in sea.airborne.rays:
		var position_3d: Vector3 = ray.to_global(Vector3(-2.4, .0, .0))
		var end := project(position_3d)
		halo(end, 33., Color(GOLD, .70))
		spark(end, 10., PAPER)


func lagoon() -> void:
	var s = host.survey
	var now := .0 if sea.reduced else t
	for i in 54:
		var v := seeds[i]
		var p := Vector2(
			1600. * v.x + 24. * sin(now * .41 + v.y * 80.), 117. + fposmod(690. * v.y - now * (5. + 7. * v.z), 690.)
		)
		var alpha := (
			smoothstep(.0, .19, absf(sin(now * .49 + v.w * 16.))) * (.37 + .32 * sin(v.z * 22. + now * 1.2))
		)
		var color := GOLD if i % 5 == 0 else COLD
		if i % 4:
			draw_circle(p, 1.48 + v.z * 1.54, Color(color, alpha))
		else:
			halo(p, 22. + v.z * 12., Color(color, alpha * .48))
			spark(p, 4.5 + v.z * 6., Color(color, alpha))
	if s.phase != "sail":
		return
	for i in 3:
		var station: Node3D = sea.soundings.stations[i]
		var center := project(station.to_global(Vector3(.0, 1.63, .0)))
		var tint: Color = sea.soundings.FLAGS[i]
		halo(center, 60. + 7. * sin(now * 2.6 + i), Color(tint, .66))
		halo(center, 22., Color(PAPER, .8))
		spark(center, 10. + 2. * sin(now * 4. + i), PAPER)
	for ray in sea.soundings.rays.rays:
		if ray.visible:
			var tail := project(ray.to_global(Vector3(-2.4, 0, 0)))
			halo(tail, 27., Color(GOLD, .65))
			spark(tail, 6.4, GOLD)
	var ship := project(sea.boat.position)
	halo(ship + Vector2(.0, -24.), 95., Color(GOLD, .135))
	if not sea.reduced and s.pilot.moving > .08:
		for i in 15:
			var f := fposmod(now * 1.34 + i * .073, 1.)
			var point := Vector3(-1. - f * 3., .29 + .38 * sin(f * PI), (-1. if i % 2 else 1.) * (.26 + f * .94))
			var p := project(sea.boat.to_global(point))
			halo(p, 17., Color(COLD, .51 * (1. - f)))
			spark(p, 4. + sin(f * PI) * 4., Color(PAPER, 1. - f))


func shine() -> void:
	var beacon := sea.beacon
	var light := beacon.strength(0)
	if sea.twilight > .2:
		for i in dots.size():
			var p := dots[i]
			var fade := clampf(1. - p.y / 290., 0., 1.) * sea.twilight
			if p.distance_squared_to(project(beacon.centre(0))) < 4300.:
				continue
			var tint := Color(PAPER, fade * (.71 + .22 * sin(t * 2. + i)))
			if i % 12 == 2:
				spark(p, 3. + seeds[i].w * 5., tint)
			else:
				draw_circle(p, 1.2 + seeds[i].x, tint)
	if light <= 0.:
		return
	for i in 3:
		var strength := beacon.strength(i)
		if strength < .001:
			continue
		var p := project(beacon.centre(i))
		var scale_factor := .18 + .82 * sea.twilight
		var pulse := .94 + .06 * sin(t * 3.17 + i * .3)
		var energy := scale_factor * strength * pulse
		if not i and sea.twilight > .3:
			var theta := t * .89
			var reach := .59 + .41 * absf(cos(theta))
			for side in [-1., 1.]:
				var dir := Vector2(side * reach, side * .20 * sin(theta) + .14).normalized()
				var far_end := p + dir * (541. + 215. * reach)
				for layer in 3:
					var spread: Vector2 = dir.orthogonal() * (95. - 27. * layer)
					var ray := PackedVector2Array(
						[p - spread * .08, p + spread * .08, far_end + spread, far_end - spread]
					)
					var warm := Color("fff3ad", energy * (.22 + .05 * layer))
					var end := Color(warm, .0)
					draw_polygon(ray, PackedColorArray([warm, warm, end, end]))
		halo(p, (191. if not i else 92.) * pulse, Color("ffb237", energy * .65))
		halo(p, (81. if not i else 54.) * pulse, Color("fff091", energy * .92))
		if sea.twilight > .3:
			spark(p, (59. if not i else 29.) * pulse, Color(PAPER, energy))


func gulls() -> void:
	var shade := Color("1d5269", .56 - sea.storm)
	for i in 5:
		var x := fposmod(t * 39. + 837. + i * 61. + 30. * sin(i * 433.), 2020.) - 204.
		var y := 94. + sin(t * .47 + i * .87) * 22. + (i % 3) * 19.
		if x > 1000 and x < 1170:
			y -= 59.
		var wing := cos(t * 3.92 + i * 4.) * 5. - 8.
		var w := .94 + i * .087
		var points := PackedVector2Array(
			[Vector2(-17, wing + 3.), Vector2(-7, wing), Vector2(0, 0), Vector2(6, wing), Vector2(17, wing + 3.)]
		)
		for j in points.size():
			points[j] = points[j] * w + Vector2(x, y)
		draw_polyline(points, shade, 3.6, true)
		draw_polyline(points, Color(PAPER, .92 - sea.storm), 1.85, true)


func exhaust(v) -> void:
	var mouth: Vector3 = v.deck.to_global(Vector3(-1.29, 2.59, -.27) if v == sea.rival else Vector3(-.837, 2.33, 0))
	var strength: float = .61 + v.speed * .44
	for i in 4:
		var age := fposmod(t * .657 + i * .25 + (1.7 if v == sea.escort else .0), 1.)
		var steam := Vector3((-strength * .73 - age * 2.) * age, age * 1.56 + .13 * sin(i * 2. + t * 3.) * age, .01)
		var p := project(mouth + steam * v.scale.x)
		var size := project(mouth + Vector3.RIGHT * .2 * v.scale.x).distance_to(project(mouth))
		draw_circle(p, size * (.31 + age * .73), Color("ecffff", (1. - age) * .46), true, -1, true)


func precipitation() -> void:
	var snow := sea.cold > .5
	var heavy := sea.storm if not snow else .81 - .35 * sea.fog
	var alpha := heavy * (.44 if snow else .29)
	for i in int((180 if snow else 245) * heavy):
		var v := seeds[i]
		var speed: float = (.52 + v.z * .72) * (127. if snow else 1055.)
		var y := fposmod(v.y * 1040. + t * speed, 1040.) - 60.
		var dx := sin(t * 1.82 + i) * 22. - t * 37. if snow else -.42 * y - t * 85.
		var x := fposmod(v.x * 1785. + dx, 1785.) - 80.
		var p := Vector2(x, y)
		var col := Color(PAPER if snow else COLD, alpha * (.55 + v.w))
		if snow:
			draw_circle(p, 1.5 + v.z * 3.42, col, true, -1, true)
		else:
			draw_line(p, p + Vector2(-.42, 1.) * (v.z * 25. + 9.), col, 1.1 + v.w * 1.34, true)
	if not snow:
		for i in 39:
			var v := seeds[i]
			var age := fposmod(t * 2.16 + v.w, 1.)
			var p := Vector2(v.x * 1600, 621. + v.y * 276.)
			var col := Color(COLD, alpha * .81 * (1. - age))
			draw_line(p - Vector2.RIGHT * age * 18, p + Vector2.RIGHT * age * 18, col, 2.1, true)


func foam() -> void:
	# The bow carries the foam emitter across lane changes.
	var v := sea.boat
	for side in [1., -1.]:
		for i in 8:
			var age := fposmod(t * 1.65 + seeds[i].x, 1.)
			var p := Vector3(1.11 - age * 2.27, .24 + sin(age * PI) * seeds[i].y * .52, side * (.584 + age * .93))
			draw_circle(project(v.to_global(p)), 2.5 + seeds[i].z * 4.1, Color(PAPER, (1. - age) * .75))
	var age: float = 1. - host.fx_time / .79
	if age < .99 and host.result_fx and host.result_fx != "miss":
		var pop := project(v.to_global(Vector3(1.02, 1., .0)))
		for i in 14:
			var dir := Vector2.UP.rotated(TAU * i / 14.)
			var p := pop + dir * (21. + (1. - pow(1. - age, 2.)) * 142.) + Vector2.DOWN * 83. * age * age
			var c := COLD if host.result_fx == "rock" else GOLD
			spark(p, 4. + 13. * (1. - age), Color(c, 1. - age))


func haul() -> void:
	var amount: int = host.voyage.pending.delta
	if not amount or host.animation > 1.32:
		return
	var from := project(sea.boat.deck.to_global(Vector3(-.58, 1.14, .63)))
	var to := Vector2(1207., 62.)
	var fill := amount > 0
	for i in mini(absi(amount) + 1, 7):
		var age := clampf((host.animation - .054 * i) / .86, .0, 1.)
		if age <= .0 or age >= 1.:
			continue
		var p := from.lerp(to, age) if fill else from + Vector2(-87. - i * 33., 154.) * age
		p.y -= sin(age * PI) * (130. + 17. * i)
		p.x += sin(age * PI) * (.5 - seeds[i].z) * 122.
		var col := GOLD if fill else Color("ff8657")
		halo(p, 41., Color(col, .63))
		draw_circle(p, 11., col)
		draw_circle(p - Vector2(3., 4.), 4., PAPER)
