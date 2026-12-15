extends RefCounted
## One scoreboard and one receipt for both sides of the Fog Front. All figures
## use settled oil, so a boat cannot lose more than its remaining tank.
const Drawing := preload("res://ui/faces.gd")
const Voyage := preload("res://core/voyage.gd")


func scoreboard(u: Drawing, a) -> void:
	var v: Voyage = a.voyage
	var diff := v.front_earned - v.rival_earned
	var left := 435.
	var middle := 769.
	var right := 1104.
	u.box(Rect2(left, 26, right - left, 76), u.NAVY, u.INK, 22, 4)
	u.label("Crew  %+d" % v.front_earned, left + 114., 63, 34, u.MINT, u.DISPLAY, 193)
	u.label("GLOSS  %+d" % v.rival_earned, right - 128., 63, 34, u.GOLD, u.DISPLAY, 227)
	u.panel(Rect2(middle - 94, 40, 170, 47), u.INK, 13)
	u.label(
		"Even" if diff == 0 else ("%d ahead" % diff if diff > 0 else "%d behind" % -diff),
		middle - 9,
		63,
		27,
		u.IVORY,
		u.heavy,
		159.
	)
	var day: int = v.step.day
	var progress := int(not v.pending.is_empty()) + day
	var x := 834.
	u.panel(Rect2(x, 125, 704, 58), u.NAVY, 21)
	u.icon("flag", x + 39, 154, 33, u.MINT)
	for i in 12:
		var px := x + 84. + i * 48. + (19. if i > 5 else 0.)
		var active := progress > i
		var current := day == i and not active
		u.dot(px, 154, 17, u.MINT if active else u.HONEY if current else u.SLATE)
		if active:
			u.icon("check", px, 154, 23, u.NAVY)
		else:
			u.label(str(i % 6 + 1), px, 154, 23, u.NAVY if current else u.IVORY)
	u.line(x + 361., 138., x + 361., 170., u.SLATE, 3)
	u.icon("anchor", x + 663., 154, 37, u.GOLD)


func receipt(u: Drawing, a) -> void:
	var v: Voyage = a.voyage
	var s := v.step
	var r := v.pending
	var f: Dictionary = r.f
	var storm: bool = f.actual == "storm"
	var group: bool = v.crew > 1 or a.radio.story.running(a)
	var finale: bool = s.day == 11
	var total: int = r.stakes.reduce(func(x, y): return x + y, 0)
	var heading := "Storm!" if storm else "Clear skies!"
	var note := ""
	var next := "Next delivery"
	var rival_text := "GLOSS always calls clear."
	var label := "Predicted %s" % f.call
	if not total:
		label = "Held back"
	if f.fog:
		if r.logged:
			note = "We stopped to log the weather. Pixel now has one day with ice wind and a bright sky."
			label = "New day logged"
		else:
			note = "The sky alone suggested %s. The whole crew must hold to collect a new record." % f.call
	elif f.tie:
		note = "It was a tie. Pixel picked storm, but clear was just as common."
	elif f.thin:
		note = (
			"Pixel had only one matching day. A tiny sample can be misleading."
			if f.of == 1
			else "Pixel had just %d examples. A tiny sample can be misleading." % f.of
		)
	else:
		note = (
			"Pixel called %s from %d of %d days. " % [f.call, f.n, f.of]
			+ ("The weather matched." if f.hit else "Today was one of the misses.")
		)
	if r.raw != r.delta:
		note += " Oil stops at zero."
	if s.day == 5:
		next = "Into the breakers"
	if finale:
		heading = (
			"You beat GLOSS!"
			if v.front_earned > v.rival_earned
			else ("A draw!" if v.front_earned == v.rival_earned else "GLOSS wins!")
		)
		note = (
			"Last run   •   %s. In two waves, your oil changed by %+d and GLOSS’s by %+d."
			% ["Storm" if storm else "Clear", v.front_earned, v.rival_earned]
		)
		next = "Sail home"
	u.box(Rect2(44, 141, 669, 532 if group else 647), u.PAPER, u.NAVY, 33, 6)
	u.icon("storm" if storm else "sun", 119, 212, 74, u.LILAC if storm else u.ORANGE)
	u.label(heading, 181, 211, 51, u.INK, u.DISPLAY, 496, u.LEFT)
	u.line(88, 270, 668, 270, Color("b5d2c4"), 3.)
	for i in 2:
		var x := 94.
		var y := 335. + i * 114.
		var gain: int = r.delta if not i else r.rival_delta
		var cargo: int = total if not i else r.seats * 3
		u.panel(Rect2(84, y - 48, 588, 98), u.INK if not i else u.NAVY, 19)
		u.face("pixel" if not i else "gloss", x + 49, y, 80., gain >= 0)
		var tone := u.MINT if not i else u.GOLD
		var tag := "Crew" if not i else "GLOSS"
		u.label(
			"%s   •   %d %s" % [tag, cargo, "crate" if cargo == 1 else "crates"],
			x + 110.,
			y - 17.,
			29,
			tone,
			u.DISPLAY,
			306.,
			u.LEFT
		)
		u.label(label if not i else rival_text, x + 110., y + 19., 24, u.IVORY, u.heavy, 306., u.LEFT)
		u.label("%+d oil" % gain, 573, y, 37, u.CORAL if gain < 0 else u.CREAM, u.DISPLAY, 151.)
	u.text(note, Rect2(87, 516, 590, 125), 31, u.INK, u.heavy)
	if not group:
		u.button("advance", Rect2(124, 673, 510, 75), next, "gold", "next", 36, true)
	# Keep the sea clear for the two real moving hulls and their wakes.
	if a.animation < 1.93 and not u.reduced:
		var t := clampf(a.animation * .72, .0, 1.)
		var nodes := [a.sea.boat, a.sea.rival]
		for i in 2:
			var gain: int = r.delta if not i else r.rival_delta
			var p: Vector2 = a.sea.camera.unproject_position(nodes[i].position)
			var x := clampf(p.x + 178., 901., 1507.)
			var y := clampf(p.y - 58. - 72. * t, 223., 621.)
			var alpha: float = 1. - smoothstep(1.18, 1.83, a.animation)
			u.label(
				"%+d" % gain,
				x,
				y,
				58,
				Color(u.GOLD if gain >= 0 else u.CORAL, alpha),
				u.DISPLAY,
				122.,
				u.MID,
				12,
				Color(u.NAVY, alpha)
			)
