extends "res://ui/ink.gd"
## Focus, hit testing and drawing all use the same button rectangles.
signal picked(id: String)
signal hovered
var targets := {}
var focus_id := ""
var mouse_id := ""
var pointer_down := ""
var nav := false
var controller := false
var primed := ""
var last_point := Vector2(-999, -999)
var time := 0.
var reduced := false
var block := 0.0


func begin_frame() -> void:
	targets.clear()
	bounds_log.clear()
	primed = ""
	origin()


func change_screen(lock := .16) -> void:
	targets.clear()
	focus_id = ""
	pointer_down = ""
	mouse_id = ""
	primed = ""
	block = lock
	queue_redraw()


func target(id: String, r: Rect2, default := false) -> bool:
	assert(not targets.has(id), "duplicate control " + id)
	targets[id] = r
	if not primed or default:
		primed = id
	return (nav and focus_id == id) or (not nav and mouse_id == id)


func button(
	id: String, rect: Rect2, copy: String, flavor := "gold", glyph := "", size := 37, default := false
) -> void:
	var over := target(id, rect, default)
	var click := pointer_down == id and over
	var palette: Array
	match flavor:
		"gold":
			palette = [HONEY, Color("d47827"), NAVY]
		"white":
			palette = [CREAM, Color("b9c6b9"), NAVY]
		"foam":
			palette = [MINT, Color("148f8c"), NAVY]
		"red":
			palette = [CORAL, Color("ae3d33"), NAVY]
		"ink":
			palette = [INK, Color("081d33"), IVORY]
		"teal":
			palette = [TEAL, Color("035365"), IVORY]
		_:
			palette = [PALE, SLATE, NAVY]
	var fill: Color = palette[0]
	var fg: Color = palette[2]
	var offset := 6. if click else (-3. if over and not reduced else 0.)
	var r := rect
	r.position.y += offset
	var radius := minf(23., rect.size.y * .31)
	if over:
		fill = fill.lightened(.10)
		panel(r.grow(6.), IVORY, radius + 7)
	var shadow := rect
	shadow.position.y += 7.
	panel(shadow, NAVY, radius)
	var base := rect
	base.size.y += 5.
	panel(base, palette[1], radius, NAVY, 4)
	panel(r, fill, radius, NAVY, 4)
	var gloss := Color(1., 1., 1., .43 if fg == NAVY else .15)
	panel(Rect2(r.position + Vector2(radius * .60, 5), Vector2(r.size.x - radius * 1.2, 4.)), gloss, 2.)
	var center := r.get_center()
	var icon_size := minf(size * 1.09, r.size.y * .6)
	var cap := r.size.x - 30. - (icon_size + 15. if glyph else 0.)
	var span := minf(cap, measure(copy, DISPLAY, size))
	if glyph:
		icon(glyph, center.x - (span + 13.) * .5, center.y, icon_size, fg)
	var x := center.x + (icon_size + 13.) * .5 if glyph else center.x
	label(copy, x, center.y - 1, size, fg, DISPLAY, cap)


func medallion(id: String, x: float, y: float, glyph: String, r := 34., bg := NAVY, fg := CREAM) -> void:
	var over := target(id, Rect2(x - r, y - r, r * 2, r * 2))
	dot(x, y + 5, r + 1, SHADE)
	dot(x, y, r + 1, IVORY if over else NAVY)
	dot(x, y, r - 3, HONEY if over else bg)
	loop(x, y, r - 5, Color(1, 1, 1, .26), 2.)
	icon(glyph, x, y, r * 1.13, NAVY if over else fg)


func keycap(s: String, x: float, y: float, w := 52., h := 45., ink := NAVY, paper := CREAM) -> void:
	panel(Rect2(x - w * .5, y - h * .5 + 3, w, h), Color("7894a2"), 9, ink, 2.)
	panel(Rect2(x - w * .5, y - h * .5, w, h), paper, 9., ink, 2.)
	label(s, x, y - 1, roundi(h * .60), ink, heavy, w - 10)


func at(pos: Vector2) -> String:
	for id: String in targets:
		if targets[id].has_point(pos):
			return id
	return ""


func use_controller(enabled: bool) -> void:
	if controller != enabled:
		controller = enabled
		queue_redraw()
	if enabled and not nav:
		nav = true
		if not targets.has(focus_id):
			focus_id = primed
		queue_redraw()


func point(pos: Vector2, down := false) -> void:
	if last_point.distance_to(pos) < 1. and not down:
		return
	last_point = pos
	use_controller(false)
	var id := at(pos)
	nav = false
	if id != mouse_id and id:
		hovered.emit()
	mouse_id = id
	if down and block <= 0:
		pointer_down = id
	queue_redraw()


func lift(pos: Vector2) -> void:
	var id := pointer_down
	pointer_down = ""
	if id and at(pos) == id and block <= 0:
		picked.emit(id)
	queue_redraw()


func confirm() -> void:
	if block > 0. or targets.is_empty():
		return
	var key := focus_id if nav and targets.has(focus_id) else primed
	if key:
		picked.emit(key)


func move(direction: Vector2) -> void:
	if targets.is_empty():
		return
	if not nav or not targets.has(focus_id):
		focus_id = primed
		nav = true
	else:
		var source: Vector2 = targets[focus_id].get_center()
		var best := INF
		var choice := ""
		for id: String in targets:
			if id == focus_id:
				continue
			var distance: Vector2 = targets[id].get_center() - source
			var ahead := distance.dot(direction)
			if ahead < 8.:
				continue
			var side := absf(distance.dot(direction.orthogonal()))
			var cost := ahead + side * 2.4 + side * side / ahead
			if cost < best:
				best = cost
				choice = id
		if choice:
			focus_id = choice
	hovered.emit()
	queue_redraw()


func _process(dt: float) -> void:
	time += dt
	block = maxf(block - dt, 0.)
