extends RefCounted
## The chart remains the input surface. Pixel can suggest an experiment,
## but the crew owns the cargo, the heading and the final signal.
const Inquiry := preload("res://core/inquiry.gd")
const Drawing := preload("res://ui/faces.gd")
const Voice := preload("res://ui/radio_voice.gd")
const Status := preload("res://ui/radio_menu.gd")
const ACTIONS := {
	"claim": "Send signal",
	"load": "Load the boat",
	"miss": "Try again",
	"review": "Tell Pixel",
	"transfer": "Send signal",
	"results": "Go"
}
const COSTS := ["Always  +1", "Clear  +3     Storm  0", "Clear  +5     Storm  −2"]
const SIGNS := ["First signal", "Second signal", "New captain"]
var menus := Status.new()
var ring := Voice.new()


func menu(u: Drawing, a, overlay) -> void:
	menus.show(u, a, overlay)


func draw(u: Drawing, a) -> void:
	var s: Inquiry = a.survey
	if s.phase == "sail":
		a.hud.chart.board(u, a)
		chart(u, a, s)
	else:
		u.draw_rect(Rect2(0, 0, 1600, 900), Color("061c385e"))
		panel(u, a, s)
	toolbar(u, a, s)
	if a.radio.helm.enabled:
		ring.draw(u, a)
	elif s.crew > 1:
		var copy := ""
		if s.phase in ["claim", "load", "transfer", "review"]:
			copy = "Tap to choose 1, 2 or 3. Tap again to change."
		elif s.phase == "results":
			copy = "Tap to choose More or Port. Ties keep sailing."
		a.hud.chart.crew(u, a, copy)
	elif s.phase != "sail":
		solo(u, a, s)


func toolbar(u: Drawing, a, s: Inquiry) -> void:
	u.box(Rect2(32, 23, 658, 80), u.NAVY, u.INK, 26., 4.)
	if s.phase == "sail":
		u.icon("compass", 78, 63, 48, u.HONEY)
		u.label("Find", 122, 62, 37, u.GOLD, u.DISPLAY, 95., u.LEFT)
		u.weather_pair({"wind": s.goal[0], "sky": s.goal[1]}, 220, 64)
	else:
		u.icon("radio", 83, 62, 47, u.MINT)
		u.label("PIXEL", 124, 64, 33, u.MINT, u.DISPLAY, 122, u.LEFT)
		var name: String = Inquiry.NAMES[s.route] if s.phase != "claim" or s.chosen_route else "Open channel"
		if s.next_route:
			name = "Next   /   " + Inquiry.NAMES[s.next_route]
		u.label(name, 262, 64, 34, u.CREAM, u.DISPLAY, 393, u.LEFT)
	u.box(Rect2(712, 23, 218, 80), u.NAVY, u.INK, 26., 4.)
	u.icon("light", 756, 62, 47, u.HONEY)
	u.label("%d" % s.power(), 831, 62, 37, u.IVORY, u.DISPLAY, 95.)
	for i in 3:
		u.dot(893, 43 + i * 20, 7., u.GOLD if i < s.leg else u.SLATE)
	u.button("radio_tools", Rect2(960, 26, 202, 66), "Ask Pixel", "foam", "radio", 30)
	u.medallion(
		"radio_voice", 1218, 63, "audio" if a.radio.voice else "mute", 34., u.TEAL if a.radio.voice else u.NAVY
	)
	u.medallion("radio_repeat", 1313, 63, "again")
	u.medallion("notebook", 1408, 63, "book")
	u.medallion("pause", 1509, 63, "pause")


func chart(u: Drawing, a, s: Inquiry) -> void:
	if s.hints:
		for i in 3:
			var node: MeshInstance3D = a.sea.soundings.stations[i]
			var p: Vector2 = a.sea.camera.unproject_position(Vector3(node.position.x, .0, node.position.z))
			for axis in 2:
				var yes: bool = s.buoys[i][axis] == s.goal[axis]
				var x := p.x + (-64. if axis == 0 else 91.)
				u.dot(x, p.y - 83, 16, u.NAVY)
				u.icon("check" if yes else "minus", x, p.y - 83, 22, u.MINT if yes else u.CORAL)
	if a.radio.helm.enabled:
		return
	if s.crew == 1:
		u.box(Rect2(111, 711, 1378, 165), u.NAVY, u.INK, 31, 3)
		var mode := "Arrows to steer    •    Click a flag or press 1, 2, 3"
		if u.controller:
			mode = "Steer with left stick   •   Pick with D-pad  ←  ↑  →"
		if s.chosen >= 0:
			mode = "Sailing to %s   •   Steer to take over" % ["A", "B", "C"][s.chosen]
		if s.pilot.grounded > 0.:
			mode = "Shallow water! Steer away from the rocks."
		u.label(mode, 643, 817, 30, u.CREAM, u.heavy, 907.)
		u.button(
			"field_boost",
			Rect2(1121, 786, 314, 57),
			"A  Boost" if u.controller else "Space  Boost",
			"gold",
			"next",
			30
		)
		u.label(a.radio.spoken_caption(), 800, 754, 32, u.MINT, u.heavy, 1297.)
	elif a.radio.caption != a.radio.prompt and a.radio.caption != "moving":
		u.panel(Rect2(190, 113, 1220, 49), u.NAVY, 18)
		u.label(a.radio.spoken_caption(), 800, 137, 28, u.MINT, u.heavy, 1180.)


func title_for(s: Inquiry) -> String:
	match s.phase:
		"claim":
			return "Read the sky"
		"load":
			if s.replay_day:
				return "Replay   /   Day %d" % s.replay_day
			return "Test delivery" if s.leg == 2 else "Fresh weather"
		"miss":
			return "Wrong buoy"
		"receipt":
			var source := "Day %d" % s.replay_day if s.replay_day else "Test day" if s.leg == 3 else "Fresh day"
			return source + "   /   " + str(s.samples[-1][2]).capitalize()
		"review":
			return "Signal the fleet"
		"coach":
			return "Check both logs"
		"transfer":
			return "New captain"
	return "Lights delivered"


func panel(u: Drawing, a, s: Inquiry) -> void:
	var box := Rect2(130, 144, 1340, 508)
	u.box(box, u.PAPER, u.NAVY, 40., 7.)
	u.panel(Rect2(135, 148, 1330, 151), u.INK, 34.)
	u.draw_rect(Rect2(135, 228, 1330, 72), u.INK)
	u.face("pixel", 235, 222, 128., s.phase != "miss")
	u.label(title_for(s), 338, 188, 35, u.GOLD, u.DISPLAY, 628., u.LEFT)
	var part := mini(2, maxi(0, s.leg - int(s.phase in ["receipt", "review", "coach"])))
	var tag: String = SIGNS[part] if s.phase != "results" else "Crew report"
	if s.phase == "transfer":
		tag = "Independent test"
	if a.radio.caption != a.radio.prompt:
		tag = "Pixel replies"
	if a.radio.study.watch.active:
		tag = "Lookout duty"
	u.label(tag, 1413, 188, 26, u.MINT, u.heavy, 411., u.RIGHT)
	u.text(a.radio.spoken_caption(), Rect2(338, 212, 1078, 80), 32, u.IVORY, u.heavy)
	match s.phase:
		"miss":
			miss(u, s)
		"receipt":
			if a.radio.study.watch.active:
				lookout(u, s, a.radio.study.watch.revealed)
			else:
				delivery(u, s)
		"results":
			report(u, s)
		_:
			evidence(u, s)
	var choices := s.options()
	if choices:
		var pitch := 423. if choices.size() == 3 else 530.
		for i in choices.size():
			var x := 800. + (i - (choices.size() - 1) * .5) * pitch
			var selected: bool = s.crew == 1 and a.seats.values[0] == i
			var r := Rect2(x - pitch * .5 + 12, 524, pitch - 24, 87)
			var copy: String = str(i + 1) + "   " + str(choices[i])
			if a.radio.home_seats and s.phase == "results" and i == 1:
				copy = "2   Back to voyage"
			if s.crew == 1 and not a.radio.helm.enabled:
				u.button(
					"field" + str(i),
					r,
					copy,
					"gold" if selected else "white",
					"check" if selected else "",
					33,
					i == 0
				)
			else:
				u.panel(r, u.INK, 23, u.NAVY, 4)
				u.dot(r.position.x + 47, 567, 26, u.GOLD)
				u.label(str(i + 1), r.position.x + 47, 567, 32, u.NAVY)
				u.label(
					(
						choices[i]
						if s.phase != "results"
						else (
							"Sail again" if i == 0 else "Back to voyage" if a.radio.home_seats else "Return to port"
						)
					),
					x + 31,
					567,
					32,
					u.CREAM,
					u.DISPLAY,
					pitch - 129
				)


func evidence(u: Drawing, s: Inquiry) -> void:
	if s.phase == "claim":
		var known := s.model.forecast("gusty", "dark")
		u.weather_pair(known, 243, 376, true)
		u.label("Storms   7 / 10", 475, 443, 40, u.INK, u.DISPLAY, 465.)
		u.odds(782, 369, 583, known, 69.)
		return
	var caption := s.evidence()
	if s.phase == "load":
		u.label(caption, 800, 358, 40, u.NAVY, u.DISPLAY, 1211.)
		for i in 3:
			var x := 800. + (i - 1) * 423.
			var n: int = [1, 3, 5][i]
			for lamp in n:
				u.icon("light", x + (lamp - (n - 1) * .5) * 42., 418, 39, u.ORANGE)
			u.label(COSTS[i], x, 477, 29, u.INK, u.heavy, 393.)
		return
	u.label(caption, 800, 359, 36, u.NAVY, u.DISPLAY, 1224.)
	if s.forecast.fog:
		u.panel(Rect2(342, 410, 916, 65), Color("d8f0ec"), 18)
		u.label("Sky-only guesses mix different winds.", 800, 442, 31, u.TEAL, u.heavy, 872.)
	elif s.route == "wind":
		u.odds(237, 410, 526, s.model.forecast("gusty", "dark"), 58.)
		u.odds(855, 410, 524, s.model.forecast("calm", "dark"), 58.)
	else:
		u.odds(449, 410, 706, s.forecast, 62.)
	if s.phase == "coach":
		u.label(
			(
				"Compare the clues, then try a signal together."
				if s.review_tries < 2
				else "Take that idea to a new captain."
			),
			800,
			565,
			38,
			u.TEAL,
			u.DISPLAY,
			1225.
		)


func miss(u: Drawing, s: Inquiry) -> void:
	for i in 2:
		var x := 493. + 611. * i
		u.label("Wanted" if i == 0 else "We found", x, 376, 39, u.TEAL if i == 0 else u.SLATE, u.DISPLAY, 490.)
		var day: Array = s.goal if i == 0 else s.near_miss
		u.weather_pair({"wind": day[0], "sky": day[1]}, x - 221, 456, true)
	u.panel(Rect2(334, 526, 932, 72), u.CREAM, 22)
	u.label("Cargo safe   •   No observation added", 800, 562, 36, u.NAVY, u.DISPLAY, 883.)


func delivery(u: Drawing, s: Inquiry) -> void:
	var d: Dictionary = s.deliveries[-1]
	var result: String = d.reading[2]
	u.dot(273, 414, 68, u.INK)
	u.icon(result, 273, 414, 87, u.HONEY if result == "clear" else u.IVORY)
	u.weather_pair({"wind": d.reading[0], "sky": d.reading[1]}, 396, 368, true)
	var note := (
		"Replay only   •   Counts unchanged"
		if d.replay
		else "Test only   •   Kept out of training" if d.holdout else "New log   •   " + s.exact_text(s.forecast)
	)
	u.label(note, 398, 450, 31, u.INK, u.heavy, 648., u.LEFT)
	u.panel(Rect2(1076, 340, 311, 131), u.INK, 28)
	u.icon("light", 1132, 399, 66, u.GOLD)
	u.label("%+d" % s.last_change, 1262, 406, 62, u.MINT if s.last_change >= 0 else u.HONEY, u.DISPLAY, 155.)
	var gap := minf(228., 1216. / s.crew)
	for i in s.crew:
		var x := 800. + (i - (s.crew - 1) * .5) * gap
		u.panel(Rect2(x - gap * .5 + 5., 515, gap - 10, 88), u.NAVY, 19)
		u.label("%d   %s" % [i + 1, ["Box", "Deck", "Tow"][d.cargo[i]]], x, 541, 25, u.SEATS[i], u.heavy, gap - 15.)
		u.label("%+d" % d.delta[i], x, 578, 32, u.IVORY, u.DISPLAY, gap - 15.)


func report(u: Drawing, s: Inquiry) -> void:
	var signals: int = s.transfer.count(Inquiry.EXPECTED[s.route])
	var rows := [
		[str(s.power()), "Lights home"],
		["%d / %d" % [s.first_try, s.crew], "First review"],
		["%d / %d" % [signals, s.crew], "New captain"]
	]
	for i in 3:
		var x := 800. + 402. * (i - 1)
		u.label(rows[i][0], x, 359, 47, u.TEAL, u.DISPLAY, 349.)
		u.label(rows[i][1], x, 406, 28, u.NAVY, u.heavy, 375.)
	var advice := {
		"twins": "Storms lead, but even matching days can turn out differently.",
		"ice": "No ice matches yet. Seek ice days before relying on the forecast.",
		"wind": "Match the wind and the sky. The two groups have different storm rates.",
		"thin": "Two records are useful clues. Try more days before you trust the pattern."
	}
	u.label(advice[s.route], 800, 472, 30, u.TEAL, u.heavy, 1194.)


func solo(u: Drawing, a, s: Inquiry) -> void:
	var ready: bool = a.seats.all_chosen or s.options().is_empty()
	var action: String = ACTIONS.get(s.phase, "Next")
	var copy := "Pick a signal with 1, 2, 3 or click a card."
	match s.phase:
		"load":
			copy = "Pack your lights. A storm can wash loose cargo away."
		"miss":
			copy = "We kept the same cargo. Try both clues."
		"receipt":
			copy = (
				"The second buoy has the same wind and sky."
				if s.route == "twins" and s.leg == 1
				else "What can this one day tell you?"
			)
		"coach":
			copy = "Read the two groups before sending another signal."
		"results":
			copy = "First answers only. Open the book to see all three trips."
	if a.radio.caption != a.radio.prompt:
		copy = a.radio.clips[a.radio.prompt]
	u.box(Rect2(124, 715, 1352, 125), u.NAVY, u.INK, 31, 3)
	u.text(copy, Rect2(165, 738, 854, 78), 30, u.CREAM, u.heavy, u.MID)
	if ready:
		u.button("field_confirm", Rect2(1054, 740, 374, 69), action, "gold", "next", 35, s.options().is_empty())
	else:
		u.panel(Rect2(1054, 740, 374, 69), u.INK, 21)
		u.label("Choose first", 1241, 775, 31, Color("bfcfd5"), u.heavy, 344.)


func lookout(u: Drawing, s: Inquiry, scaffold: bool) -> void:
	var counting := s.lesson_route in ["thin", "ice"]
	for i in 2:
		var d: Dictionary = s.deliveries[i]
		var reading: Array = d.reading
		var y := 359. + 96. * i
		u.panel(Rect2(175, y - 42, 1250, 84), Color("d7eeef"), 22)
		u.label("Trip " + str(i + 1), 265, y, 33, u.NAVY)
		if scaffold and not counting:
			var area := Rect2(354, y - 38, 495, 76) if s.lesson_route == "wind" else Rect2(857, y - 38, 289, 76)
			u.panel(area, u.GOLD, 19)
		u.weather_pair({"wind": reading[0], "sky": reading[1]}, 376, y, true)
		u.dot(922, y, 32, u.INK)
		u.icon(reading[2], 922, y, 47, u.GOLD if reading[2] == "clear" else u.IVORY)
		u.label("Clear" if reading[2] == "clear" else "Storm", 981, y, 33, u.INK, u.heavy, 139, u.LEFT)
		u.panel(Rect2(1170, y - 32, 223, 64), u.INK, 19)
		u.icon("light", 1212, y, 49, u.GOLD)
		var change: int = d.delta.reduce(func(total, v): return total + v, 0)
		u.label("%+d" % change, 1315, y, 39, u.MINT if change >= 0 else u.GOLD)
	if counting:
		var old: int = s.deliveries[0].before.exact
		u.panel(Rect2(175, 524, 1250, 89), u.INK, 22)
		u.label("In the old log", 338, 569, 32, u.CREAM, u.heavy, 246)
		u.label(str(old), 521, 569, 45, u.GOLD)
		for i in 2:
			u.label("+", 624 + 241 * i, 569, 37, u.IVORY)
			u.label("1 new day", 748 + 241 * i, 569, 32, u.MINT, u.heavy, 205)
		u.label("=", 1147, 569, 42, u.IVORY)
		u.label(str(s.forecast.exact) if scaffold else "?", 1284, 569, 47, u.GOLD)
	else:
		u.label(
			(
				"Follow the clues across both trips."
				if s.lesson_route == "wind"
				else "Two trips with matching clues. Compare the results."
			),
			800,
			562,
			37,
			u.INK,
			u.heavy,
			1200
		)
