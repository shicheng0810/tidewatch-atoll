extends RefCounted
## Observation chart, out-of-sample check and anonymous voyage report.
const Drawing := preload("res://ui/faces.gd")
const Voyage := preload("res://core/voyage.gd")
const Route := preload("res://content/route.gd")
var audit_model
var audit_data: Dictionary


func chart(u: Drawing, a) -> void:
	var v: Voyage = a.voyage
	var s := v.step
	var second: bool = s.stage == 1
	var group: bool = v.crew > 1 or a.radio.story.running(a)
	var result := not v.pending.is_empty()
	var reveal: bool = a.hints or (result and not v.pending.retry)
	var area := Rect2(57, 136, 1486, 537 if group else 707)
	u.box(area, u.PAPER, u.NAVY, 33, 6)
	var focus: String = "Count the storms on matching days" if second else "Count days with both clues"
	if result:
		focus = (
			"Check the marked strips"
			if v.pending.retry and group
			else ("Count again" if v.pending.retry else ("7 storms in 10 matches" if second else "10 days match!"))
		)
	u.label(focus, 101, 190, 43, u.NAVY, u.DISPLAY, 774, u.LEFT)
	u.weather_pair({"wind": "gusty", "sky": "dark"}, 947, 190, true)
	u.line(101, 235, 1491, 235, Color("bfd9d4"), 3.)
	var prompt: String = (
		"Count only tiles with your seat number." if group else "Click each match, or adjust the count below."
	)
	if second:
		prompt = (
			"Look for a lightning bolt. Count only your own strip."
			if group
			else "Click the matching days with a lightning bolt."
		)
	if not group and not result and u.controller:
		prompt = "A marks a day. X adds one, Y takes one off. RB checks your count."
	if result:
		if v.pending.retry:
			prompt = "Check your wind and sky again." if not second else "Leave out the clear days."
			if group:
				var missing := PackedStringArray()
				for i in v.pending.good.size():
					if not v.pending.good[i]:
						missing.append(str(i + 1))
				prompt = "Recount seats " + ", ".join(missing) + "."
				if v.pending.seats != v.crew:
					prompt = "New crew size. Count your new strip on the next try."
			else:
				if v.pending.wrong:
					prompt = "The red tiles don’t match. " + prompt
				else:
					prompt = "You counted %d. " % v.pending.values[0] + prompt
		else:
			prompt = (
				"Now we can count what happened on those ten days."
				if not second
				else "Pixel learned from these days. Which weather should it call?"
			)
	elif reveal:
		prompt = "Count each outlined tile" + (" in your strip." if group else ".")
	u.label(prompt, 106, 277, 30, u.INK, u.heavy, 1191, u.LEFT)
	if not result:
		u.button("hint", Rect2(1317, 251, 166, 46), "Hide" if a.hints else "Hint", "white", "help", 24)
	var pitch_x := 139.
	var pitch_y := 108. if group else 120.
	var start_y := 319.
	var owner := 0
	for i in 30:
		while i >= v.strip_range(owner).y:
			owner += 1
		var d: Array = v.model.logbook[i]
		var matched: bool = d[0] == "gusty" and d[1] == "dark"
		var answer: bool = matched and (not second or d[2] == "storm")
		var live := not second or matched
		var chosen: bool = (
			not group and (a.marks.has(i) if not result else v.pending.retry and i in v.pending.marks)
		)
		var wrong: bool = result and i in v.pending.wrong
		var flag: bool = reveal and answer
		var bg: Color = u.SEATS[owner].lightened(.44) if group else Color("d9eeeb")
		var edge: Color = u.TEAL if flag else u.SLATE
		if second and not live:
			bg = Color("e4e8e1")
			edge = Color("c8d3d1")
		if chosen:
			bg = u.CORAL if wrong else u.HONEY
			edge = u.CHERRY if wrong else u.NAVY
		var r := Rect2(108. + (i % 10) * pitch_x, start_y + (i / 10) * pitch_y, pitch_x - 9, pitch_y - 10)
		if not group and not result and live and u.target("tile" + str(i), r):
			u.panel(r.grow(4), u.TEAL, 16.)
		u.panel(r, bg, 13., edge, 5 if flag or chosen else 2)
		if not live:
			u.label("Day %d" % (i + 1), r.get_center().x, r.get_center().y, 22, Color("77918c"), u.body)
			continue
		var x := r.get_center().x
		var y := r.get_center().y
		if group:
			u.dot(x - 42, y - 25, 16, u.NAVY)
			u.label(str(owner + 1), x - 42, y - 25, 21, u.IVORY)
			u.label("Day %d" % (i + 1), x + 15, y - 25, 19, u.INK, u.heavy)
		else:
			u.label("Day %d" % (i + 1), x, y - 27, 21, u.INK, u.heavy)
		if flag or chosen:
			u.icon("close" if wrong else "check", x + 43, y - 28, 23, u.TEAL if not chosen else u.NAVY)
		if second:
			u.icon(
				"storm" if d[2] == "storm" else "sun",
				x,
				y + 14,
				53,
				Color("534ca0") if d[2] == "storm" else Color("c66c21")
			)
		else:
			u.icon(d[0], x - 27, y + 14, 43, u.INK)
			u.icon(d[1], x + 28, y + 14, 45, u.INK if d[1] == "dark" else Color("d5741c"))
	if not group:
		if not result:
			var count: int = a.seats.values[0]
			u.button("count_less", Rect2(137, 715, 84, 76), "", "white", "minus", 40)
			u.label(str(count) if count >= 0 else "0", 304, 750, 56, u.NAVY)
			u.button("count_more", Rect2(389, 715, 84, 76), "", "white", "plus", 40, true)
			u.button("reset_count", Rect2(542, 716, 193, 73), "Reset", "ink", "again", 30)
			if count >= 0:
				u.button("commit", Rect2(947, 711, 498, 83), "Check my count", "gold", "check", 38, true)
			else:
				u.label("Find the days in the log", 1189, 749, 31, u.TEAL, u.heavy, 534)
		else:
			u.button(
				"advance",
				Rect2(549, 714, 502, 78),
				"Try again" if v.pending.retry else "Continue",
				"gold",
				"again" if v.pending.retry else "next",
				38,
				true
			)


func watch(u: Drawing, a) -> void:
	var v: Voyage = a.voyage
	var n: int = a.audit_count
	if audit_model != v.model:
		audit_model = v.model
		audit_data = v.model.check_days()
	var c: Dictionary = audit_data if n == 100 else v.model.check_days(n)
	var group: bool = v.crew > 1 or a.radio.story.running(a)
	u.box(Rect2(72, 133, 1456, 541 if group else 693), u.PAPER, u.NAVY, 33, 6)
	u.label("Testing 100 new days", 121, 195, 46, u.INK, u.DISPLAY, 764, u.LEFT)
	u.label("%d / 100" % n, 1461, 193, 39, u.TEAL, u.DISPLAY, 335, u.RIGHT)
	u.panel(Rect2(121, 237, 1357, 10), u.NAVY, 5)
	if n:
		u.panel(Rect2(121, 237, n * 13.57, 10), u.TEAL, 5)
	u.label("Pixel’s log", 126, 295, 31, u.NAVY, u.DISPLAY, 220, u.LEFT)
	u.label("Right on new days", 324, 295, 31, u.NAVY, u.DISPLAY, 345, u.LEFT)
	u.dot(660, 294, 8, u.CORAL)
	u.label("Miss", 682, 295, 26, u.NAVY, u.heavy, 125, u.LEFT)
	var buckets := [50, 70, 90, 100]
	for i in 4:
		var key: int = buckets[i]
		var row: Array = c.groups.get(key, [0, 0])
		var y := 356. + i * 77.
		var highlights := i == 1
		u.panel(Rect2(115, y - 32, 713, 65), Color("b6f3e4") if highlights else Color("e2f0ec"), 15)
		u.label(["4 of 8", "7 of 10", "9 of 10", "2 of 2"][i], 209, y, 31, u.NAVY, u.DISPLAY, 151.)
		for j in row[1]:
			var x: float = 328. + (j % 20) * 17.
			u.panel(Rect2(x, y + (j / 20) * 20. - 17, 13, 15), u.TEAL if j < row[0] else u.CORAL, 3)
		u.label("%d / %d" % row, 744, y, 30, u.INK, u.heavy, 149)
	u.panel(Rect2(882, 277, 589, 338), u.NAVY, 25)
	u.label("Same 100 days", 1176, 319, 35, u.CREAM)
	u.face("pixel", 949, 404, 85)
	u.face("gloss", 949, 520, 85, false)
	for i in 2:
		var y := 386. + i * 115.
		var t: int = c.pixel if i == 0 else c.gloss
		var color := u.MINT if i == 0 else u.HONEY
		u.label("Pixel" if not i else "GLOSS", 1014, y, 30, color, u.DISPLAY, 150, u.LEFT)
		u.label("%d right" % t, 1427, y, 29, u.IVORY, u.heavy, 224, u.RIGHT)
		u.panel(Rect2(1014, y + 29, 413, 19), u.SLATE, 10)
		if t:
			u.panel(Rect2(1014, y + 29, 4.13 * t, 19), color, 10)
	if n < 100:
		if not a.radio.helm.enabled:
			u.button("show_all", Rect2(886, 622, 430, 49), "See results now", "gold", "next", 26, true)
		if not group:
			u.label(
				"Each day tests the forecast. It stays out of the training log.", 800, 734, 28, u.INK, u.heavy, 1209
			)
	else:
		var entry: Dictionary = v.results.bet100[0]
		var row: Array = c.groups[70]
		var first: String = (
			("You guessed " + v.route[v.cursor - 1].options[entry.values[0]].to_lower() + ".")
			if entry.seats == 1
			else ("%d of %d chose 7 in 10." % [entry.right, entry.seats])
		)
		u.label(
			"%s   Pixel’s 7 in 10 matched %d of %d new days." % [first, row[0], row[1]],
			800,
			642,
			27,
			u.TEAL,
			u.heavy,
			1326.
		)
		if not group:
			u.button("advance", Rect2(570, 701, 460, 77), "Continue", "gold", "next", 39, true)


func overlay(u: Drawing, a) -> void:
	var v: Voyage = a.voyage
	if a.panel == "report":
		report(u, a)
		return
	if (
		not v.challenge
		and ("storms" not in v.results or (v.step.id == "storms" and (not v.pending or v.pending.retry)))
	):
		first_pages(u, a)
		return
	a.hud.menus.sheet("Marrow’s weather log", "book", Rect2(169, 46, 1262, 812))
	u.label("Wind and sky", 244, 208, 29, u.INK, u.heavy, 320, u.LEFT)
	u.label("Observed weather", 887, 208, 29, u.INK, u.heavy)
	u.label("Storms", 1299, 208, 29, u.INK, u.heavy)
	var i := 0
	for wind: String in ["gusty", "calm", "ice"]:
		for sky: String in ["dark", "bright"]:
			var f := v.model.forecast(wind, sky)
			var y := 270. + i * 74.
			i += 1
			u.panel(Rect2(230, y - 31, 1144, 63), Color("d9eeeb") if i % 2 == 1 else Color("f5efdb"), 14.)
			u.weather_pair(f, 253, y, true)
			if f.fog:
				u.label("No matching days", 916, y, 27, u.SLATE, u.heavy)
				u.label("—", 1293, y, 26, u.SLATE)
			else:
				u.odds(739, y - 19, 445, f, 37)
				u.label("%d of %d" % [f.storms, f.of], 1294, y, 30, u.NAVY)
	u.label("A forecast uses days with the same wind and sky.", 800, 702, 31, u.TEAL, u.heavy, 1130.)
	u.button("journal_done", Rect2(546, 755, 509, 65), "Back", "gold", "back", 33, true)


func first_pages(u: Drawing, a) -> void:
	a.hud.menus.sheet("Reading the log", "book", Rect2(189, 78, 1222, 745))
	u.label("Find days with both clues", 800, 256, 43, u.TEAL, u.DISPLAY, 990)
	var clues := [
		["gusty", "Gusty wind", "calm", "Calm wind"],
		["dark", "Dark sky", "bright", "Bright sky"],
		["storm", "Storm", "sun", "Clear"]
	]
	for i in clues.size():
		var y := 347. + 91. * i
		u.panel(Rect2(270, y - 40., 1060, 80), Color("d9eeeb"), 17.)
		for j in 2:
			u.icon(clues[i][2 * j], 373. + j * 542, y, 56, u.INK if not j else u.TEAL)
			u.label(clues[i][2 * j + 1], 437. + j * 542, y, 33, u.INK, u.heavy, 331, u.LEFT)
	u.text(
		"First match the wind and the sky. Then count storms on those days. The full log opens after your count.",
		Rect2(290, 593, 1020, 84),
		30,
		u.NAVY,
		u.heavy,
		u.MID
	)
	u.button("journal_done", Rect2(546, 707, 509, 65), "Back", "gold", "back", 33, true)


func finish(u: Drawing, a) -> void:
	var v: Voyage = a.voyage
	var stats := v.report()
	if a.radio.mentor.enabled and not v.challenge:
		u.panel(Rect2(827, 29, 690, 96), u.NAVY, 25)
		u.text(a.radio.clips.lesson_end, Rect2(851, 39, 643, 78), 28, u.GOLD, u.heavy, u.MID)
	if not u.reduced:
		for burst in 4:
			var t := fposmod(a.animation * .62 + burst * .29, 1.)
			var col: Color = [u.GOLD, u.MINT, u.CORAL, u.IVORY][burst]
			if a.animation < 6.3:
				for i in 14:
					var p := (
						Vector2([906, 1082, 1312, 1473][burst], 177 + (burst % 2) * 150)
						+ Vector2.UP.rotated(TAU * i / 14. + .24 * burst) * (1. - (1. - t) * (1. - t)) * 161.
						+ Vector2.DOWN * t * t * 63.
					)
					u.star(p.x, p.y, 10. * (1. - t), Color(col, 1. - t))
	u.box(Rect2(59, 106, 704, 695), u.PAPER, u.NAVY, 35, 6)
	u.face("pixel", 411, 117, 146.)
	u.label(v.step.task, 411, 257, 61, u.INK, u.DISPLAY, 616.)
	if v.challenge:
		u.label("%d points" % v.points, 411, 351, 55, u.TEAL)
		u.label("%d of %d correct calls" % [v.signals, v.possible], 411, 429, 34, u.NAVY, u.heavy, 601.)
		u.label("Best individual streak   %d" % v.record, 411, 491, 33, u.SLATE, u.heavy)
		u.label(
			(
				("New personal best!" if a.record_broken else "Best score   %d" % a.settings.best)
				if v.crew == 1
				else "Crew total   •   %d players" % v.crew
			),
			411,
			550,
			31,
			u.TEAL,
			u.heavy,
			620.
		)
		u.button("replay", Rect2(138, 606, 546, 78), "Sail again", "gold", "again", 39, true)
	else:
		var outcome: String = [
			"Marrow shared a drop of oil. The small lamp is lit!",
			"One lamp shines. The crew is safe!",
			"Two lamps shine across the channel!",
			"All three lamps shine across the sea!"
		][v.lanterns]
		u.text(outcome, Rect2(120, 302, 582, 98), 36, u.NAVY, u.heavy, u.MID)
		for i in 3:
			u.star(337 + i * 74, 436, 28, u.ORANGE if i < v.lanterns else Color("b5c9c5"))
		u.panel(Rect2(134, 483, 555, 78), u.INK, 20)
		u.icon("drop", 186, 521, 42, u.GOLD)
		u.label("%d oil" % stats.oil, 285, 521, 34, u.CREAM, u.DISPLAY, 170)
		u.icon("flag", 414, 521, 40, u.MINT)
		u.label("%d / %d calls" % [v.signals, v.possible], 558, 521, 31, u.CREAM, u.DISPLAY, 224)
		u.button("report", Rect2(139, 604, 544, 77), "Crew report", "gold", "book", 38, true)
	u.button("home", Rect2(209, 713, 404, 57), "Return to port", "white", "home", 29)


func report(u: Drawing, a) -> void:
	var v: Voyage = a.voyage
	var stats := v.report()
	a.hud.menus.sheet("Crew report", "book", Rect2(185, 46, 1230, 809))
	u.label("Last Door", 265, 222, 37, u.TEAL, u.DISPLAY, 401, u.LEFT)
	u.label("First vote", 899, 222, 32, u.SLATE, u.heavy, 262)
	u.label("Tries", 1215, 222, 32, u.SLATE, u.heavy, 204)
	var skills := ["Predict from examples", "Check new days", "Notice missing evidence", "Read an 80% forecast"]
	for i in stats.seals.size():
		var row: Array = stats.seals[i]
		var y: float = 302. + i * 66.
		u.panel(Rect2(251, y - 29, 1091, 58), Color("dff2ec") if row[0] * 4 >= row[1] * 3 else u.CREAM, 15)
		u.label(skills[i], 275, y, 29, u.INK, u.heavy, 575, u.LEFT)
		u.label("%d of %d right" % [row[0], row[1]], 899, y, 28, u.INK, u.heavy, 297.)
		u.label(str(row[2]), 1215, y, 30, u.NAVY)
	u.label(
		"Average load    •    Strong forecasts  %.1f     /     Weaker forecasts  %.1f" % [stats.high, stats.low],
		800,
		586,
		27,
		u.INK,
		u.heavy,
		1072.
	)
	u.label(
		(
			"Held back in fog    %d of %d     •     Race oil    Crew %+d    /    GLOSS %+d"
			% [stats.holds, stats.fog, stats.crew_gain, stats.rival_gain]
		),
		800,
		642,
		27,
		u.INK,
		u.heavy,
		1072.
	)
	u.label(
		(
			"Strait   •   %d of %d big loads missed     /     Count puzzles with hints   %d of 2"
			% [stats.missed, stats.big, stats.hints]
		),
		800,
		701,
		26,
		u.SLATE,
		u.heavy,
		1073.
	)
	u.button("journal_done", Rect2(362, 746, 337, 69), "Back", "white", "back", 32, true)
	u.button("cargo_lab", Rect2(764, 746, 463, 69), "Try the cargo lab", "gold", "wheel", 32)
