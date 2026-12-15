extends RefCounted
## The play interface. One current aim, one interaction row and the world.
const Duel := preload("res://ui/duel.gd")
const Drawing := preload("res://ui/faces.gd")
const Seats := preload("res://app/stations.gd")
const Voyage := preload("res://core/voyage.gd")
const Route := preload("res://content/route.gd")

var duel := Duel.new()
var u: Drawing
var v: Voyage
var a
var s: Dictionary
var group: bool
var cap: Array


func draw(ui: Drawing, host, ledger) -> void:
	u = ui
	a = host
	v = a.voyage
	s = v.step
	group = v.crew > 1 or a.radio.story.running(a)
	cap = []
	nav_bar()
	var contest: bool = s.kind == "cargo" and s.stream == "g4"
	var guided: bool = a.radio.mentor.campaign(a)
	if guided and (not contest or a.radio.mentor.age < 6.5):
		tutor()
	elif contest:
		duel.scoreboard(u, a)
	if contest and v.pending:
		duel.receipt(u, a)
	elif v.pending and s.kind != "count":
		result()
	elif s.kind == "count":
		ledger.chart(u, a)
	elif s.kind == "audit":
		ledger.watch(u, a)
	elif s.kind == "cargo":
		cargo()
	elif s.kind == "leg":
		briefing()
	elif s.kind == "talk" or s.kind == "choice":
		dialog()
	if a.radio.story.running(a):
		a.hud.radio_deck.ring.draw(u, a)
	elif group:
		crew_row()
		if a.pointer_parked:
			u.label("Esc  •  Pause", 1514, 114, 22, u.IVORY, u.heavy, 145, u.MID, 5, u.NAVY)


func tutor() -> void:
	var bounds := Rect2(482, 16, 660, 99)
	var focus := u.target("teach", bounds)
	u.box(bounds, u.INK, u.MINT if focus else u.NAVY, 23, 4)
	u.face("pixel", 537, 66, 73.)
	u.text(a.radio.spoken_caption(), Rect2(593, 22, 524, 88), 25, u.CREAM, u.heavy, u.LEFT, 1.10)


func nav_bar() -> void:
	var title: String = Route.AREAS[s.area]
	if v.challenge:
		title = "Storm run"
	var width := minf(470., u.measure(title, u.DISPLAY, 35) + 127.)
	u.box(Rect2(32, 26, width, 82), u.NAVY, u.NAVY, 25, 3)
	u.icon("compass", 82, 64, 49, u.HONEY)
	u.label(title, 124, 56, 35, u.CREAM, u.DISPLAY, width - 105, u.LEFT)
	for i in 7:
		u.panel(
			Rect2(125 + i * (width - 123) / 7., 84, (width - 142) / 7., 7), u.MINT if i <= s.area else u.SLATE, 3
		)
	if not v.challenge:
		u.box(Rect2(1162, 26, 206, 75), u.NAVY, u.NAVY, 23, 4)
		u.icon("drop", 1207, 62, 47, u.HONEY)
		u.label("%d oil" % v.oil, 1289, 52, 32, u.CREAM, u.DISPLAY, 120)
		for i in 3:
			u.panel(Rect2(1235 + 37 * i, 76, 33, 9), u.HONEY if i < v.lanterns else u.SLATE, 4)
	else:
		u.box(Rect2(1131, 26, 237, 75), u.NAVY, u.NAVY, 23, 4)
		u.icon("medal", 1173, 63, 42, u.GOLD)
		u.label("%d pts" % v.points, 1276, 63, 36, u.CREAM, u.DISPLAY, 152)
	u.medallion("journal", 1424, 64, "book")
	u.medallion("pause", 1520, 64, "pause")


func _paper(title: String, who: String, line: String, bottom: float, happy := true) -> void:
	u.box(Rect2(49, 178, 737, bottom - 178), u.PAPER, u.NAVY, 34, 6)
	u.portrait_tag(who, 133, 178, happy)
	u.label(title, 95, 278, 49, u.INK, u.DISPLAY, 648, u.LEFT)
	u.text(line, Rect2(96, 328, 643, 151), 37, u.NAVY, u.body)


func dialog() -> void:
	if s.kind == "talk":
		var line: String = s.line
		if s.id == "home":
			line = (
				(
					"You brought back %d oil. That will light %d of 3 lamps. Open the locks to light the tower!"
					% [v.oil, v.lanterns]
				)
				if v.oil
				else "The tank is empty. Marrow saved one drop for emergencies! Open the locks to light a small lamp."
			)
		_paper(s.task, s.who, line, 550. if group else 659.)
		if s.id in ["mission", "oil"]:
			u.box(Rect2(891, 149, 575, 101), u.NAVY, u.INK, 25, 3)
			u.icon("drop", 948, 198, 50, u.GOLD)
			u.label("3 lamps   •   %d oil" % [v.lamp_unit * 20], 1204, 200, 39, u.GOLD, u.DISPLAY, 437)
		if not group:
			u.button("advance", Rect2(133, 523, 559, 83), s.go, "gold", "next", 39, true)
		return
	_paper(s.task, s.who, s.line, 632. if group else 716.)
	var width: float = 659. / s.options.size()
	for i in s.options.size():
		var name_key: String = s.options[i]
		cap.append(str(i + 1))
		option_tile(i, Rect2(89. + i * width, 497, width - 10, 101), name_key)
	if not group:
		solo_lock(651)
	if s.lock:
		var t: String = (
			"Try %d" % (v.attempts() + 1) if v.attempts() > 0 else ("Crew vote" if group else "Your call")
		)
		u.label(t, 742, 217, 26, u.TEAL, u.heavy, 250, u.RIGHT)
	if s.id == "boast":
		u.box(Rect2(998, 184, 399, 94), u.NAVY, u.NAVY, 25, 4)
		u.icon("sun", 1055, 231, 55, u.GOLD)
		u.label("100%  CLEAR", 1231, 231, 42, u.GOLD, u.DISPLAY, 268.)


func solo_lock(y: float) -> void:
	if a.seats.all_chosen:
		u.button("commit", Rect2(224, y - 32, 389, 66), "Lock in", "gold", "check", 35, true)
	else:
		u.label(
			"D-pad to choose. A to select." if u.controller else "Click a choice or press Space to cycle",
			419,
			y,
			29,
			u.SLATE,
			u.heavy,
			596
		)


func option_tile(i: int, r: Rect2, copy: String, small := "", price := false) -> void:
	var selected: bool = not group and a.seats.values[0] == i
	var over := false
	if not group:
		over = u.target("select" + str(i), r, i == 0)
	var fill := u.HONEY if selected else (u.PALE if over else u.CREAM)
	if over:
		u.panel(r.grow(4.), u.TEAL, 21)
	u.panel(r, fill, 18., u.NAVY if selected else u.SLATE, 5 if selected else 3)
	var x := r.get_center().x
	if price:
		u.label(copy, x, r.position.y + 32, 32, u.NAVY, u.DISPLAY, r.size.x - 11.)
		u.label(small, x, r.position.y + 71, 25, u.NAVY, u.heavy, r.size.x - 11.)
	else:
		u.dot(x, r.position.y + 25, 16, u.NAVY)
		u.label(str(i + 1), x, r.position.y + 25, 23, u.CREAM)
		u.text(
			copy,
			Rect2(r.position.x + 5, r.position.y + 45, r.size.x - 10, r.size.y - 52),
			32,
			u.INK,
			u.DISPLAY,
			u.MID,
			1.01
		)


func briefing() -> void:
	var ready: String
	var style: String = s.style
	if not group and style in ["pages", "rings"]:
		ready = "Steer with ↑ and ↓ or click a lane. Press Space to jump a rock."
		if style == "rings":
			ready = "Steer with ↑ and ↓ or click a lane. For high rings, press Space when the halo turns gold."
		if u.controller:
			ready = (
				"Steer with the left stick or D-pad. Press A to jump."
				if style == "pages"
				else "Steer with the left stick or D-pad. Jump with A when the halo turns gold."
			)
	elif style == "signal":
		ready = "Tap for more storms. Let ties and sunny majorities pass."
	elif style == "ice":
		ready = "Tap for snowflakes. Let suns pass."
	else:
		ready = "Tap once per pickup when the ring turns gold. The boat steers itself."
	var launch: String = "Press your button" if group else "Press Space or click"
	_paper(s.task, "pixel", s.line, 665. if group else 805.)
	u.panel(Rect2(87, 488, 660, 145), u.INK, 21)
	if style in ["signal", "ice"]:
		ready = (
			launch
			+ " on gold. "
			+ ("Only flag a storm majority." if style == "signal" else "Only catch blue snowflakes.")
		)
	if a.radio.story.running(a):
		ready = "The boat waits for your voice. Say “take it” or “pass”."
		if v.crew == 1 and style in ["pages", "rings"]:
			ready = "Say top, middle or bottom. When a high ring appears, decide whether to jump."
		elif style == "signal":
			ready = "Say “signal” for more storms. Say “pass” for ties or more clear days."
	u.text(ready, Rect2(112, 498, 608, 122), 32, u.CREAM, u.heavy, u.MID)
	if not group:
		u.button("advance", Rect2(160, 678, 512, 79), s.go, "gold", "play", 38, true)
	if style == "signal":
		u.box(Rect2(892, 176, 547, 175), u.NAVY, u.INK, 28, 5)
		u.label("Example   •   Send a signal", 1166, 215, 31, u.CREAM)
		u.odds(947, 251, 447, {"of": 10, "storms": 7}, 44)
		u.label("7 storms    /    3 clear", 1166, 321, 26, u.PALE, u.heavy)


func cargo() -> void:
	var f := v.day()
	var n: int = s.number
	var heading: String = "Delivery %d of %d" % [n, s.total]
	if s.stream == "g4":
		heading = "Wave %d   •   Run %d of 6" % [1 if n <= 6 else 2, (n - 1) % 6 + 1]
	var bottom := 683. if group else 786.
	u.box(Rect2(42, 143, 747, bottom - 143), u.PAPER, u.NAVY, 35, 6)
	u.label(heading, 93, 198, 43, u.INK, u.DISPLAY, 591, u.LEFT)
	u.face("pixel", 707, 185, 107., not f.fog)
	u.weather_pair(f, 94, 266, true)
	var desc: String
	var tag: String
	if f.fog:
		desc = "No exact match"
		tag = "By sky alone, Pixel calls %s. It happened on %d of %d days with this sky." % [f.call, f.n, f.of]
	elif f.tie:
		desc = "Tie   •   %d of %d storms" % [f.storms, f.of]
		tag = "Pixel calls storm in a tie. Both happened equally often."
	else:
		desc = "Pixel calls %s   •   %d of %d" % [f.call, f.n, f.of]
		tag = (
			(
				"Just one match. Is that enough to trust?"
				if f.of == 1
				else "Only %d matches. That’s a tiny sample." % f.of
			)
			if f.thin
			else "How much oil will you trust to this forecast?"
		)
	u.label(desc, 94, 329, 41, u.TEAL if not f.fog else u.CHERRY, u.DISPLAY, 643., u.LEFT)
	if f.fog:
		u.panel(Rect2(94, 363, 634, 47), u.INK, 11)
		u.icon("flag", 129, 386, 34, u.GOLD)
		u.label("FOG FLAG     •     Missing wind data", 171, 385, 28, u.GOLD, u.heavy, 510, u.LEFT)
	else:
		u.odds(94, 362, 639, f, 47)
	u.text(tag, Rect2(94, 420, 638, 75), 31, u.NAVY, u.heavy)
	u.label("Oil change if Pixel is right   /   if Pixel is wrong", 414, 526, 25, u.SLATE, u.heavy, 620)
	var choices := v.legal_loads()
	var w := 672. / choices.size()
	for i in choices.size():
		var count: int = choices[i]
		var name_key := str(count) + (" crate" if count == 1 else " crates") if count else "Hold"
		var pay: String = "+%d  /  %d" % [count, v.model.pay(count, false, f.fog)] if count else "0  /  0"
		cap.append(name_key)
		option_tile(i, Rect2(85 + i * w, 555, w - 11, 98), name_key, pay, true)
	if not group:
		solo_lock(713)
	if f.fog and s.stream != "g4":
		u.box(Rect2(916, 192, 536, 100), u.NAVY, u.INK, 21, 3)
		u.label("No ice wind in the log yet", 1184, 240, 34, u.GOLD, u.DISPLAY, 484.)


func crew_row() -> void:
	var st: Seats = a.seats
	var voting: bool = a.requires_vote()
	var go: String = "Press your own button when ready."
	var full: bool = st.all_chosen
	var timed: bool = not a.settings.manual_confirm or not voting
	if not v.pending and s.kind == "audit" and a.audit_count < 100:
		return
	if not voting:
		if not v.pending and s.kind == "leg":
			go = "Everyone, press your button to set sail."
		elif v.pending and v.pending.retry:
			go = "Press your button to try again."
	elif s.kind == "count":
		go = "Count your strip. First tap sets 0. Tap again to add 1."
	else:
		go = "Tap your button to choose. Tap again to change."
	if not voting and v.pending and s.kind == "cargo" and v.pending.seats == v.crew:
		go = "Your crates  /  oil change. Press your button to continue."
	if voting and timed:
		go += "  Hands off for 2 seconds."
	if voting and full:
		go = (
			"Hands off to lock in. Tap to change."
			if timed
			else ("Press Enter to lock in." if a.pointer_parked else "Press Enter or click Lock in.")
		)
	elif st.idle > 28. and not full:
		var missing := st.values.find(-1)
		if missing >= 0:
			go = "Seat %d, press %s. You can pair again from Pause." % [missing + 1, Seats.cap(st.devices[missing])]
	u.box(Rect2(23, 694, 1554, 186), u.INK, u.NAVY, 31, 5)
	u.label(go, 800 if not (full and not timed) else 663, 735, 31, u.CREAM, u.heavy, 1480. if timed else 1138.)
	if full and not timed:
		u.button("commit", Rect2(1285, 706, 251, 50), "Lock in", "gold", "check", 27, true)
	var pitch := minf(182., 1500. / v.crew)
	for i in v.crew:
		var val: int = st.values[i]
		var txt: String = ""
		if val >= 0:
			txt = "!ready" if not voting else (str(val) if s.kind == "count" else cap[val])
		elif v.pending and s.kind == "cargo" and v.pending.seats == v.crew:
			var load_count: int = v.pending.stakes[i]
			txt = ("%d  /  %+d" % [load_count, v.pending.earnings[i]]) if load_count else "Hold  0"
		var x := 800. + (i - (v.crew - 1) * .5) * pitch
		u.chip(i, x, 814, Seats.cap(st.devices[i]), txt, val >= 0, 1. - st.press_age[i] * 3., pitch - 11.)
	if full and timed:
		u.panel(Rect2(71, 864, maxf(1., 1458. * st.settle / st.timeout), 7), u.GOLD, 4.)


func result() -> void:
	var r := v.pending
	var who: String = s.get("who", "pixel")
	var title := ""
	var message := ""
	var detail := ""
	var next := "Continue"
	var good: bool = not r.retry
	if s.kind == "choice":
		var votes: String = (
			"You chose “%s”." % s.options[r.values[0]]
			if r.seats == 1
			else "%d of %d chose “%s”." % [r.right, r.seats, s.options[s.answer]]
		)
		title = "That fits the evidence" if good else "Check the evidence"
		message = s.reason
		detail = votes
		if r.retry:
			next = "Try again"
			if group:
				detail = "%d of %d got it. You need %d." % [r.right, r.seats, ceili(r.seats * .75)]
		elif s.id.begins_with("lock"):
			title = "Lock %s opens!" % s.id.right(1)
		elif s.id == "transfer":
			title = "You’ve got the key!"
			next = "Light the tower"
		if s.id == "boast":
			good = r.right == r.seats
			title = "A storm! The deck is soaked."
			who = "pixel"
			message = "GLOSS promised clear skies. Saying “100%” didn’t keep the rain away. How can we check a forecast?"
			detail = (
				("You kept the oil dry!" if r.seats == 1 else "Everyone covered the oil!")
				if good
				else (
					"You lost 1 drop on deck."
					if r.seats == 1
					else "%d covered up. The crew lost %d oil." % [r.right, -r.delta]
				)
			)
			next = "Meet Pixel"
	elif s.kind == "cargo":
		var f: Dictionary = r.f
		good = r.delta >= 0
		var actual: String = "A storm came." if f.actual == "storm" else "The sky stayed clear."
		var headline: String = "Pixel was right" if f.hit else "Pixel missed"
		var gain: String = "%+d oil" % r.delta if r.delta else "Oil held steady"
		title = actual
		if f.fog:
			if r.logged:
				message = "Everyone held back. Marrow logged the weather. We now have a match for ice wind under a bright sky."
			elif s.stream == "g4":
				message = (
					"No exact match. It takes the whole crew holding back to stop and log a day."
					if group
					else "No exact match. Hold back next time to stop and log a day."
				)
			else:
				message = (
					"Pixel guessed %s from the sky alone. There was no matching wind in the log. Holding costs no oil."
					% f.call
				)
			headline = "No matching wind"
		elif f.tie:
			message = "It was a tie. Pixel’s storm call had just as much evidence as a clear call."
		elif f.thin:
			message = (
				"Pixel called %s from just one match. A single example can be misleading." % f.call
				if f.of == 1
				else "Pixel called %s from just %d matches. A small sample can be misleading." % [f.call, f.of]
			)
		else:
			message = (
				"Pixel predicted %s. That happened on %d of %d similar days. " % [f.call, f.n, f.of]
				+ (
					"One day went the other way."
					if f.of - f.n == 1
					else "The other %d went the other way." % (f.of - f.n)
				)
			)
		if r.seats == 1:
			var load_text: String = ["Held back", "1 crate", "2 crates", "3 crates"][r.stakes[0]]
			detail = "%s  •  %s  •  %s" % [load_text, headline, gain]
		else:
			detail = "%s    •    Crew %s" % [headline, gain]
			if r.seats != v.crew:
				detail += "   •   %d players" % r.seats
		if r.raw != r.delta:
			message += " The lamp stops at zero."
	elif s.kind == "leg":
		var total: int = r.values.size()
		var unit: String = {"signal": "signals", "pages": "pages", "ice": "calls", "rings": "rings"}[s.style]
		var complete: bool = r.right == total
		good = r.right * 2 >= total
		title = "Perfect crossing!" if complete else "Land in sight!"
		detail = "%d of %d %s    •    Best streak %d" % [r.right, total, unit, r.best]
		if s.style == "signal":
			message = "Send a signal only when storms outnumber clear days. A tie gives no winner."
		elif s.style == "ice":
			message = (
				"Four new ice-wind records are in the log. Marrow sent any we missed. Does that settle the forecast?"
				if not v.challenge
				else "The snowflake marked ice wind. The sun marked a different pattern."
			)
		elif s.style == "pages":
			message = (
				"Marrow found the missing pages. We can read all 30 days now."
				if not complete
				else "We found every page! Marrow can show us how to read all 30 days."
			)
		else:
			message = (
				"The last crossing is behind you. Six more deliveries decide the race."
				if not v.challenge
				else "You made it through the last stretch. Check your score at the beacon."
			)
		if v.challenge:
			detail = "%d of %d %s    •    +%d points" % [r.right, total, unit, r.points]
	_paper(title, who, message, 633. if group else 738., good)
	u.panel(Rect2(88, 501, 658, 95), u.TEAL if good else u.INK, 20)
	if u.measure(detail, u.heavy, 28) <= 619.:
		u.label(detail, 417, 548, 32, u.IVORY, u.heavy, 619.)
	else:
		u.text(detail, Rect2(100, 505, 638, 86), 31, u.IVORY, u.heavy, u.MID)
	if not group:
		u.button("advance", Rect2(159, 625, 514, 77), next, "gold", "next" if not r.retry else "again", 37, true)
