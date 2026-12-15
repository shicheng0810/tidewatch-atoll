extends RefCounted
## Illustrated field notes. Only an explicit hint or the shared demonstration
## may mark which observations to keep. A pupil's choice is not feedback.
const Drawing := preload("res://ui/faces.gd")
const Chart := preload("res://core/star_chart.gd")
const Lab := preload("res://core/island_lab.gd")
const Lesson := preload("res://core/lesson_run.gd")
const INDIGO := Color("363464")
const SHALLOWS := Color("ddf3f1")
const HAIRLINE := Color("accdd2")
const STAGES := {
	"recall": "Looking back",
	"remember": "What we found",
	"warm": "First idea",
	"launch": "Try it at sea",
	"test": "New mystery",
	"coach": "See it together",
	"practice": "One more try",
	"summary": "Island journal"
}


func draw(u: Drawing, a) -> void:
	var r: Lesson = a.radio.study.run
	var skill := r.skill()
	var chapter: String = str(skill + 1) + "    " + Chart.NAMES[skill]
	u.draw_rect(Rect2(0, 0, 1600, 900), Color("0915394c"))
	u.box(Rect2(62, 24, 536, 76), u.NAVY, u.INK, 26, 4)
	u.icon("radio", 112, 62, 46, u.MINT)
	u.label(chapter, 166, 61, 40, u.IVORY, u.DISPLAY, 390, u.LEFT)
	u.medallion("radio_voice", 1220, 64, "audio" if a.radio.voice else "mute")
	u.medallion("radio_repeat", 1315, 64, "again")
	u.medallion("pause", 1504, 64, "pause")
	u.box(Rect2(66, 123, 1468, 536), u.PAPER, u.NAVY, 39., 5.)
	u.panel(Rect2(71, 128, 1458, 113), u.INK, 34)
	u.draw_rect(Rect2(71, 190, 1458, 51), u.INK)
	u.face("pixel", 150, 184, 96., true)
	u.text(a.radio.spoken_caption(), Rect2(230, 140, 1240, 88), 32, u.IVORY, u.heavy)
	if r.task == "dock":
		summary(u, r)
		return
	var c := r.chart
	var show := r.task == "reflect"
	var mark := show or r.hinted
	var lab: Lab = a.radio.study.lab
	var active := show and lab != null and lab.action >= 0
	u.panel(Rect2(95, 258, 868, 265), INDIGO, 28)
	creature(u, c.creature, 144., 296., .8, true)
	u.label(Chart.CREATURES[c.creature], 188, 295, 33, u.GOLD, u.DISPLAY, 331, u.LEFT)
	if active and skill != 0:
		demonstration(u, c, lab)
	elif skill in [0, 3]:
		u.label("Tonight   /   " + c.focus(), 936, 296, 27, u.IVORY, u.heavy, 427, u.RIGHT)
		observations(u, c, mark, lab if active else null)
	elif skill == 1:
		probability(u, c, show)
	else:
		notebooks(u, c, show)
	var prompt: String = Chart.QUESTIONS[skill]
	if r.task == "basis":
		prompt = Chart.WHY[skill]
	if r.hinted:
		prompt = Chart.ACTIONS[skill]
	if show:
		prompt = lab.finding() if active else c.finding()
	var label: String = STAGES[r.stage]
	if active:
		label = lab.OPTIONS[skill][lab.action] if skill == 0 else "Our experiment"
	if r.task == "basis":
		label = "Your evidence"
	if r.hinted:
		label = "A clue from Pixel"
	u.panel(Rect2(984, 258, 512, 265), SHALLOWS, 27)
	u.label(label, 1240, 304, 35, u.TEAL, u.DISPLAY, 453)
	u.line(1031, 338, 1449, 338, HAIRLINE, 2)
	u.text(prompt, Rect2(1019, 352, 442, 148), 36, u.NAVY, u.heavy, u.MID)
	if show:
		rule(u, skill, lab)
	else:
		var choices := c.titles()
		for i in 3:
			var left := 95. + 472 * i
			var focus := i == r.selected
			u.panel(Rect2(left, 544, 458, 87), u.GOLD if focus else u.IVORY, 27, u.ORANGE if focus else HAIRLINE, 4)
			u.dot(left + 48, 587, 27, u.INK)
			u.label(str(i + 1), left + 48, 586, 34)
			u.label(choices[i], left + 92, 587, 32, u.NAVY, u.heavy, 348, u.LEFT)


func rule(u: Drawing, skill: int, lab: Lab = null) -> void:
	if not lab:
		u.panel(Rect2(95, 542, 1401, 91), u.INK, 25)
		u.star(148, 587, 27, u.GOLD, .55, 5, -PI * .5)
		u.text(Chart.PRINCIPLES[skill], Rect2(200, 550, 1269, 75), 32, u.IVORY, u.heavy)
		return
	u.label(Chart.PRINCIPLES[skill], 800, 553, 29, u.INK, u.heavy, 1400)
	for i in 3:
		var x := 95. + 472 * i
		var active := lab != null and lab.action == i
		u.panel(Rect2(x, 580, 458, 60), u.GOLD if active else u.INK, 23)
		u.dot(x + 39, 610, 20, u.NAVY if active else u.MINT)
		u.label(str(i + 1), x + 39, 610, 27, u.IVORY if active else u.INK)
		u.label(Lab.OPTIONS[skill][i], x + 82, 610, 30, u.INK if active else u.IVORY, u.DISPLAY, 360, u.LEFT)


func observations(u: Drawing, c: Chart, mark: bool, lab: Lab) -> void:
	for i in 8:
		var row: Array = c.rows[i]
		var x := 113. + 211. * (i % 4)
		var y := 331. + 92. * floorf(i / 4.)
		var match_both: bool = row[0] == c.wind and row[1] == c.sky
		var marked := lab.includes(row) if lab else mark and match_both
		u.panel(Rect2(x, y, 197, 81), u.GOLD if marked else u.IVORY, 17)
		u.icon(Chart.WINDS[row[0]], x + 23, y + 22, 30, u.INK)
		u.icon(Chart.SKIES[row[1]], x + 23, y + 58, 31, u.INK)
		u.label(Chart.WINDS[row[0]].capitalize(), x + 42, y + 22, 23, u.INK, u.heavy, 77, u.LEFT)
		u.label(Chart.SKIES[row[1]].capitalize(), x + 42, y + 57, 23, u.INK, u.heavy, 77, u.LEFT)
		u.panel(Rect2(x + 122, y + 6, 69, 69), INDIGO, 13)
		creature(u, c.creature, x + 156, y + 28, .53, row[2])
		u.label("Glow" if row[2] else "Dark", x + 156, y + 59, 21, u.GOLD if row[2] else u.IVORY, u.heavy, 62)


func creature(u: Drawing, kind: int, x: float, y: float, zoom: float, on: bool) -> void:
	u.local(x, y, zoom)
	var light := u.GOLD if on else Color("8c93b1")
	var body := u.MINT if on else Color("b2bcda")
	if on:
		u.dot(0, 0, 35., Color("fff1731c"))
		u.dot(0, 0, 28., Color("ffe98325"))
	match kind:
		0:
			for k in [-1., 1.]:
				u.line(0, -13, k * 14, -28, body, 3.)
				u.dot(k * 15, -28, 3.6, light)
				u.dot(k * 16, -6, 11., body)
				u.dot(k * 15, 6, 8., body)
			u.dot(0, 10, 14., light)
			u.dot(0, -10, 11., u.NAVY)
			u.dot(-4, -12, 2.6, u.IVORY)
			u.dot(4, -12, 2.6, u.IVORY)
		1:
			u.poly([-24, -10, -18, -21, 0, -27, 18, -21, 24, -10, 16, 15, 0, 24, -16, 15], body)
			for k in 5:
				u.line(0, 15, (k - 2) * 10, -13., INDIGO, 2.8)
			u.dot(0, 6, 13, light)
		2:
			for k in 6:
				var pos := Vector2.UP.rotated(k * PI / 3) * 17.
				u.dot(pos.x, pos.y, 10., body)
			u.star(0, 0, 20, light, .6, 6)
		3:
			u.line(0, 0, 0, 30, body, 3.)
			u.poly([-32, -17, -12, -14, 0, -21, 12, -14, 32, -17, 15, 9, 0, 13, -15, 9], body)
			u.star(0, -3, 14, light)
	if on:
		u.star(21, -20, 8., u.IVORY)
	else:
		u.line(-23, 23, 23, -23, INDIGO, 9.)
		u.line(-23, 23, 23, -23, u.IVORY, 4.)
	u.origin()


func probability(u: Drawing, c: Chart, show: bool) -> void:
	u.label(
		"One possible set of ten" if show else "Ten similar nights", 928, 296, 27, u.IVORY, u.heavy, 399, u.RIGHT
	)
	u.label("%d%% chance of glowing" % (c.rate * 10), 529, 368, 53, u.MINT, u.DISPLAY, 747)
	for i in 10:
		var x := 172. + 79. * i
		u.panel(Rect2(x - 33, 421, 66, 75), Color("50507c"), 20, Color("716e98"), 2)
		if show:
			creature(u, c.creature, x, 458, .86, c.example[i] < c.rate)
		else:
			u.label("?", x, 457, 43, u.IVORY)


func notebooks(u: Drawing, c: Chart, show: bool) -> void:
	u.label("Similar nights in each log", 928, 296, 27, u.IVORY, u.heavy, 445, u.RIGHT)
	for i in 3:
		var x := 126. + 272 * i
		var row: Array = c.books[i]
		u.panel(Rect2(x, 339, 257, 155), u.MINT if show and i == c.correct else u.PAPER, 19)
		u.panel(Rect2(x + 13, 339, 6, 155), HAIRLINE, 2)
		u.label("Log " + ["A", "B", "C"][i], x + 134, 373, 34, u.TEAL)
		u.label("%d glows" % row[0], x + 134, 419, 31, u.NAVY, u.heavy, 211)
		u.label("in %d nights" % row[1], x + 134, 461, 29, u.NAVY, u.heavy, 211)


func summary(u: Drawing, r: Lesson) -> void:
	var totals := r.totals()
	u.label("Island journal", 139, 298, 41, u.NAVY, u.DISPLAY, 425, u.LEFT)
	u.label(
		"A new look at an earlier idea" if r.recap_only else "A choice and its reason",
		1448,
		298,
		31,
		u.TEAL,
		u.heavy,
		770,
		u.RIGHT
	)
	var numbers := [totals.direct, totals.supported, totals.review]
	var labels := ["On the first try", "After practice", "To revisit"]
	for i in 3:
		var x := 95. + 472. * i
		u.panel(Rect2(x, 346, 458, 167), [SHALLOWS, Color("fee8b2"), Color("e3e4fa")][i], 28)
		u.label("%d of %d" % [numbers[i], r.seats], x + 229, 401, 48, u.INK)
		u.label(labels[i], x + 229, 465, 30, u.NAVY, u.heavy, 420)
	rule(u, r.unit)


func demonstration(u: Drawing, c: Chart, lab: Lab) -> void:
	var age := 3. if u.reduced else lab.elapsed
	match c.skill:
		1:
			u.label("Forecast    %d%% glow" % (c.rate * 10), 928, 296, 27, u.IVORY, u.heavy, 423, u.RIGHT)
			if lab.count == 10:
				u.label("10 simulated nights", 529, 365, 39, u.MINT, u.DISPLAY, 747)
				for i in 10:
					var x := 172. + 79. * i
					u.panel(Rect2(x - 33, 421, 66, 75), Color("50507c"), 20, Color("716e98"), 2)
					if age >= i * .085:
						creature(u, c.creature, x, 458, .86, lab.sample[i])
			else:
				u.label("100 simulated nights", 529, 346, 29, u.MINT, u.heavy, 720)
				for i in 100:
					var x := 168. + (i % 20) * 37. + (26. if i % 20 >= 10 else 0.)
					var y := 379. + floorf(i / 20.) * 30.
					if age < i * .01:
						u.dot(x, y, 4., HAIRLINE)
					elif lab.sample[i]:
						u.star(x, y, 14., u.GOLD, .56, 5, -PI * .5)
					else:
						u.dot(x, y, 9., HAIRLINE)
						u.dot(x, y, 6., INDIGO)
		2:
			u.label("Before   /   Now", 928, 296, 27, u.IVORY, u.heavy, 445, u.RIGHT)
			for i in 3:
				var x := 126. + 272 * i
				var row: Array = lab.books[i]
				var percent := lab.fraction(row)
				var before: float = percent - lab.last_shift[i]
				u.panel(Rect2(x, 338, 257, 166), u.IVORY, 20)
				u.label("Log " + ["A", "B", "C"][i], x + 129, 365, 29, u.TEAL)
				u.label(
					"%d%%   →   %d%%" % [roundi(before), roundi(percent)], x + 129, 413, 32, u.INK, u.DISPLAY, 240
				)
				u.panel(Rect2(x + 22, 445, 213, 10), HAIRLINE, 4)
				u.panel(Rect2(x + 22, 445, 2.13 * lerpf(before, percent, minf(1., age * 2.)), 10), u.TEAL, 4)
				u.label("%d in %d" % [row[0] + lab.lit, row[1] + lab.extra], x + 129, 478, 26, u.NAVY, u.heavy, 240)
		3:
			u.label("Tonight   /   " + c.focus(), 936, 296, 27, u.IVORY, u.heavy, 427, u.RIGHT)
			u.label("Same sky   /   Recent observations", 529, 357, 31, u.MINT, u.heavy, 750)
			for i in 8:
				var x := 187. + 98. * i
				if i >= lab.sample.size():
					u.panel(Rect2(x - 44, 396, 88, 100), Color("4a4876"), 19)
					continue
				var wind: int = lab.sample[i]
				var color := u.GOLD if wind == c.wind else u.PAPER
				var y := 396. - (10. * maxf(0., 1. - age * 3.) if i == lab.sample.size() - 1 else .0)
				u.panel(Rect2(x - 44, y, 88, 100), color, 19)
				u.icon(Chart.WINDS[wind], x, y + 33, 43, u.INK)
				u.label(Chart.WINDS[wind].capitalize(), x, y + 72, 23, u.NAVY, u.heavy, 82)
