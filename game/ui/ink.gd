extends Control
## Shared 1600×900 drawing surface. All positions are in design points.
const DISPLAY := preload("res://fonts/LilitaOne.ttf")
const BASE := preload("res://fonts/Nunito.ttf")
const NAVY := Color("082944")
const INK := Color("103956")
const SLATE := Color("32627a")
const TEAL := Color("087d83")
const MINT := Color("61ecd4")
const CREAM := Color("fff6d9")
const PAPER := Color("fffbee")
const IVORY := Color("fffefa")
const HONEY := Color("ffbf3b")
const GOLD := Color("ffe279")
const ORANGE := Color("e87527")
const CORAL := Color("ff7659")
const CHERRY := Color("ad3729")
const LILAC := Color("8d86e7")
const PALE := Color("d2f4f2")
const SHADE := Color("09203454")
const SEATS := [
	Color("ff8b74"),
	Color("78cdff"),
	Color("8ae69e"),
	Color("ffce55"),
	Color("d6b4f8"),
	Color("ffd4b6"),
	Color("ffacd0"),
	Color("72e7da"),
	Color("cce566"),
	Color("d8e6f2")
]
const MID := HORIZONTAL_ALIGNMENT_CENTER
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
var body := FontVariation.new()
var heavy := FontVariation.new()
var styles := {}
var metrics := {}
var testing := false
var bounds_log: Array = []


func _init() -> void:
	body.base_font = BASE
	body.variation_opentype = {2003265652: 770.0}
	heavy.base_font = BASE
	heavy.variation_opentype = {2003265652: 955.0}
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func local(x: float, y: float, zoom := 1., angle := 0.) -> void:
	draw_set_transform(Vector2(x, y), angle, Vector2.ONE * zoom)


func origin() -> void:
	draw_set_transform(Vector2.ZERO)


func panel(r: Rect2, fill: Color, radius: float, edge := Color.TRANSPARENT, width := 0.) -> void:
	var key := str(fill, "/", radius, "/", edge, "/", width)
	var style: StyleBoxFlat = styles.get(key)
	if style == null:
		style = StyleBoxFlat.new()
		style.bg_color = fill
		style.corner_detail = 12
		style.anti_aliasing = true
		style.set_corner_radius_all(roundi(radius))
		if width:
			style.set_border_width_all(roundi(width))
			style.border_color = edge
		if styles.size() < 300:
			styles[key] = style
	draw_style_box(style, r)


func box(r: Rect2, fill := NAVY, edge := INK, radius := 29., rim := 5.) -> void:
	var shadow := r
	shadow.position.y += 8.
	panel(shadow, SHADE, radius)
	panel(r, fill, radius, edge, rim)


func poly(raw: Array, ink: Color, edge := Color.TRANSPARENT, width := 0.) -> void:
	var p := PackedVector2Array()
	for i in range(0, raw.size(), 2):
		p.append(Vector2(raw[i], raw[i + 1]))
	draw_colored_polygon(p, ink)
	if width > 0:
		p.append(p[0])
		draw_polyline(p, edge, width, true)


func line(x: float, y: float, ex: float, ey: float, ink: Color, width := 2.) -> void:
	draw_line(Vector2(x, y), Vector2(ex, ey), ink, width, true)


func dot(x: float, y: float, r: float, c: Color) -> void:
	draw_circle(Vector2(x, y), r, c, true, -1, true)


func loop(x: float, y: float, r: float, c: Color, weight: float) -> void:
	draw_arc(Vector2(x, y), r, 0., TAU, 56, c, weight, true)


func arc(x: float, y: float, r: float, a: float, b: float, c: Color, weight: float) -> void:
	draw_arc(Vector2(x, y), r, a, b, 32, c, weight, true)


func measure(copy: String, font: Font, px: int) -> float:
	return font.get_string_size(copy, LEFT, -1, px).x


func label(
	copy: String,
	x: float,
	y: float,
	px: int,
	ink: Color = IVORY,
	face: Font = DISPLAY,
	max_width := 0.,
	align := MID,
	rim := 0,
	edge := NAVY
) -> float:
	var f: Font = face if face else body
	var width := measure(copy, f, px)
	if max_width > 0. and width > max_width:
		px = floori(px * max_width / width)
		width = measure(copy, f, px)
	var shift := width * .5 if align == MID else (width if align == RIGHT else .0)
	var start := Vector2(roundf(x - shift), roundf(y + (f.get_ascent(px) - f.get_descent(px)) * .5))
	if testing:
		bounds_log.append([copy, start.x, start.y, px, width])
	if rim:
		draw_string_outline(f, start, copy, LEFT, -1, px, rim, edge)
	draw_string(f, start, copy, LEFT, -1, px, ink)
	return width


func wrapped_rows(copy: String, width: float, size: int, face: Font) -> PackedStringArray:
	var lines := PackedStringArray()
	for paragraph in copy.split("\n"):
		var row := ""
		for word in paragraph.split(" "):
			var candidate := row + " " + word if row else word
			if row and measure(candidate, face, size) > width:
				lines.append(row)
				row = word
			else:
				row = candidate
		lines.append(row)
	return lines


func text(copy: String, r: Rect2, px: int, ink := NAVY, font: Font = null, align := LEFT, spacing := 1.17) -> int:
	var face: Font = font if font else body
	var key := copy + str(r.size, px, face.get_instance_id(), spacing)
	var data: Array = metrics.get(key, [])
	if not data:
		var rows := wrapped_rows(copy, r.size.x, px, face)
		while (rows.size() - .06) * px * spacing > r.size.y and px > 18:
			px -= 1
			rows = wrapped_rows(copy, r.size.x, px, face)
		data = [px, rows]
		if metrics.size() < 360:
			metrics[key] = data
	px = data[0]
	var lines: PackedStringArray = data[1]
	var pitch := px * spacing
	var x := r.get_center().x if align == MID else (r.end.x if align == RIGHT else r.position.x)
	for i in lines.size():
		var y := r.get_center().y + (i - (lines.size() - 1) * .5) * pitch
		label(lines[i], x, y, px, ink, face, r.size.x, align)
	return px


func star(x: float, y: float, r: float, c: Color, inner := .34, n := 4, rotation := .0) -> void:
	# Skip the invisible tail. Single-precision vertices at distant screen
	# positions coincide when a firework shrinks to a fraction of a pixel.
	if r < .5 or c.a <= .0:
		return
	var p := PackedVector2Array()
	for i in 2 * n:
		var a := i * PI / n + rotation
		p.append(Vector2(x, y) + Vector2(sin(a), -cos(a)) * r * (1. if i % 2 == 0 else inner))
	draw_colored_polygon(p, c)


func icon(id: String, x: float, y: float, size: float, c: Color = NAVY, rotation := .0) -> void:
	# Icons use a centred 48-point grid. Symbols never depend on system fonts.
	local(x, y, size / 48., rotation)
	match id:
		"radio":
			dot(0, -3, 4.8, c)
			for side in [-1., 1.]:
				for level in 2:
					var r := 11. + 9. * level
					var start := .0 if side > 0 else PI
					draw_arc(Vector2(0, -3), r, start - .83, start + .83, 14, c, 4., true)
				line(0, 3, side * 6., 17, c, 4.)
			line(-8, 17, 8, 17, c, 4.)
		"play":
			poly([-12, -19, 18, 0, -12, 19], c, c, 4)
		"next", "back":
			var d := 1 if id == "next" else -1
			line(-18 * d, 0, 17 * d, 0, c, 6)
			line(3 * d, -15, 18 * d, 0, c, 6)
			line(3 * d, 15, 18 * d, 0, c, 6)
		"down", "up":
			var d := 1 if id == "down" else -1
			line(-17, -8 * d, 0, 8 * d, c, 6)
			line(17, -8 * d, 0, 8 * d, c, 6)
		"pause":
			panel(Rect2(-15, -18, 11, 36), c, 3)
			panel(Rect2(4, -18, 11, 36), c, 3)
		"close":
			line(-14, -14, 14, 14, c, 7)
			line(-14, 14, 14, -14, c, 7)
		"exit":
			arc(0, 1, 17, -1.1, 4.24, c, 5.4)
			line(0, -22, 0, 3, c, 5.5)
		"settings":
			loop(0, 0, 12, c, 6)
			for i in 8:
				var u := Vector2.UP.rotated(TAU * i / 8.)
				draw_line(u * 13, u * 21, c, 7, true)
			dot(0, 0, 4, c)
		"audio", "mute":
			poly([-21, -7, -14, -7, -4, -16, -4, 16, -14, 7, -21, 7], c, c, 2.5)
			if id == "audio":
				arc(-2, 0, 12, -1., 1., c, 4.)
				arc(-2, 0, 21, -.96, .96, c, 4.)
			else:
				line(4, -7, 19, 8, c, 4.5)
				line(4, 8, 19, -7, c, 4.5)
		"crew":
			for s in [-1, 1]:
				dot(s * 11, -9, 7, c)
				arc(s * 11, 10, 9, PI, TAU, c, 6.)
			dot(0, -5, 7.5, c)
			panel(Rect2(-11, 4, 22, 14), c, 6)
		"drop":
			poly([-12, -1, 0, -22, 12, -1], c)
			dot(0, 5, 13.4, c)
			arc(0, 4, 8, 1.64, 3.08, Color.WHITE, .0 + 3.)
		"sun", "clear", "bright":
			dot(0, 0, 11, c)
			for i in 8:
				var u := Vector2.UP.rotated(TAU * i / 8.)
				draw_line(u * 14, u * 21, c, 4, true)
		"dark", "storm", "cloud":
			dot(-12, 0, 8.2, c)
			dot(-2, -5, 12.1, c)
			dot(10, -1, 9.3, c)
			draw_rect(Rect2(-12, 0, 23, 8), c)
			if id == "storm":
				poly([-1, 1, 10, 1, 4, 10, 11, 10, -4, 23, -1, 14, -9, 14], HONEY, INK, 1.5)
		"gusty", "calm":
			line(-21, 0, 11, 0, c, 4.)
			line(-17, -10, 2, -10, c, 4.)
			if id == "gusty":
				arc(11, -7, 7, -1.79, PI / 2, c, 4.)
				arc(2, -15, 5, 3.43, 7.85, c, 4.)
				line(-13, 10, 6, 10, c, 4.)
				arc(6, 15, 5, -1.571, 2.61, c, 4.)
			else:
				line(-8, 10, 19, 10, c, 4.)
		"ice":
			for i in 6:
				var u := Vector2.UP.rotated(TAU * i / 6.)
				draw_line(Vector2.ZERO, u * 22, c, 3.6, true)
				for j in [-1., 1.]:
					draw_line(u * 12, u * 17 + u.orthogonal() * 6 * j, c, 3.3, true)
		"check":
			line(-18, 0, -5, 13, c, 6.6)
			line(-7, 13, 18, -14, c, 6.6)
		"book":
			for i in [-1, 1]:
				poly([i * 2, -13, i * 19, -17, i * 19, 13, i * 2, 17], c, c, 2)
		"compass":
			loop(0, 0, 18, c, 3.)
			poly([-12, 12, -5, -5, 12, -12, 5, 5], c)
			dot(0, 0, 3, IVORY)
		"again":
			arc(0, 0, 16, -1.67, 3.9, c, 5.)
			poly([-11, -7, -14, -21, 1, -14], c)
		"wheel":
			loop(0, 0, 15, c, 4)
			dot(0, 0, 6, c)
			for i in 8:
				var u := Vector2.UP.rotated(TAU * i / 8.)
				draw_line(u * 4, u * 22, c, 3, true)
				draw_circle(u * 22, 2.75, c)
		"anchor":
			loop(0, -14, 5, c, 4)
			line(0, -10, 0, 17, c, 5)
			line(-10, -6, 10, -6, c, 4)
			arc(0, -1, 18, .34, 2.80, c, 4)
			for s in [-1, 1]:
				poly([s * 21, 1, s * 19, 12, s * 11, 6], c)
		"flag":
			line(-13, -19, -13, 21, c, 4)
			poly([-13, -17, 18, -9, -13, 2], c)
		"light":
			poly([-8, -10, 8, -10, 12, 19, -12, 19], c)
			poly([-13, -12, 0, -23, 13, -12], c)
			draw_rect(Rect2(-6, -9, 12, 7), HONEY)
			for s in [-1, 1]:
				line(12 * s, -6, 22 * s, -6, c, 3)
		"help":
			loop(0, 0, 19, c, 4)
			label("?", 0, 0, 32, c)
		"medal":
			star(0, 0, 22, c, .53, 5)
		"plus":
			line(-16, 0, 16, 0, c, 6)
			line(0, -16, 0, 16, c, 6)
		"minus":
			line(-16, 0, 16, 0, c, 6)
		"home":
			poly([-20, -1, 0, -20, 20, -1, 15, -1, 15, 17, 4, 17, 4, 3, -4, 3, -4, 17, -15, 17, -15, -1], c)
		_:
			assert(id.is_empty(), "unknown pictograph " + id)
	origin()
