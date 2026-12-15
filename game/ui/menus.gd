extends RefCounted

const Drawing := preload("res://ui/faces.gd")
const Seats := preload("res://app/stations.gd")
const Route := preload("res://content/route.gd")
const Saves := preload("res://app/saves.gd")
var u: Drawing
var a


func sheet(title: String, icon: String = "wheel", r := Rect2(348, 94, 904, 704), close := true) -> void:
	u.draw_rect(Rect2(0, 0, 1600, 900), Color("051b32a7"))
	u.box(r, u.PAPER, u.NAVY, 40, 7)
	u.panel(Rect2(r.position.x + 7, r.position.y + 7, r.size.x - 14, 102), u.NAVY, 28)
	u.draw_rect(Rect2(r.position.x + 6, r.position.y + 74, r.size.x - 12, 45), u.NAVY)
	u.icon(icon, r.position.x + 72, r.position.y + 60, 59, u.GOLD)
	u.label(title, r.position.x + 127, r.position.y + 60, 55, u.CREAM, u.DISPLAY, r.size.x - 220, u.LEFT)
	if close:
		u.medallion("back", r.end.x - 60, r.position.y + 60, "close", 29, u.INK, u.CREAM)


func pair(ui: Drawing, host) -> void:
	u = ui
	a = host
	var bank: Seats = a.seats
	var n := bank.devices.size()
	var checking := bank.pairing_phase == 1
	var resume_game: bool = a.pairing == "resume"
	var title := "Check your buttons" if checking else ("Rejoin the crew" if resume_game else "Gather your crew")
	sheet(title, "crew", Rect2(154, 69, 1292, 748))
	if a.pairing in ["fresh", "resume"]:
		u.label(Saves.title(a.slot), 1250, 131, 34, u.GOLD, u.DISPLAY, 167)
	if not checking:
		u.text(
			"Each player, press a different key or USB button to join.",
			Rect2(214, 208, 1172, 64),
			39,
			u.NAVY,
			u.heavy,
			u.MID
		)
	else:
		u.text(
			"Everyone, press your own button again. All checks start the voyage.",
			Rect2(200, 197, 1200, 87),
			36,
			u.NAVY,
			u.heavy,
			u.MID
		)
	var room := n if checking else 10
	var spread := mini(room, 5)
	for i in room:
		var row := i / 5
		var x := 800. - (spread - 1) * 109. + (i % 5) * 218.
		var y := 358. + row * 132. + (63. if checking and room <= 5 else .0)
		if i < n:
			var on := not checking or bank.confirmed[i]
			var code := bank.devices[i]
			var value := "!ready" if checking and on else ("Press" if checking else "Joined")
			u.chip(i, x, y, Seats.cap(code), value, on, 1. - bank.press_age[i] * 2.8, 187.)
		else:
			u.panel(Rect2(x - 93, y - 42, 186, 84), Color("e2eeea"), 18, Color("aec9ca"), 2)
			u.label("Seat %d" % (i + 1), x, y, 29, u.SLATE, u.heavy, 166.)
	if not n and not checking:
		u.label("Try   Q    Y    P    Space    Z      •      2 to 10 players", 800, 586, 32, u.TEAL, u.heavy, 1110)
	elif checking:
		u.label("%d of %d ready" % [bank.confirmed.count(true), n], 800, 585, 39, u.TEAL)
	elif resume_game:
		u.label(
			"Saved voyage with %d players   •   %d here now" % [a.slots[a.slot].crew, n],
			800,
			585,
			34,
			u.TEAL,
			u.heavy,
			1060
		)
	else:
		u.label(
			("%d players" % n if n > 1 else "1 player") + "   •   " + ("Two boats" if n >= 7 else "One boat"),
			800,
			585,
			36,
			u.TEAL
		)
	if checking:
		u.button("undo", Rect2(593, 658, 414, 77), "Change buttons", "white", "back", 35, true)
	else:
		if n > 0:
			u.button("undo", Rect2(239, 664, 323, 74), "Undo last", "white", "again", 34)
		if n >= 2:
			u.button("chord", Rect2(582, 665, 254, 70), "Test together", "foam", "", 30)
			u.button("pair", Rect2(859, 654, 492, 84), "Check buttons", "gold", "next", 40, true)
			var hint := "Hold %s to check buttons, or press Enter." % Seats.cap(bank.devices[0])
			u.label(hint, 1081, 774, 26, u.SLATE, u.heavy, 683.)
			if bank.join_hold > 0:
				meter(1103, 630, 437, bank.join_hold / Seats.HOLD_SECONDS)
		else:
			u.label(
				"Waiting for another button…" if n else "Waiting for the first button…",
				950 if n else 800,
				703,
				36,
				u.SLATE,
				u.heavy,
				681
			)
	if not checking and not u.is_web:
		u.button(
			"park_mouse",
			Rect2(226, 746, 338, 47),
			"Park mouse  •  " + ("On" if a.park_mouse else "Off"),
			"foam" if a.park_mouse else "white",
			"",
			25
		)
		if a.park_mouse:
			u.label("Mouse off at sea. Esc pauses and releases it.", 415, 632, 23, u.NAVY, u.heavy, 502.)
	elif not n:
		u.label("Use keys or gamepad buttons. Esc pauses during play.", 800, 774, 23, u.SLATE, u.body)


func show(ui: Drawing, host) -> void:
	u = ui
	a = host
	match a.panel:
		"radio", "radio_tools", "radio_book", "radio_teacher", "teach":
			a.hud.radio_deck.menu(u, a, self)
		"quit":
			if a.not_written:
				ask(
					"Quit without saving?",
					"Some voyages have unsaved progress. Cancel and choose Retry save to keep it.",
					"Quit anyway",
					"exit",
					"exit"
				)
			else:
				ask("Leave Tidewatch?", "Your voyages stay on this device.", "Quit game", "exit", "exit")
		"leave":
			if a.field == a.radio and a.radio.home_seats:
				ask(
					"Back to the voyage?",
					"Leave this experiment. Your voyage choices are waiting.",
					"Back to voyage",
					"home",
					"home"
				)
				return
			var message := (
				"Your last result is saved. This sailing leg will restart."
				if a.channel
				else "You can continue from this step next time."
			)
			if a.field == a.radio:
				message = "This radio experiment will end. Your voyages stay safe."
			elif a.survey:
				message = "This short survey will end. Both voyage saves stay safe."
			elif a.voyage.challenge:
				message = "This storm run will end. Your voyage saves are separate."
			elif a.error_state:
				message = "Your latest progress could not be saved. Leaving will lose it."
			ask("Return to port?", message, "Return to port", "home", "home")
		"new":
			var copy := "This will replace the " + Saves.title(a.slot) + " voyage. All other voyages stay safe."
			if a.saves.unreadable.has(a.slot):
				copy = (
					"Cannot read the "
					+ Saves.title(a.slot)
					+ " save. Start over to keep a copy and begin a new voyage."
				)
			ask("Start over?", copy, "New voyage", "fresh", "again")
		"guide":
			a.hud.chart.guide(u)
		"notebook":
			if a.field == a.radio:
				a.hud.radio_deck.menu(u, a, self)
			else:
				a.hud.chart.notebook(u, a)
		"trials":
			a.hud.chart.trials(u, a)
		"expedition":
			sheet("Free sail", "wheel")
			u.text(
				"Explore the islands. Find four weather records and test Pixel on twenty new days.",
				Rect2(414, 243, 770, 140),
				37,
				u.NAVY,
				u.heavy,
				u.MID
			)
			u.text(
				"Steer alone, or let everyone vote on the route.",
				Rect2(416, 404, 764, 90),
				31,
				u.TEAL,
				u.heavy,
				u.MID
			)
			u.button("field_solo", Rect2(426, 527, 354, 84), "Solo sail", "gold", "play", 39, true)
			u.button("field_crew", Rect2(822, 527, 354, 84), "Crew sail", "foam", "crew", 39)
			u.label("Quick experiment   •   Separate from your voyage saves", 800, 705, 26, u.SLATE, u.body, 756.)
		"storm":
			sheet("Storm run", "compass")
			u.text(
				"Three quick stretches of sea. Read the buoys, catch records and keep a streak going.",
				Rect2(415, 249, 770, 138),
				38,
				u.NAVY,
				u.heavy,
				u.MID
			)
			u.label("Best solo score   %d" % a.settings.best, 800, 440, 35, u.TEAL)
			u.button("run_solo", Rect2(426, 527, 354, 84), "Solo run", "gold", "play", 39, true)
			u.button("run_crew", Rect2(822, 527, 354, 84), "Crew run", "foam", "crew", 39)
			u.label("A fresh route each time. Your voyage saves stay safe.", 800, 705, 26, u.SLATE, u.body, 756.)
		"crews":
			crew_shelf()
		"chord":
			chord_test()
		"slot":
			var v = a.slots[a.slot]
			sheet(Saves.title(a.slot) + " voyage", "anchor")
			u.label(
				"Voyage complete" if v.finished else Route.AREAS[v.step.area], 800, 286, 49, u.TEAL, u.DISPLAY, 786.
			)
			u.label("%d players" % v.crew if a.in_crew() else "1 player", 630, 380, 29, u.INK, u.heavy)
			u.icon("drop", 820, 380, 41, u.ORANGE)
			u.label("%d oil" % v.oil, 918, 380, 32, u.NAVY)
			meter(800, 454, 674, (v.cursor + 1.) / v.route.size())
			u.button(
				"continue",
				Rect2(503, 517, 594, 82),
				"Crew report" if v.finished else "Continue",
				"gold",
				"book" if v.finished else "play",
				41,
				true
			)
			if a.in_crew():
				u.button("crews", Rect2(426, 637, 369, 70), "Other crews", "foam", "crew", 32)
				u.button("new", Rect2(811, 637, 364, 70), "New voyage", "white", "again", 32)
			else:
				u.button("new", Rect2(567, 633, 466, 70), "New voyage", "white", "again", 34)
		"lab_help":
			a.hud.workshop.help(u)
		"pause":
			if a.lab:
				a.hud.workshop.pause_menu(u, a)
			else:
				pause_menu()
		"settings":
			settings_menu()
		"credits":
			sheet("Ship’s log", "book")
			u.face("pixel", 800, 311, 133)
			(
				u
				. text(
					"Help Pixel learn from weather records and bring the lighthouse back. Sail alone or share one screen with up to ten players.",
					Rect2(416, 406, 768, 173),
					36,
					u.NAVY,
					u.heavy,
					u.MID
				)
			)
			u.button("help", Rect2(417, 612, 370, 74), "How to play", "gold", "help", 33, true)
			u.button("licenses", Rect2(812, 612, 370, 74), "Credits", "white", "book", 33)
			u.label(
				(
					"The Static Sea   /   Episode 3     •     v"
					+ ProjectSettings.get_setting("application/config/version")
				),
				800,
				753,
				24,
				u.SLATE,
				u.body
			)
		"help":
			help()
		"licenses":
			sheet("Credits", "book")
			u.text(
				"Tidewatch Atoll\nAn original voyage in The Static Sea",
				Rect2(423, 251, 754, 93),
				37,
				u.INK,
				u.heavy,
				u.MID
			)
			(
				u
				. text(
					"Built with Godot Engine 4.7.2\ngodotengine.org/license\n\nLilita One by Juan Montoreano\nNunito by the Nunito Project Authors\nSIL Open Font License 1.1",
					Rect2(422, 374, 756, 257),
					29,
					u.NAVY,
					u.body,
					u.MID
				)
			)
			u.label("Pixel’s English voice is AI-generated with Kokoro.", 800, 710, 28, u.TEAL, u.heavy, 792.)
		_:
			assert(false, "unknown panel " + a.panel)


func chord_test() -> void:
	var st: Seats = a.seats
	var count := st.devices.size()
	var passed := st.peak_held == count
	sheet("Test together", "crew", Rect2(154, 69, 1292, 748))
	u.label("Hold all buttons at the same time, then let go.", 800, 246, 38, u.NAVY, u.heavy, 1150)
	var spread := mini(count, 5)
	for i in count:
		var x := 800. - (spread - 1) * 109. + (i % 5) * 218.
		var y := 356. + (i / 5) * 114. + (55. if count <= 5 else 0.)
		var down := st.held.has(st.devices[i])
		u.chip(i, x, y, Seats.cap(st.devices[i]), "Held" if down else "Up", down, 0., 188.)
	u.label(
		"Held now   %d / %d      •      Most together   %d / %d" % [st.held_count(), count, st.peak_held, count],
		800,
		564,
		35,
		u.TEAL,
		u.DISPLAY,
		1066.
	)
	var note := (
		"All buttons reached the game together."
		if passed
		else "Missing a button? Try another key or a separate USB controller."
	)
	u.label(note, 800, 621, 29, u.TEAL if passed else u.SLATE, u.heavy, 1120)
	u.button("chord_done", Rect2(524, 683, 552, 74), "Back to pairing", "gold", "back", 37, true)


func crew_shelf() -> void:
	sheet("Choose a crew", "crew", Rect2(220, 51, 1160, 783))
	u.label("Each crew has its own saved voyage on this device.", 800, 221, 32, u.TEAL, u.heavy, 1020)
	for i in Saves.CREWS.size():
		var slot: String = Saves.CREWS[i]
		var voyage = a.slots[slot]
		var y := 324. + 123. * i
		var r := Rect2(299, y - 51, 1001, 101)
		var over := u.target("berth" + str(i + 1), r, i == 0)
		var shade: Color = u.SEATS[i]
		u.box(r, u.HONEY if over else u.CREAM, u.TEAL if over else u.NAVY, 21, 4)
		u.dot(360, y, 35, shade)
		u.icon(["anchor", "wheel", "compass", "flag"][i], 360, y, 46, u.INK)
		u.label(Saves.title(slot), 417, y, 36, u.INK, u.DISPLAY, 175, u.LEFT)
		if voyage:
			var place: String = "Voyage complete" if voyage.finished else Route.AREAS[voyage.step.area]
			u.label(place, 617, y - 15, 33, u.INK, u.DISPLAY, 485, u.LEFT)
			u.label(
				"%d players    •    %d oil" % [voyage.crew, voyage.oil],
				618,
				y + 22,
				26,
				u.SLATE,
				u.heavy,
				432,
				u.LEFT
			)
			u.icon("book" if voyage.finished else "play", 1235, y, 50, u.NAVY)
		else:
			u.label(
				"Unreadable save" if a.saves.unreadable.has(slot) else "Start a new voyage",
				617,
				y,
				30,
				u.SLATE,
				u.heavy,
				490,
				u.LEFT
			)
			u.icon("plus", 1235, y, 42, u.NAVY)


func meter(x: float, y: float, w: float, f: float) -> void:
	u.panel(Rect2(x - w * .5, y - 10, w, 20), u.NAVY, 10)
	if f > 0.:
		u.panel(Rect2(x - w * .5 + 4, y - 6, maxf(12., (w - 8) * f), 12), u.MINT, 8)


func ask(title: String, description: String, button: String, action: String, glyph: String) -> void:
	sheet(title, glyph, Rect2(350, 202, 900, 494), false)
	u.text(description, Rect2(424, 342, 752, 133), 36, u.INK, u.heavy, u.MID)
	u.button("back", Rect2(439, 531, 312, 83), "Cancel", "white", "back", 36, true)
	u.button(action, Rect2(782, 531, 381, 83), button, "red", glyph, 36)


func pause_menu() -> void:
	sheet("Paused", "pause", Rect2(350, 69, 900, 763))
	var desc: String = (
		"Free sail   /   Crosswind Sound"
		if a.survey
		else Route.AREAS[a.voyage.step.area] + "  /  " + ("Storm run" if a.voyage.challenge else "Voyage")
	)
	if a.in_crew() and not a.survey and not a.voyage.challenge:
		desc = Saves.title(a.slot) + "   /   " + Route.AREAS[a.voyage.step.area]
	if a.field == a.radio:
		desc = "Pixel radio   /   " + a.survey.NAMES[a.survey.route]
	u.label(desc, 800, 243, 37, u.TEAL, u.DISPLAY, 746)
	u.button("resume", Rect2(507, 291, 586, 81), "Resume", "gold", "play", 41, true)
	u.button(
		"radio_book" if a.field == a.radio else "guide" if a.survey else "help",
		Rect2(429, 409, 358, 75),
		"How to play",
		"white",
		"help",
		32
	)
	u.button("settings", Rect2(812, 409, 358, 75), "Settings", "white", "settings", 32)
	if a.survey:
		u.button("notebook", Rect2(429, 511, 358, 75), "My records", "white", "book", 32)
	else:
		u.button("journal", Rect2(429, 511, 358, 75), "Weather log", "white", "book", 32)
	if a.in_crew():
		u.button("repair", Rect2(812, 511, 358, 75), "Pair again", "white", "crew", 32)
	else:
		u.button(
			"mute",
			Rect2(812, 511, 358, 75),
			"Sound on" if a.settings.mute else "Mute",
			"white",
			"mute" if a.settings.mute else "audio",
			32
		)
	if a.screen == "play" and not a.voyage.challenge:
		u.button("leave", Rect2(429, 625, 358, 74), "Return to port", "ink", "home", 31)
		u.button("radio_join", Rect2(812, 625, 358, 74), "Pixel radio", "foam", "radio", 32)
	else:
		var back_to := "Back to voyage" if a.field == a.radio and a.radio.home_seats else "Return to port"
		u.button("leave", Rect2(595, 635, 410, 74), back_to, "ink", "home", 33)
	var line := (
		"This run has no checkpoint."
		if a.survey or a.voyage.challenge
		else "Saved on this device. You can stop here."
	)
	if a.channel and not a.voyage.challenge:
		line = "Returning to port restarts this leg next time."
	if a.park_mouse:
		line = "The mouse is parked during play. Esc brings it back."
	if a.error_state and not a.survey and not a.voyage.challenge:
		line = "This checkpoint is in memory only. Check your disk."
	u.label(line, 800, 775, 27, u.SLATE, u.heavy, 764.)


func settings_menu() -> void:
	sheet("Settings", "settings", Rect2(291, 40, 1018, 815))
	var options: Dictionary = a.settings
	for i in 2:
		var name_key: String = ["music", "sound"][i]
		var y := 221. + i * 88.
		u.label("Music" if not i else "Sound effects", 352, y, 35, u.NAVY, u.DISPLAY, 350, u.LEFT)
		u.button(name_key + "-", Rect2(784, y - 31, 73, 59), "", "white", "minus", 37)
		meter(994, y, 218, options[name_key] * .1)
		u.button(name_key + "+", Rect2(1137, y - 31, 73, 59), "", "white", "plus", 37)
	for i in 6:
		var key: String = ["motion", "high", "slow", "mute", "manual_confirm", "fullscreen"][i]
		var row := i / 2
		var x := 347. + 462. * (i % 2)
		var y := 377. + row * 104.
		var text: String = ["Motion", "Shadows + AA", "Slower sailing", "Mute", "Manual lock-in", "Fullscreen"][i]
		u.label(text, x, y + 36, 29, u.NAVY, u.heavy, 269, u.LEFT)
		u.button(
			key,
			Rect2(x + 269, y, 142, 65),
			"On" if options[key] else "Off",
			"foam" if options[key] else "white",
			"",
			30
		)
	u.label("Manual lock-in waits for Enter after everyone has chosen.", 800, 705, 25, u.SLATE, u.body, 901.)
	u.button("back_settings", Rect2(625, 747, 350, 67), "Done", "gold", "check", 32, true)


func help() -> void:
	sheet("How to play", "help", Rect2(217, 47, 1166, 814))
	var rows := [
		[
			"wheel",
			"Solo",
			"Click a choice, then lock it in. Or cycle with Space and confirm with Enter. Use arrows or the D-pad to move between buttons."
		],
		[
			"crew",
			"Crew",
			"Each button belongs to one player. Tap to change your answer. After everyone picks, hands off for two seconds to lock in."
		],
		[
			"compass",
			"At sea",
			"Steer up or down to catch pages and rings. Space jumps rocks. On signal runs, press only for a match while the gold ring is open."
		],
		["pause", "Pause", "Press Esc or Start. Change the pace or pair again here. Reading has no time limit."]
	]
	if a.settings.manual_confirm:
		rows[1][2] = "Each button belongs to one player. Tap to change your answer. Once everyone has chosen, press Enter or click Lock in."
	for i in rows.size():
		var y := 238. + i * 136.
		u.icon(rows[i][0], 292, y, 57, u.TEAL)
		u.label(rows[i][1], 340, y, 34, u.NAVY, u.DISPLAY, 164, u.LEFT)
		u.text(rows[i][2], Rect2(498, y - 57, 831, 117), 29, u.INK, u.body)
		if i < 3:
			u.line(275, y + 68, 1320, y + 68, Color("bad4d1"), 2)
	u.button("help_done", Rect2(615, 752, 370, 67), "Got it", "gold", "check", 34, true)
