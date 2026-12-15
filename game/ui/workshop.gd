extends RefCounted
## Each plan is a rule for three visible buckets, not a list of six guesses.
const Drawing := preload("res://ui/faces.gd")
const Trial := preload("res://core/cargo_lab.gd")
const Seats := preload("res://app/stations.gd")


func draw(u: Drawing, a) -> void:
	var m: Trial = a.lab
	u.box(Rect2(32, 25, 334, 78), u.NAVY, u.INK, 24, 4)
	u.icon("wheel", 80, 63, 48, u.HONEY)
	u.label("Cargo lab", 213, 62, 40, u.IVORY)
	for i in 3:
		var f: Dictionary = m.forecasts[i]
		var x := 423. + 301. * i
		var active := m.cursor == i and m.phase == "pack"
		u.box(Rect2(x, 25, 280, 76), u.NAVY, u.HONEY if active else u.INK, 22, 4)
		u.label("%d of %d" % [f.n, f.of], x + 77, 62, 30, u.GOLD if active else u.IVORY)
		crate(u, Vector2(x + 166., 63.), 30.)
		var value: String = "?" if active else "–"
		var stakes: Array = m.rules[i] if i < m.rules.size() else []
		if m.crew == 1 and active and a.seats.all_chosen:
			stakes = [a.seats.values[0] + 1]
		if stakes:
			value = str(stakes[0]) if m.crew == 1 else "%.1f" % a.voyage.mean(stakes)
		u.label(value, x + 226, 62, 32, u.MINT, u.DISPLAY, 83.)
	u.medallion("lab_help", 1405, 63, "help")
	u.medallion("pause", 1512, 63, "pause")
	if m.phase == "pack":
		packing(u, a, m)
	else:
		score(u, a, m)
	if m.crew > 1 and m.phase != "run":
		crew_bar(u, a, m)


func crate(u: Drawing, p: Vector2, w: float) -> void:
	var r := Rect2(p - Vector2.ONE * w * .5, Vector2.ONE * w)
	u.panel(r, u.ORANGE, 6, u.NAVY, 2)
	u.panel(r.grow(-3), Color.TRANSPARENT, 4, u.GOLD, 3)
	var d := w * .31
	u.line(p.x - d, p.y + d, p.x + d, p.y - d, u.GOLD, 3.)


func packing(u: Drawing, a, m: Trial) -> void:
	var group := m.crew > 1
	var f: Dictionary = m.forecasts[m.cursor]
	u.box(Rect2(54, 149, 785, 518 if group else 641), u.PAPER, u.INK, 33, 5)
	u.face("marrow", 143, 206, 102.)
	u.label("Set a rule   •   %d of 3" % (m.cursor + 1), 223, 210, 43, u.INK, u.DISPLAY, 555, u.LEFT)
	u.weather_pair(f, 104, 288, true)
	u.label("Pixel calls %s    •    %d of %d" % [f.call, f.n, f.of], 102, 357, 39, u.TEAL, u.DISPLAY, 678, u.LEFT)
	u.odds(103, 397, 684, f, 47.)
	u.label("Oil per trip if right   /   if wrong", 446, 490, 28, u.SLATE, u.heavy, 669)
	for i in 3:
		var r := Rect2(100. + i * 235, 527, 219, 101)
		var name_key := "1 crate" if not i else "%d crates" % (i + 1)
		var hover := not group and u.target("lab" + str(i), r, i == 0)
		var selected: bool = not group and a.seats.values[0] == i
		u.box(r, u.GOLD if selected else u.CREAM, u.TEAL if hover else u.NAVY, 19, 4)
		u.label(name_key, r.get_center().x, 558, 33, u.INK)
		u.label("+%d  /  %d" % [i + 1, m.generator.pay(i + 1, false)], r.get_center().x, 597, 26, u.SLATE, u.heavy)
	if not group:
		if a.seats.all_chosen:
			var label := "Use this load" if m.cursor < 2 else ("Replay the test" if m.reusing else "Run the test")
			u.button("lab_confirm", Rect2(195, 668, 500, 76), label, "gold", "check", 35, true)
		else:
			u.label("Pick one load for every trip like this.", 447, 704, 30, u.TEAL, u.heavy, 683)
	u.box(Rect2(917, 165, 579, 174), u.NAVY, u.INK, 28, 4)
	var task: String = [
		"Both outcomes tied. Pixel calls storm to break a tie. How much will you carry?",
		"Seven storms in ten. A big load pays more, but a miss costs more too.",
		"Nine clear days in ten. Test your three rules on the same weather as your old loads."
	][m.cursor]
	u.text(task, Rect2(944, 173, 524, 155), 30, u.IVORY, u.heavy, u.MID)


func net(value: float) -> String:
	return "%+.1f" % value if absf(value) > .049 else "0.0"


func score(u: Drawing, a, m: Trial) -> void:
	var done := m.phase == "results"
	var group := m.crew > 1
	u.box(Rect2(77, 135, 1446, 540 if group else 681), u.PAPER, u.NAVY, 35, 5)
	u.label(
		"Same weather, two plans" if done else "Testing both plans", 126, 192, 44, u.INK, u.DISPLAY, 699., u.LEFT
	)
	u.label("Oil change per player. Losses below zero count.", 1467, 192, 27, u.SLATE, u.heavy, 666., u.RIGHT)
	u.line(124, 234, 1475, 234, Color("b9d7ca"), 3)
	u.label("Days", 135, 269, 29, u.SLATE, u.heavy, 202., u.LEFT)
	u.label("Old loads", 508, 269, 28, u.SLATE, u.heavy)
	u.label("New rules", 723, 269, 28, u.SLATE, u.heavy)
	for i in 2:
		var y := 338. + 86. * i
		var gain: Vector2 = m.replay if not i else m.fresh
		var title := "6 original" if not i else ("%d / 60 tests" % m.count)
		u.panel(Rect2(123, y - 36, 713, 73), Color("d7eee9") if not i else u.INK, 17)
		u.label(title, 147, y, 33, u.NAVY if not i else u.CREAM, u.DISPLAY, 271, u.LEFT)
		u.label(net(gain.x), 510, y, 37, u.NAVY if not i else u.IVORY, u.DISPLAY, 193.)
		u.label(net(gain.y), 723, y, 37, u.TEAL if not i else u.MINT, u.DISPLAY, 193.)
	u.panel(Rect2(873, 249, 600, 216), u.NAVY, 24)
	u.label("Test days   •   Pixel’s correct calls", 1174, 281, 29, u.CREAM, u.DISPLAY, 532.)
	for i in 3:
		var f: Dictionary = m.forecasts[i]
		var y := 333. + 48. * i
		u.label("%d of %d" % [f.n, f.of], 952, y, 26, u.MINT, u.heavy, 127)
		var pitch := 247. / m.quota[i]
		for k in m.quota[i]:
			var fill := u.SLATE
			if k < m.totals[i]:
				fill = u.MINT if k < m.hits[i] else u.CORAL
			u.panel(Rect2(1041 + k * pitch, y - 11, pitch - 2., 22), fill, 3)
		u.label("%d / %d" % [m.hits[i], m.totals[i]], 1374, y, 29, u.IVORY, u.DISPLAY, 141)
	var note := "Each set has the same mix of forecasts. The weather is drawn again for every test day."
	if done:
		note = m.takeaway()
	u.text(note, Rect2(128, 478, 1337, 78), 28, u.INK, u.heavy, u.MID)
	if not done:
		u.button("lab_confirm", Rect2(535, 570, 530, 69), "See results now", "gold", "next", 32, true)
		return
	for i in 3:
		var r := Rect2(162. + 432. * i, 568, 407, 70)
		if group:
			u.panel(r, u.CREAM, 17, u.SLATE, 4)
			u.label("%d    %s" % [i + 1, Trial.ACTIONS[i]], r.get_center().x, 603, 33, u.NAVY)
		else:
			u.button(
				"lab" + str(i),
				r,
				Trial.ACTIONS[i],
				"gold" if a.seats.values[0] == i else "white",
				["again", "sun", "book"][i],
				33,
				i == 0
			)
	if not group:
		if a.seats.all_chosen:
			u.button("lab_confirm", Rect2(564, 699, 472, 71), "Go", "gold", "next", 36, true)
		else:
			u.label(
				"Repack uses the same test. Fresh days gives you another set.",
				800,
				727,
				28,
				u.SLATE,
				u.heavy,
				1284.
			)


func crew_bar(u: Drawing, a, m: Trial) -> void:
	var st: Seats = a.seats
	var manual: bool = a.settings.manual_confirm
	var prompt := (
		"Pick a load for all trips like this."
		if m.phase == "pack"
		else "Vote on what to try next. Ties return to the report."
	)
	prompt += "  Tap to cycle.  " + ("Enter to lock in." if manual else "Hands off for 2 seconds.")
	u.box(Rect2(23, 695, 1554, 185), u.NAVY, u.INK, 31, 4)
	u.label(prompt, 658 if manual else 800, 735, 31, u.CREAM, u.heavy, 1172. if manual else 1476.)
	if manual and st.all_chosen:
		u.button("lab_confirm", Rect2(1289, 708, 238, 54), "Lock in", "gold", "check", 28, true)
	var pitch := minf(182., 1500. / m.crew)
	for i in m.crew:
		var value: int = st.values[i]
		var copy := "" if value < 0 else str(value + 1)
		u.chip(
			i,
			800. + (i - (m.crew - 1) * .5) * pitch,
			814,
			Seats.cap(st.devices[i]),
			copy,
			value >= 0,
			1. - st.press_age[i] * 3.,
			pitch - 11.
		)
	if st.all_chosen and not manual:
		u.panel(Rect2(71, 865, maxf(1., 1458. * st.settle / st.timeout), 7), u.GOLD, 4)


func pause_menu(u: Drawing, a) -> void:
	u.menus.sheet("Cargo lab paused", "pause", Rect2(355, 80, 890, 735))
	u.label("Your voyage and report are safe.", 800, 282, 35, u.TEAL, u.heavy, 761)
	u.button("resume", Rect2(514, 348, 572, 81), "Resume", "gold", "play", 41, true)
	u.button("settings", Rect2(416, 480, 370, 75), "Settings", "white", "settings", 33)
	if a.in_crew():
		u.button("repair", Rect2(814, 480, 370, 75), "Pair again", "white", "crew", 33)
	else:
		u.button("lab_help", Rect2(814, 480, 370, 75), "How to play", "white", "help", 33)
	u.button("lab_report", Rect2(507, 618, 586, 75), "Return to report", "ink", "book", 33)
	u.label("Your trial ends when you leave the lab.", 800, 751, 28, u.SLATE, u.heavy, 735)


func help(u: Drawing) -> void:
	u.menus.sheet("Cargo lab", "wheel", Rect2(205, 57, 1190, 784))
	var lines := [
		[
			"Pack",
			"Set a load for each of three forecasts. More crates earn more oil on a hit, but cost more on a miss."
		],
		[
			"Compare",
			"First replay the six Strait trips. Then take the same mix of loads on 60 test days. Both plans face the same weather."
		],
		[
			"Crew",
			"Your crew size may have changed. We average the oil change per player on each trip, even below zero."
		],
		[
			"Test",
			"Repack changes the loads on the same weather. Fresh days tests your rules on new weather. Your saved voyage stays safe."
		]
	]
	for i in lines.size():
		var y := 244. + 130. * i
		u.label(lines[i][0], 278, y, 34, u.TEAL, u.DISPLAY, 219, u.LEFT)
		u.text(lines[i][1], Rect2(513, y - 55, 808, 113), 29, u.NAVY, u.heavy)
	u.button("lab_back", Rect2(606, 731, 388, 68), "Got it", "gold", "check", 33, true)
