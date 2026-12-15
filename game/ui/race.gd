extends RefCounted
## The target ring is projected from the animated pickup itself.
const Drawing := preload("res://ui/faces.gd")
const Channel := preload("res://core/channel.gd")
const Seats := preload("res://app/stations.gd")


func draw(u: Drawing, a) -> void:
	var c: Channel = a.channel
	var group := c.crew > 1
	var w: Dictionary = c.waves[mini(c.index, c.count - 1)]
	var label: String = {"pages": "Log rescue", "ice": "Ice wind", "rings": "Breakers", "signal": "Storm signal"}[
		c.style
	]
	u.box(Rect2(32, 25, 409, 77), u.NAVY, u.INK, 25, 4)
	u.icon("compass", 77, 62, 46, u.HONEY)
	u.label(label, 116, 62, 35, u.CREAM, u.DISPLAY, 209., u.LEFT)
	u.label("%d / %d" % [mini(c.index + 1, c.count), c.count], 375, 62, 30, u.MINT, u.DISPLAY, 97.)
	u.box(Rect2(1130, 25, 312, 77), u.NAVY, u.INK, 25, 4)
	u.icon("flag", 1173, 62, 39, u.GOLD)
	u.label("%d right" % c.hits, 1257, 62, 31, u.IVORY, u.DISPLAY, 126.)
	u.label("×%d" % c.streak, 1383, 62, 33, u.GOLD, u.DISPLAY, 85)
	u.medallion("pause", 1517, 63, "pause")
	if a.begin_time > 0:
		var line: String = "Ready!" if a.begin_time > .51 else "Go!"
		u.label(line, 800, 392, 100, u.GOLD, u.DISPLAY, 725., u.MID, 19, u.NAVY)
		u.label(a.voyage.step.task, 800, 493, 47, u.IVORY, u.DISPLAY, 966., u.MID, 11, u.NAVY)
		return
	if c.manual():
		u.box(Rect2(468, 32, 635, 65), u.NAVY, u.INK, 21, 3)
		var task := "Catch the " + ("pages" if c.style == "pages" else "rings") + "   •   Avoid rocks"
		if c.elevated():
			var target: Vector3 = a.sea.markers.hulls[1].position + Vector3.UP * 1.32
			var p: Vector2 = a.sea.camera.unproject_position(target)
			var color := u.HONEY if c.jump_window() else u.IVORY
			if p.x < 1525.:
				u.loop(p.x, p.y, 83, u.INK, 10.)
				u.loop(p.x, p.y, 83, color, 6.)
				u.icon("up", p.x, p.y + 119., 46, u.NAVY)
				u.icon("up", p.x, p.y + 115., 46, color)
			task = "Jump!" if c.jump_window() else "High ring   •   Wait for gold"
			if c.raised_at >= .0:
				task = "Up and over!"
		u.label(task, 785, 64, 34, u.GOLD if c.elevated() else u.IVORY, u.DISPLAY, 586.)
		if a.radio.story.running(a):
			return
		u.medallion("up", 87, 340, "up", 43)
		u.medallion("down", 87, 554, "down", 43)
		u.box(Rect2(245, 765, 1110, 99), u.NAVY, u.INK, 31, 3)
		u.keycap("↑", 307, 813, 51., 49.)
		u.keycap("↓", 377, 813, 51., 49.)
		u.label(
			"D-pad or left stick" if u.controller else "Steer or click a lane", 589, 814, 31, u.CREAM, u.heavy, 351
		)
		u.keycap("A" if u.controller else "Space", 896, 813, 122., 49.)
		u.button(
			"jump",
			Rect2(1024, 781, 295, 58),
			"Jump",
			"white" if c.elevated() and not c.jump_window() else "gold",
			"up",
			32
		)
	else:
		var active := c.active()
		var cue: String = {
			"signal": "Signal only for more storms",
			"ice": "Catch only ice wind",
			"pages": "Tap for each page",
			"rings": "Tap for each ring"
		}[c.style]
		if a.radio.story.running(a) and c.style in ["pages", "rings"]:
			cue = "Watch the next " + ("page" if c.style == "pages" else "ring")
		u.panel(Rect2(457, 31, 659, 66), u.NAVY, 21, u.INK, 3)
		u.label(cue, 786, 63, 34, u.CREAM, u.DISPLAY, 624.)
		if c.style == "signal":
			u.box(Rect2(516, 111, 546, 151), u.PAPER, u.NAVY, 23, 5)
			u.odds(548, 129, 488, w.f, 45.)
			u.label(
				(
					"%d %s    /    %d clear"
					% [w.f.storms, "storm" if w.f.storms == 1 else "storms", w.f.of - w.f.storms]
				),
				789,
				218,
				33,
				u.INK,
				u.DISPLAY,
				475.
			)
		if not c.resolved and not c.done():
			var obj: MeshInstance3D = a.sea.markers.hulls[1]
			var p: Vector2 = a.sea.camera.unproject_position(obj.position + Vector3.UP * .94)
			if p.x < 1548.:
				u.loop(p.x, p.y, 97, u.NAVY, 8.)
				u.loop(p.x, p.y, 97, u.HONEY if active else u.IVORY, 5.)
				if active:
					u.arc(
						p.x,
						p.y,
						102,
						-PI * .5,
						TAU * (1. - (c.phase - c.OPEN) / (c.CROSS - c.OPEN)) - PI * .5,
						u.GOLD,
						9.
					)
		if a.radio.story.running(a):
			return
		var action := "Wait for gold"
		if c.resolved:
			action = "Next buoy"
		elif active:
			action = "Gold ring open"
		if active and c.fired.count(true) == c.crew:
			action = "Signal sent!" if c.style == "signal" else "Nets out!"
		if group:
			u.box(Rect2(37, 695, 1526, 185), u.NAVY, u.INK, 30, 4)
			u.label(action, 800, 731, 32, u.GOLD if active else u.CREAM)
			var pitch := minf(175., 1482. / c.crew)
			for i in c.crew:
				var fired: bool = c.fired[i]
				var state: String = "!ready" if fired else ""
				if c.resolved:
					state = "Yes" if c.answers[i] == w.wanted else "Miss"
				u.chip(
					i,
					800. + (i - (c.crew - 1) * .5) * pitch,
					810,
					Seats.cap(a.seats.devices[i]),
					state,
					fired,
					1. - a.seats.press_age[i] * 3,
					pitch - 11.
				)
		else:
			u.box(Rect2(305, 748, 990, 118), u.NAVY, u.INK, 31, 3)
			u.label(action, 528, 806, 33, u.GOLD if active else u.PALE, u.DISPLAY, 361.)
			if active and not c.fired[0]:
				u.button(
					"tap",
					Rect2(767, 767, 483, 70),
					"Press A" if u.controller else "Space   /   Click",
					"gold",
					"flag",
					36,
					true
				)
			else:
				u.label("Tap only for a match", 1004, 806, 30, u.CREAM, u.heavy, 478.)
	if a.fx_time > 0. and a.result_fx:
		var win: bool = a.result_fx == "hit"
		var word: String = {
			"rock": "Rock!", "hit": "Nice!", "partial": "%d / %d" % [c.last.caught, c.crew], "miss": "Missed"
		}[a.result_fx]
		if not c.manual() and not c.last.wanted and win:
			word = "Good pass!"
		var lift: float = 0. if u.reduced else (1. - a.fx_time / .79) * 43.
		u.label(word, 772, 435. - lift, 64, u.GOLD if win else u.IVORY, u.DISPLAY, 493., u.MID, 15, u.NAVY)
