extends "res://ui/faces.gd"

const Island := preload("res://ui/island.gd")
const TeachBack := preload("res://ui/teach_back.gd")
const RadioDeck := preload("res://ui/radio_deck.gd")
const Chart := preload("res://ui/chart.gd")
const Workshop := preload("res://ui/workshop.gd")
const PaintShop := preload("res://ui/paint_shop.gd")
const Menus := preload("res://ui/menus.gd")
const Deck := preload("res://ui/deck.gd")
const Race := preload("res://ui/race.gd")
const Ledger := preload("res://ui/ledger.gd")

var chart := Chart.new()
var island := Island.new()
var teach_back := TeachBack.new()
var radio_deck := RadioDeck.new()
var workshop := Workshop.new()
var shop := PaintShop.new()
var menus := Menus.new()
var deck := Deck.new()
var race := Race.new()
var ledger := Ledger.new()
var host
var is_web := false
var muted := false
var has_solo := false
var has_crew := false


func _draw() -> void:
	begin_frame()
	if not host:
		return
	var a = host
	expression(a)
	menus.u = self
	menus.a = host
	if a.panel in ["journal", "report"]:
		ledger.overlay(self, a)
	elif a.panel:
		menus.show(self, a)
	elif a.radio.study.showing():
		island.draw(self, a)
		radio_deck.ring.draw(self, a)
	elif a.radio.explain.active():
		teach_back.draw(self, a)
	else:
		match a.screen:
			"title":
				title()
			"yard":
				shop.draw(self, a)
			"pair":
				menus.pair(self, a)
			"play":
				deck.draw(self, a, ledger)
			"survey":
				if a.radio == a.field:
					radio_deck.draw(self, a)
				else:
					chart.draw(self, a)
			"lab":
				workshop.draw(self, a)
			"race":
				race.draw(self, a)
				if a.radio.story.running(a):
					radio_deck.ring.draw(self, a)
			"finish":
				ledger.finish(self, a)
	if a.not_written and not a.panel and a.screen in ["title", "finish"]:
		button(
			"retry_save", Rect2(963, 30 if a.screen == "title" else 751, 310, 64), "Retry save", "red", "again", 29
		)
	if a.not_written and a.panel == "pause":
		button("retry_save", Rect2(713, 89, 390, 64), "Retry save", "red", "again", 29)
	if a.notice or (a.error_state and not a.panel):
		var message: String = a.notice if a.notice else a.error_state
		var w := minf(1340., measure(message, heavy, 28) + 71.)
		var y := 94. if a.screen == "race" else 20.
		panel(Rect2(800. - w * .5, y, w, 56), NAVY, 22, GOLD, 3)
		label(message, 800, y + 27, 28, GOLD, heavy, w - 42)
	if nav and not targets.has(focus_id):
		focus_id = primed
	if nav and targets.has(focus_id) and focus_visible(a):
		var rect: Rect2 = targets[focus_id]
		var radius := rect.size.y * (.50 if rect.size.x == rect.size.y else .25)
		panel(rect.grow(6), Color.TRANSPARENT, radius + 5, IVORY, 6.)
		panel(rect.grow(4), Color.TRANSPARENT, radius + 3, TEAL, 4.)


func focus_visible(a) -> bool:
	if a.panel or a.screen in ["title", "pair", "finish"]:
		return true
	if a.in_crew() or a.screen == "race":
		return false
	return a.screen != "survey" or a.survey.phase != "sail"


func move(direction: Vector2) -> void:
	# Spatial distance alone skipped both small choices below Crew voyage.
	if nav and host.screen == "title" and not host.panel:
		var target_id := ""
		if direction == Vector2.DOWN:
			target_id = {"crew": "explore", "explore": "radio", "run": "radio"}.get(focus_id, "")
		elif direction == Vector2.UP:
			target_id = {"radio": "run", "run": "crew", "explore": "crew"}.get(focus_id, "")
		elif direction == Vector2.RIGHT and focus_id == "run":
			target_id = "yard"
		if targets.has(target_id):
			focus_id = target_id
			hovered.emit()
			queue_redraw()
			return
	super(direction)


func title() -> void:
	# Masthead, raised hand-painted letters, linen pennant, rope trim.
	var x := 363.
	var y := 226.
	var pennant := Color("ee6246")
	local(x, y)
	for s in [-1., 1.]:
		poly([s * 136, -110, s * 230, -88, s * 201, -72, s * 213, -44, s * 138, -66], Color("af4031"), NAVY, 7.)
		star(s * 194, -76, 7., GOLD)
	panel(Rect2(-159, -127, 318, 60), NAVY, 18.)
	panel(Rect2(-155, -123, 310, 52), pennant, 16., Color("ff9f64"), 3.)
	label("STARLIGHT  RADIO" if host.radio.invitation else "THE  STATIC  SEA", 0, -98, 33, CREAM, DISPLAY, 292.)
	origin()
	var word := "TIDEWATCH"
	var size := 134
	var span := measure(word, DISPLAY, size)
	var a := 0.
	var zoom := 619. / span
	for layer in 6:
		a = 0.
		for ch in word:
			var w := measure(ch, DISPLAY, size) * zoom
			var t := (a + w * .5 - 309.5) / 309.5
			local(x - 309.5 + a + w * .5, y + 29. * t * t, zoom, t * .175)
			var col: Color = [Color("052438"), NAVY, Color("1a7694"), Color("dbc17d"), Color("fff1c7"), IVORY][layer]
			var off: float = [20., -1., 10., 3., -3., -6.][layer]
			var outline: int = [34, 30, 13, 5, 1, 0][layer]
			label(ch, 0., off, size, col, DISPLAY, 0., MID, outline, col)
			a += w
	origin()
	for s in [-1., 1.]:
		local(x + s * 205, y + 141, 1., s * .065)
		for i in 3:
			var w := 112 - i * 29
			panel(Rect2(-w * .5 + (i * 13 * s), i * 14, w, 6), NAVY, 4)
			panel(Rect2(-w * .5 + (i * 13 * s), i * 14 - 3, w, 5), GOLD, 3.)
		origin()
		star(x + s * 261, y + 111, 16, GOLD)
		star(x + s * 229, y + 104, 7., IVORY)
	label("ATOLL", x, y + 148, 90, NAVY, DISPLAY, 310, MID, 25, NAVY)
	label("ATOLL", x, y + 143, 90, ORANGE, DISPLAY, 310, MID, 4, ORANGE)
	label("ATOLL", x, y + 137, 90, GOLD, DISPLAY, 310)
	if host.radio.invitation:
		radio_deck.menus.invite(self, host)
		return
	if host.radio.bridge:
		button("other_games", Rect2(1200, 628, 326, 65), "Voice classroom", "foam", "radio", 30)
	button(
		"solo",
		Rect2(x - 208, 452, 416, 86),
		"Solo voyage" if not has_solo else "Continue solo",
		"gold",
		"play",
		43,
		true
	)
	button(
		"crew", Rect2(x - 208, 561, 416, 86), "Crew voyage" if not has_crew else "Your crew", "white", "crew", 43
	)
	button("explore", Rect2(x - 270, 678, 254, 67), "Free sail", "foam", "wheel", 33)
	button("run", Rect2(x + 2, 678, 269, 67), "Storm run", "ink", "compass", 33)
	button("radio", Rect2(285, 780, 349, 67), "Pixel radio", "foam", "radio", 33)
	button("yard", Rect2(1198, 715, 328, 67), "Boatyard", "gold" if host.discovery else "ink", "anchor", 33)
	if host.discovery:
		panel(Rect2(1433, 684, 99, 44), CORAL, 14, NAVY, 3)
		label("NEW", 1482, 706, 27, NAVY)
	medallion("mute", 1365, 65, "mute" if muted else "audio")
	medallion("settings", 1454, 65, "settings")
	if not is_web:
		medallion("quit", 1543, 65, "exit")
	medallion("credits", 54, 842, "book", 30)
	label("Ship's log", 102, 843, 27, IVORY, heavy, 158, LEFT, 6, NAVY)
	label("1 – 10 players", 1545, 845, 25, IVORY, heavy, 244, RIGHT, 5, NAVY)
