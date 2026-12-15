extends RefCounted
const Inquiry := preload("res://core/inquiry.gd")
const Drawing := preload("res://ui/faces.gd")
const ROUTE_WORDS := {
	"twins": "Try the same clues", "wind": "Change the wind", "ice": "Sail into ice", "thin": "Try just two days"
}


func show(u: Drawing, a, m) -> void:
	match a.panel:
		"radio":
			m.sheet("Pixel’s classroom", "radio", Rect2(244, 36, 1112, 824))
			u.face("pixel", 414, 243, 126.)
			u.label("Come aboard. I’ll guide you.", 548, 211, 44, u.NAVY, u.DISPLAY, 704., u.LEFT)
			u.label("Ask me a question or try a new route with F2.", 548, 269, 29, u.TEAL, u.heavy, 735., u.LEFT)
			u.label("Three trips   /   Test an idea at sea", 800, 351, 32, u.INK, u.DISPLAY, 909.)
			u.button("radio_solo", Rect2(342, 395, 438, 76), "Solo radio", "gold", "play", 37, true)
			u.button("radio_crew", Rect2(820, 395, 438, 76), "Crew radio", "foam", "crew", 37)
			u.label("Full lesson   /   Take Pixel on your voyage", 800, 540, 32, u.INK, u.DISPLAY, 913.)
			u.button("teach_solo", Rect2(342, 584, 438, 76), "Guided solo", "white", "play", 36)
			u.button("teach_crew", Rect2(820, 584, 438, 76), "Guided crew", "white", "crew", 36)
			u.button(
				"radio_voice",
				Rect2(342, 725, 438, 65),
				"Pixel voice on" if a.radio.voice else "Pixel voice off",
				"ink",
				"audio" if a.radio.voice else "mute",
				30
			)
			u.label("Synthetic voice   •   Captions", 1031, 735, 26, u.TEAL, u.heavy, 450.)
			u.label(
				"Local voice tools ready" if a.radio.bridge else "No microphone needed",
				1031,
				778,
				26,
				u.SLATE,
				u.heavy,
				450.
			)
		"teach":
			m.sheet("Talk to Pixel", "radio", Rect2(218, 62, 1164, 778))
			u.text(a.radio.clips.get(a.radio.caption, ""), Rect2(310, 215, 980, 100), 34, u.INK, u.heavy, u.MID)
			var choices := [
				["ask_repeat", "Repeat", "again"],
				["ask_hint", "A clue", "help"],
				["ask_why", "Why?", "book"],
				["ask_twins", "Same clues", "storm"],
				["ask_ice", "Try ice", "ice"],
				["ask_wind", "Change wind", "gusty"]
			]
			for i in 6:
				var pick: Array = choices[i]
				u.button(
					pick[0],
					Rect2(293 + i % 3 * 344, 343 + i / 3 * 159, 321, 68),
					pick[1],
					"gold" if i == 0 else "foam" if i >= 3 else "white",
					pick[2],
					30,
					i == 0
				)
			u.label("Try a short experiment and return to this decision", 800, 460, 29, u.TEAL, u.heavy, 979.)
			u.button(
				"radio_voice",
				Rect2(308, 632, 462, 67),
				"Voice on" if a.radio.voice else "Voice off",
				"ink",
				"audio" if a.radio.voice else "mute",
				31
			)
			u.button(
				"teach_quiet",
				Rect2(829, 632, 462, 67),
				"Let Pixel guide" if a.radio.mentor.quiet else "Give us quiet time",
				"white",
				"radio",
				30
			)
			reading_choice(u, a)
		"radio_teacher":
			m.sheet("Take a break", "pause", Rect2(275, 169, 1050, 564), false)
			u.face("pixel", 800, 377, 120.)
			u.text(a.radio.clips.teacher, Rect2(356, 475, 890, 101), 38, u.NAVY, u.heavy, u.MID)
			u.button("back", Rect2(519, 594, 562, 76), "Ready with your teacher", "gold", "check", 34, true)
		"radio_tools":
			tools(u, a, m)
		"radio_book":
			m.sheet("Using the radio", "radio", Rect2(206, 63, 1188, 764))
			var instructions := [
				["Send", "Everyone makes a prediction. Your signals help choose the first experiment."],
				[
					"Load",
					"A box saves one light. Deck cargo earns three or zero. Towing earns five or costs up to two."
				],
				[
					"Sail",
					"Find both clues. A missed buoy costs no lights. Solo, use arrows or a flag. Crews vote and tap to boost."
				],
				[
					"Radio",
					"Choose Ask Pixel or F2 to try a new idea. A committed trip finishes first. The speaker button toggles the synthetic voice."
				],
				[
					"Check",
					"Compare both deliveries. Your last delivery tests a different idea. Only first answers count in the report."
				]
			]
			for i in instructions.size():
				u.label(instructions[i][0], 264, 253 + i * 121, 35, u.TEAL, u.DISPLAY, 156, u.LEFT)
				u.text(instructions[i][1], Rect2(434, 211 + i * 121, 894, 112), 27, u.INK, u.heavy)
		"notebook":
			notebook(u, a, m)


func tools(u: Drawing, a, m) -> void:
	m.sheet("Ask Pixel", "radio", Rect2(230, 67, 1140, 764))
	var s: Inquiry = a.survey
	var available: Array = a.radio.available(s, a.seats.values.count(-1) != s.crew)
	var unlocked: bool = a.seats.values.count(-1) == s.crew
	var immediate := (
		s.phase == "claim" or (unlocked and (s.phase == "transfer" or (s.phase == "load" and s.leg == 0)))
	)
	var guide := "Change my experiment" if immediate else "Queue the next experiment"
	if not available.has("twins") and not available.has("wind"):
		guide = "Route locked for the last delivery"
	u.label(guide, 800, 245, 38, u.INK, u.DISPLAY, 1010.)
	for i in 4:
		var id: String = Inquiry.ROUTES[i]
		var rect := Rect2(302 + i % 2 * 509, 301 + i / 2 * 97, 483, 70)
		if id in available:
			u.button("ask_" + id, rect, ROUTE_WORDS[id], "foam", ["again", "gusty", "ice", "sun"][i], 31)
		else:
			u.panel(rect, u.CREAM, 18)
			u.label(ROUTE_WORDS[id], rect.get_center().x, rect.get_center().y, 31, u.SLATE, u.DISPLAY, 459.)
	u.line(317, 512, 1283, 512, Color("c8dad8"), 4.)
	var commands := [
		["why", "Why?", "help"],
		["hint", "A clue", "compass"],
		["cargo", "My cargo", "light"],
		["example", "Example", "book"],
		["normal", "Reset speed", "play"] if s.slow_sailing else ["slow", "Slow boat", "anchor"],
		["repeat", "Repeat", "again"]
	]
	for i in 6:
		var row: Array = commands[i]
		u.button(
			"ask_" + row[0],
			Rect2(302 + i % 3 * 338, 552 + i / 3 * 89, 310, 63),
			row[1],
			"gold" if i == 0 else "white",
			row[2],
			30,
			i == 0
		)
	reading_choice(u, a)


func reading_choice(u: Drawing, a) -> void:
	if a.radio.voice:
		u.button("ask_slow_repeat", Rect2(302, 731, 310, 61), "Repeat slowly", "foam", "again", 29)
		u.label("Take your time. Pixel will never vote for you.", 964, 765, 27, u.TEAL, u.heavy, 652.)
	else:
		u.label("Wait as long as you like. Pixel will never vote for you.", 800, 770, 28, u.TEAL, u.heavy, 1012.)


func notebook(u: Drawing, a, m) -> void:
	var s: Inquiry = a.survey
	m.sheet("Radio log", "book", Rect2(174, 56, 1252, 790))
	var tags := ["Source", "Wind and sky", "Sea", "Lights"]
	var cols := [370., 762., 1060., 1250.]
	for i in 4:
		u.label(tags[i], cols[i], 226, 32, u.TEAL, u.DISPLAY, 287.)
	for i in 3:
		var y := 314. + i * 106.
		u.panel(Rect2(221, y - 46, 1158, 92), u.CREAM, 19)
		if i >= s.leg:
			u.label("Delivery %d   •   Unopened" % (i + 1), 800, y, 31, u.SLATE, u.heavy, 720.)
			continue
		var d: Dictionary = s.deliveries[i]
		var from := "Day %d replay" % d.replay if d.replay else "Held out" if d.holdout else "New sample"
		u.label(from, cols[0], y, 29, u.NAVY, u.DISPLAY, 267.)
		u.weather_pair({"wind": d.reading[0], "sky": d.reading[1]}, 515, y, true)
		u.icon(d.reading[2], cols[2], y, 53, u.TEAL if d.reading[2] == "storm" else u.ORANGE)
		var change := 0
		for n in d.delta:
			change += n
		u.label("%+d" % change, cols[3], y, 38, u.NAVY, u.DISPLAY, 178.)
	var summary := "The log counts new samples only. Replays keep the original totals."
	if s.phase == "results":
		summary = (
			"First review   %d / %d     •     New captain   %d / %d     •     Missed buoys   %d"
			% [s.first_try, s.crew, s.transfer.count(Inquiry.EXPECTED[s.route]), s.crew, s.misses]
		)
	u.label(summary, 800, 643, 29, u.INK, u.heavy, 1090.)
	u.button("radio_book", Rect2(339, 706, 427, 69), "How to play", "white", "help", 31)
	u.button("radio_close", Rect2(816, 706, 427, 69), "Close log", "gold", "check", 31, true)


func invite(u: Drawing, a) -> void:
	# The teacher chooses the crew in the accessible bar below this view.
	var now: float = 0. if a.sea.reduced else a.sea.motion_time
	var ink := Color("111a42ee")
	u.box(Rect2(64, 471, 601, 228), ink, u.NAVY, 41., 5.)
	u.panel(Rect2(73, 480, 583, 210), Color.TRANSPARENT, 34., Color("6888b6"), 2.)
	var lift := sin(now * 1.7) * 4.
	u.face("pixel", 168, 585 + lift, 162.)
	for i in 3:
		u.arc(168, 585 + lift, 88. + i * 6., -.32, .32, Color(u.MINT, .62 + .35 * sin(now * 2.7 - i)), 3.)
	u.label("PIXEL    /    AI GUIDE", 284, 526, 27, u.MINT, u.heavy, 337, u.LEFT)
	u.label("Can you steer", 284, 572, 46, u.IVORY, u.DISPLAY, 344, u.LEFT)
	u.label("with your voice?", 284, 621, 46, u.IVORY, u.DISPLAY, 350, u.LEFT)
	u.label("Wait for green. Tell me where to sail.", 364, 752, 30, u.CREAM, u.heavy, 611, u.MID, 6, u.NAVY)
	u.medallion("mute", 1365, 65, "mute" if u.muted else "audio")
	u.medallion("settings", 1454, 65, "settings")
	u.medallion("credits", 54, 842, "book", 30)
	u.label("Ship's log", 102, 843, 27, u.IVORY, u.heavy, 158, u.LEFT, 6, u.NAVY)
	u.button("other_games", Rect2(1288, 788, 260, 70), "Game menu", "ink", "wheel", 30)
