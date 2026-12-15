extends RefCounted
## Expedition controls use the same coordinates as the projected 3D buoys.
const Drawing := preload("res://ui/faces.gd")
const Survey := preload("res://core/survey.gd")
const Soundings := preload("res://world/soundings.gd")
const Seats := preload("res://app/stations.gd")
const LETTERS := ["A", "B", "C"]
const AGAIN := ["More", "Port"]


func draw(u: Drawing, a) -> void:
	var s: Survey = a.survey
	var group := s.crew > 1
	if s.phase == "sail":
		board(u, a)
	else:
		u.draw_rect(Rect2(0, 0, 1600, 900), Color("041d378c"))
	u.box(Rect2(34, 25, 718, 79), u.NAVY, u.INK, 25, 4)
	u.icon("compass", 80, 62, 48, u.HONEY)
	u.label("Find", 128, 62, 36, u.GOLD, u.DISPLAY, 112., u.LEFT)
	u.weather_pair({"wind": s.goal[0], "sky": s.goal[1]}, 239, 62)
	u.box(Rect2(777, 25, 553, 79), u.NAVY, u.INK, 25, 4)
	u.label("Log", 855, 63, 34, u.IVORY)
	for i in 4:
		var x := 934. + i * 52.
		u.dot(x, 63, 18, u.SLATE)
		if i < s.mark:
			var d: Array = s.samples[s.set_no * 4 + i]
			var match_day: bool = d[0] == s.goal[0] and d[1] == s.goal[1]
			u.dot(x, 63, 18, u.MINT if match_day else u.GOLD)
			u.icon("check" if match_day else "minus", x, 63, 22, u.NAVY)
	u.label("%d exact" % s.forecast.exact, 1222, 64, 30, u.MINT, u.DISPLAY, 166.)
	u.medallion("notebook", 1403, 64, "book")
	u.medallion("pause", 1510, 64, "pause")
	match s.phase:
		"brief":
			brief(u, a)
		"receipt":
			receipt(u, a)
		"predict":
			forecast(u, a)
		"results":
			results(u, a)
	if group:
		crew(u, a)
	elif s.phase == "sail":
		u.box(Rect2(155, 753, 1290, 106), u.NAVY, u.INK, 31, 3)
		if s.pilot.grounded > .0:
			u.label("Shallow water! Steer away from the island.", 653, 804, 33, u.HONEY, u.heavy, 888.)
		elif s.chosen >= 0:
			u.label(
				"Heading to %s   •   Steer to take over" % LETTERS[s.chosen], 638, 804, 33, u.CREAM, u.heavy, 901.
			)
		else:
			u.label(
				(
					"Left stick to sail. D-pad  ←  ↑  →  picks A, B or C."
					if u.controller
					else "Use arrows to sail, click a buoy or press 1, 2, 3."
				),
				644,
				804,
				32,
				u.CREAM,
				u.heavy,
				904.
			)
		u.button(
			"field_boost",
			Rect2(1102, 774, 309, 63),
			"A  •  Boost" if u.controller else "Space  •  Boost",
			"gold",
			"next",
			30
		)


func board(u: Drawing, a) -> void:
	var s: Survey = a.survey
	var camera: Camera3D = a.sea.camera
	var moving := s.chosen != -1
	var ship := camera.unproject_position(a.sea.boat.position)
	var start := ship
	for point in s.pilot.waypoints:
		var end := camera.unproject_position(Vector3(point.x, 0, point.y))
		var span := start.distance_to(end)
		var n := maxi(2, roundi(span / 29.))
		for j in n:
			var p := start.lerp(end, float(j) / n)
			if p.distance_to(ship) < 78.:
				continue
			u.dot(p.x, p.y, 5.5, u.NAVY)
			u.dot(p.x, p.y, 4.1, u.HONEY)
		start = end
	for i in 3:
		var node: MeshInstance3D = a.sea.soundings.stations[i]
		var p := camera.unproject_position(Vector3(node.position.x, .0, node.position.z))
		var r := Rect2(p.x - 183., p.y - 155, 366., 70.)
		var hue: Color = Soundings.FLAGS[i]
		var selected: bool = s.chosen == i
		var hover := false
		if s.crew == 1 and not a.radio.helm.enabled:
			hover = u.target("field" + str(i), Rect2(r.position, Vector2(r.size.x, 209.)), i == 0)
		u.local(p.x, p.y)
		u.draw_set_transform(p, .0, Vector2(1., .754))
		var radius := 68. + (sin(s.wake_clock * 3. + i) * 3.7 if not u.reduced else 0.)
		u.loop(0, 0, radius + 3, u.NAVY, 5)
		u.loop(0, 0, radius, hue, 7.5)
		u.origin()
		u.line(p.x, p.y - 89., p.x, p.y - 59., u.NAVY, 5.)
		if hover or selected:
			u.panel(r.grow(7.), u.IVORY, 24)
		u.box(r, hue if selected else u.NAVY, u.NAVY, 20, 4)
		var x := r.position.x
		var y := r.get_center().y
		var fg := u.NAVY if selected else u.IVORY
		var icon_color := u.NAVY if selected else hue
		var data: Array = s.buoys[i]
		u.dot(x + 39., y, 23., u.NAVY if selected else hue)
		u.label(LETTERS[i], x + 39., y, 32, hue if selected else u.NAVY)
		u.icon(data[0], x + 94., y, 37, icon_color)
		u.label(data[0].capitalize(), x + 156., y, 28, fg, u.heavy, 89.)
		u.icon(data[1], x + 227., y, 38, icon_color)
		u.label(data[1].capitalize(), x + 297., y, 28, fg, u.heavy, 101.)
		if selected and moving:
			u.star(p.x, p.y - 68., 13., u.IVORY)


func brief(u: Drawing, a) -> void:
	var s: Survey = a.survey
	var group := s.crew > 1
	u.box(Rect2(220, 154, 1160, 508 if group else 633), u.PAPER, u.NAVY, 35, 6)
	u.face("pixel", 344, 236, 124.)
	u.label("Chart the ice wind", 457, 232, 57, u.NAVY, u.DISPLAY, 760., u.LEFT)
	var text := (
		"There’s no day with ice wind and a %s sky in my log. Find four records. Try to match both clues!"
		% s.goal[1]
	)
	u.text(text, Rect2(303, 329, 995, 116), 37, u.NAVY, u.heavy, u.MID)
	u.panel(Rect2(300, 476, 1000, 146), u.INK, 23)
	var action := (
		"Vote with your own button. Tap to cycle A, B, C. Most votes steer the ship. Ties are drawn at random."
		if group
		else "Use the arrow keys to sail to a buoy, or click it to follow a route. Space gives you a burst of speed."
	)
	if u.controller and not group:
		action = "Sail with the left stick. Press left, up or right on the D-pad for buoys A, B or C. Press A for a burst of speed."
	u.text(action, Rect2(330, 487, 940, 121), 31, u.IVORY, u.heavy, u.MID)
	if not group:
		u.button("field_confirm", Rect2(547, 658, 506, 79), "Set sail", "gold", "play", 39, true)


func receipt(u: Drawing, a) -> void:
	var s: Survey = a.survey
	var d: Array = s.samples[-1]
	var group := s.crew > 1
	var r := Rect2(195, 143, 1210, 529 if group else 648)
	u.box(r, u.PAPER, u.NAVY, 35, 6)
	u.dot(302, 230, 46, Soundings.FLAGS[s.chosen])
	u.label(LETTERS[s.chosen], 302, 230, 49, u.NAVY)
	u.label(
		"Both clues match!" if s.last_match else "A different pattern", 394, 228, 52, u.INK, u.DISPLAY, 891., u.LEFT
	)
	u.panel(Rect2(273, 309, 1054, 89), u.NAVY, 22)
	u.weather_pair({"wind": d[0], "sky": d[1]}, 331, 351)
	u.icon("next", 877, 351, 37, u.GOLD)
	u.icon("storm" if d[2] == "storm" else "sun", 988, 352, 58, u.GOLD)
	u.label("Storm" if d[2] == "storm" else "Clear", 1054, 350, 43, u.IVORY, u.DISPLAY, 218., u.LEFT)
	var n: int = s.forecast.exact
	var desc := (
		"No exact matches yet. Pixel can only check the sky."
		if not n
		else (
			"Exact matches   •   %d %s and %d clear"
			% [s.forecast.storms, "storm" if s.forecast.storms == 1 else "storms", n - s.forecast.storms]
		)
	)
	u.label(desc, 800, 457, 37, u.TEAL, u.DISPLAY, 1019)
	var line := (
		"This day counts toward the forecast. The test days will stay out of the log."
		if s.last_match
		else "This day went into the log. Only days with both clues count as exact matches."
	)
	if s.tie_break:
		line = (
			"The crew tied. Buoy %s won the draw. " % LETTERS[s.chosen]
			+ ("It matches both clues." if s.last_match else "It does not match both clues.")
		)
	u.text(line, Rect2(290, 509, 1020, 111), 31, u.INK, u.heavy, u.MID)
	if not group:
		u.button(
			"field_confirm",
			Rect2(507, 656, 586, 79),
			"Make a forecast" if s.mark == 4 else "Next buoy",
			"gold",
			"next",
			38,
			true
		)


func evidence(s: Survey) -> String:
	if not s.forecast.exact:
		return "No day matched both clues."
	var f := s.forecast
	return (
		"%d %s    •    %d clear    •    %d matching %s"
		% [f.storms, "storm" if f.storms == 1 else "storms", f.of - f.storms, f.of, "day" if f.of == 1 else "days"]
	)


func forecast(u: Drawing, a) -> void:
	var s: Survey = a.survey
	var group := s.crew > 1
	u.box(Rect2(156, 143, 1288, 526 if group else 651), u.PAPER, u.NAVY, 35, 6)
	u.label("What do your matches show?", 800, 221, 52, u.INK, u.DISPLAY, 1112)
	u.label(evidence(s), 800, 310, 38, u.TEAL, u.heavy, 1153)
	if s.forecast.exact:
		u.odds(324, 361, 954, s.forecast, 51.)
	u.text(
		"Pick the more common result. If the counts tie or there are no matches, pick “No leader”.",
		Rect2(233, 425, 1134, 85),
		30,
		u.INK,
		u.heavy,
		u.MID
	)
	for i in 3:
		var r := Rect2(213. + i * 397., 534, 377., 90.)
		if group:
			u.panel(r, u.CREAM, 18, u.SLATE, 3)
			u.label("%d   %s" % [i + 1, s.FORECASTS[i]], r.get_center().x, 579, 32, u.NAVY, u.DISPLAY, 352)
		else:
			u.button(
				"field" + str(i), r, s.FORECASTS[i], "gold" if a.seats.values[0] == i else "white", "", 35, i == 0
			)
	if not group:
		if a.seats.all_chosen:
			u.button("field_confirm", Rect2(477, 671, 646, 77), "Test on 20 new days", "gold", "play", 38, true)
		else:
			u.label(
				"Use the D-pad, then press A." if u.controller else "Click a choice or press Space to cycle.",
				800,
				711,
				30,
				u.SLATE,
				u.heavy,
				1050.
			)


func results(u: Drawing, a) -> void:
	var s: Survey = a.survey
	var group := s.crew > 1
	var score := s.outcome
	u.box(Rect2(123, 133, 1354, 542 if group else 660), u.PAPER, u.NAVY, 35, 6)
	var answer: String = s.FORECASTS[score.answer]
	var read: String = "You read the log correctly." if score.right else "Check your count again."
	if group:
		read = "%d of %d read the log correctly." % [score.right, s.crew]
	u.label("Your log   •   " + answer, 192, 194, 43, u.INK, u.DISPLAY, 613, u.LEFT)
	u.label(read, 1397, 195, 30, u.TEAL, u.heavy, 544, u.RIGHT)
	u.panel(Rect2(195, 244, 1210, 114), u.INK, 22)
	u.label("20 new days", 238, 282, 31, u.CREAM, u.DISPLAY, 249., u.LEFT)
	u.label(
		"%d %s" % [score.storms, "storm" if score.storms == 1 else "storms"],
		240,
		322,
		27,
		u.MINT,
		u.heavy,
		219.,
		u.LEFT
	)
	for i in 20:
		var wet: bool = score.days[i] == "storm"
		var x := 504. + i * 44.
		u.panel(Rect2(x - 19., 267, 39., 67), u.LILAC if wet else u.HONEY, 10)
		u.icon("storm" if wet else "sun", x, 300, 31, u.IVORY if wet else u.NAVY)
	for i in 2:
		var f := s.before if i == 0 else s.forecast
		var right: int = score.prior if not i else score.after
		var y := 413. + i * 69.
		var name_key := (
			"Before   •   Sky only" if not i else "After    •    " + ("Sky only" if f.fog else "Both clues")
		)
		u.label(name_key, 205, y, 29, u.INK, u.heavy, 327, u.LEFT)
		u.label("Calls " + f.call, 554, y, 30, u.INK, u.DISPLAY, 218., u.LEFT)
		u.panel(Rect2(796, y - 11., 351., 22), Color("d3e8e2"), 10)
		if right:
			u.panel(Rect2(796, y - 11., 351. * right / 20., 22), u.SLATE if not i else u.TEAL, 10)
		u.label("%d / 20 right" % right, 1397, y, 32, u.NAVY, u.DISPLAY, 213, u.RIGHT)
	var why := "Even with new evidence, a small sample can miss. Check another set of days."
	if s.forecast.fog:
		why = "No exact matches. Pixel still used only the sky. Try finding both clues."
	elif s.forecast.tie:
		why = "The log tied. Pixel uses storm to break a tie. That rule adds no evidence."
	elif s.forecast.exact <= 2:
		why = (
			"Just %d matching %s. These results can change with a few more records."
			% [s.forecast.exact, "day" if s.forecast.exact == 1 else "days"]
		)
	elif s.before.call == s.forecast.call:
		why = "Both calls were the same. More evidence does not always change a prediction."
	elif score.after > score.prior:
		why = "Your matching records helped on this set. Another set could give a different result."
	u.text(why, Rect2(205, 527, 1190, 102), 31, u.NAVY, u.heavy, u.MID)
	if not group:
		u.button("field_more", Rect2(293, 661, 526, 78), "Collect 4 more", "gold", "again", 36, true)
		u.button("home", Rect2(856, 661, 435, 78), "Return to port", "white", "home", 35)


func crew(u: Drawing, a, instruction := "") -> void:
	var s: Survey = a.survey
	var st: Seats = a.seats
	var voting: bool = a.field.vote(s)
	var manual: bool = voting and a.settings.manual_confirm
	var moving := s.phase == "sail" and s.chosen >= 0
	var prompt := "Press your button when you’re ready."
	if s.phase == "sail":
		if moving:
			prompt = (
				"Heading to %s%s   •   Tap once for a tailwind!"
				% [LETTERS[s.chosen], " by random draw" if s.tie_break else ""]
			)
		else:
			prompt = "Vote for a buoy. Tap to cycle A, B, C."
	elif s.phase == "predict":
		prompt = "Tap to choose 1, 2 or 3. Tap again to change."
	elif s.phase == "results":
		prompt = "Tap to choose More or Port. Ties keep sailing."
	if instruction:
		prompt = instruction
	if voting:
		if manual:
			prompt += "  Press Enter to lock in."
		else:
			prompt += "  Hands off for 2 seconds."
	u.box(Rect2(23, 697, 1554, 182), u.INK, u.NAVY, 29, 4)
	u.label(prompt, 649 if manual else 800, 735, 31, u.CREAM, u.heavy, 1155. if manual else 1477.)
	if manual and st.all_chosen:
		u.button("field_confirm", Rect2(1288, 708, 245, 51), "Lock in", "gold", "check", 27, true)
	var pitch := minf(178., 1500. / s.crew)
	for i in s.crew:
		var val: int = st.values[i]
		var active: bool = s.boosters[i] if moving else val >= 0
		var copy := "!ready" if active else ""
		if voting and active:
			copy = LETTERS[val] if s.phase == "sail" else AGAIN[val] if s.phase == "results" else str(val + 1)
		u.chip(
			i,
			800. + (i - (s.crew - 1) * .5) * pitch,
			814,
			Seats.cap(st.devices[i]),
			copy,
			active,
			1. - st.press_age[i] * 3.,
			pitch - 11.
		)
	if not manual and st.all_chosen:
		u.panel(Rect2(71, 865, maxf(1., 1458. * st.settle / st.timeout), 7), u.GOLD, 4.)


func guide(u: Drawing) -> void:
	u.menus.sheet("Field guide", "compass", Rect2(215, 60, 1170, 778))
	var rows := [
		[
			"Solo",
			"Use the arrows, WASD or the left stick to sail. Click a buoy or press 1, 2, 3 to steer automatically. Space or A boosts."
		],
		[
			"Crew",
			"Tap to choose A, B or C. Most votes win. A draw decides ties. Everyone can tap once to speed up the boat."
		],
		[
			"Match",
			"Check both wind and sky. Each buoy adds a day. With no matches, Pixel falls back to just the sky."
		],
		[
			"Test",
			"Both forecasts face the same twenty new days. They stay out of the log. Try four more buoys to collect more evidence."
		]
	]
	for i in 4:
		var y := 255. + 132. * i
		u.label(rows[i][0], 287, y, 34, u.TEAL, u.DISPLAY, 207, u.LEFT)
		u.text(rows[i][1], Rect2(475, y - 60, 847, 119), 29, u.NAVY, u.heavy)
	u.button("journal_done", Rect2(566, 727, 468, 66), "Back", "gold", "back", 32, true)


func notebook(u: Drawing, a) -> void:
	var s: Survey = a.survey
	u.menus.sheet("My records", "book", Rect2(177, 50, 1246, 806))
	u.label("Latest four days", 249, 216, 36, u.INK, u.DISPLAY, 476., u.LEFT)
	u.label(
		"%d collected   •   %d exact" % [s.samples.size(), s.forecast.exact],
		1350,
		215,
		32,
		u.TEAL,
		u.heavy,
		621.,
		u.RIGHT
	)
	for i in 4:
		var j: int = maxi(0, s.samples.size() - 4) + i
		var y := 303. + i * 76.
		u.panel(Rect2(247, y - 31., 1107, 64), Color("d7eeea"), 17.)
		u.label("Day %d" % (j + 1), 290, y, 27, u.SLATE, u.heavy, 148, u.LEFT)
		if j < s.samples.size():
			var d: Array = s.samples[j]
			u.weather_pair({"wind": d[0], "sky": d[1]}, 458, y, true)
			u.icon("storm" if d[2] == "storm" else "sun", 981, y, 49, u.NAVY)
			u.label(d[2].capitalize(), 1044, y, 31, u.INK, u.DISPLAY, 155., u.LEFT)
			if d[0] == s.goal[0] and d[1] == s.goal[1]:
				u.icon("check", 1288, y, 39, u.TEAL)
		else:
			u.label("Not collected", 626, y, 29, u.SLATE, u.body, 527., u.LEFT)
	u.label(evidence(s), 800, 639, 34, u.TEAL, u.heavy, 1091.)
	u.label(
		"The original log has 30 days with no ice wind. Test days never enter this log.",
		800,
		696,
		26,
		u.NAVY,
		u.body,
		1111.
	)
	if a.field.journal:
		u.button("journal_done", Rect2(369, 750, 364, 66), "Back", "gold", "back", 31, true)
		u.button("trials", Rect2(789, 750, 441, 66), "Compare tests", "foam", "compass", 31)
	else:
		u.button("journal_done", Rect2(570, 750, 460, 66), "Back", "gold", "back", 31, true)


func trials(u: Drawing, a) -> void:
	u.menus.sheet("Free sail tests", "compass", Rect2(177, 49, 1246, 805))
	u.label("Most recent sets   •   20 new days per test", 800, 221, 36, u.TEAL, u.DISPLAY, 1043)
	var records: Array = a.field.journal
	var width := [366., 644., 945., 1221.]
	for j in 4:
		u.label(
			["Test", "Exact matches", "At the start", "After collecting"][j],
			width[j],
			289,
			29,
			u.INK,
			u.heavy,
			259.
		)
	for i in records.size():
		var entry: Array = records[i]
		var y := 348. + 63. * i
		u.panel(Rect2(229, y - 27., 1141, 55), Color("b6f3e4") if i == records.size() - 1 else Color("d7eeea"), 16.)
		for j in 4:
			var item := str(entry[j]) + (" / 20" if j > 1 else "")
			u.label(item, width[j], y, 32, u.INK, u.DISPLAY, 235.)
	(
		u
		. text(
			"Each row uses different test days. Compare the two scores in the same row. More matches do not guarantee a better score.",
			Rect2(262, 634, 1076, 93),
			28,
			u.SLATE,
			u.heavy,
			u.MID
		)
	)
	u.button("trial_back", Rect2(546, 750, 508, 66), "Back to my records", "gold", "back", 31, true)
