extends RefCounted
## The speaking ring is driven by the actual audio gate. An empty ring waits
## for text. A completed star is a vote, never evidence of speaker identity.
const Drawing := preload("res://ui/faces.gd")
const STARS := Color("a8a2ff")
const DEEP := Color("101f47")
const TINT := Color("264c74")


func draw(u: Drawing, a) -> void:
	var helm = a.radio.helm
	var task: String = helm.job(a)
	var bridge = a.radio.bridge
	var status := int(bridge.light) if bridge else 0
	var level := float(bridge.level) if bridge and status == 1 else .0
	var colors := [u.PALE, Color("70ffca"), u.GOLD, STARS]
	var hue: Color = colors[clampi(status, 0, 3)]
	var time: float = 0. if u.reduced else a.sea.motion_time
	var crew: int = a.seats.devices.size()
	var multi := crew > 1
	var moving := task == "moving"
	u.box(Rect2(57, 690, 1486, 180), DEEP, u.NAVY, 38., 5.)
	u.panel(Rect2(65, 698, 1470, 164), DEEP, 32, Color(hue, .55), 2)
	orb(u, 163., 779., hue, time, status, level)
	var title: String = ["Ready for text", "Speak now", "Pixel is speaking", "Listening closely"][clampi(
		status, 0, 3
	)]
	if task == "resume":
		title = "Journey paused"
	elif moving:
		title = "Under way"
	elif multi and task not in ["lock", "dock", "reflect"]:
		title = "Player %d    /    %s" % [helm.turn + 1, title]
	u.label(
		title,
		250,
		748,
		38,
		hue,
		u.DISPLAY,
		636 if multi and (not moving or a.radio.story.running(a)) else 1040,
		u.LEFT
	)
	u.label(guide(a, task), 250, 806, 29, u.CREAM, u.heavy, 1252, u.LEFT)
	if multi and (not moving or a.radio.story.running(a)):
		constellation(u, a, helm.turn, hue, time)
	else:
		for i in 3:
			var x := 1321. + i * 63.
			var lit: bool = (a.voyage.lanterns if a.radio.story.running(a) else a.survey.leg) > i
			u.star(x, 746, 21 if lit else 16, u.GOLD if lit else TINT, .51, 5, -PI * .5)
			if lit:
				u.star(x, 743, 9, u.IVORY)


func guide(a, task: String) -> String:
	if task == "verify":
		return a.radio.helm.check.instruction()
	if task == "observe":
		return a.radio.study.watch.instruction(a.survey.lesson_route)
	if a.radio.study.showing() and task != "resume":
		return a.radio.study.instruction()
	if a.radio.explain.active() and task != "resume":
		return a.radio.explain.guide()
	if a.radio.story.running(a) and task != "resume":
		if a.screen == "race" and task != "moving" and a.radio.caption != a.radio.prompt:
			return a.radio.spoken_caption()
		return a.radio.story.describe(a)
	return guide_expedition(a, task)


func guide_expedition(a, task: String) -> String:
	if task == "moving":
		return "Watch the weather when we arrive. What happened to your lanterns?"
	if task == "resume":
		return "Say “keep going” to return to this turn."
	if task == "lock":
		return "All signals are in. Say “ready” to set our course."
	if task == "flag":
		if a.radio.caption not in ["sail", "sail_crew"]:
			return a.radio.spoken_caption()
		return "Say left, middle or right. You can also name the wind and the sky."
	if task == "continue":
		return (
			"Tell Pixel what the sky did, or say “keep sailing”."
			if a.survey.phase == "receipt"
			else "Say “ready” to try again, or ask Pixel for a hint."
		)
	match a.survey.phase:
		"load":
			return "Say “box one”, “deck three” or “tow five”. Which risk will you take?"
		"results":
			return (
				"Say “sail again” or “back to voyage”."
				if a.radio.home_seats
				else "Say “sail again” or “return to port”."
			)
	return "Tell Pixel your idea, or say the number of your choice."


func orb(u: Drawing, x: float, y: float, hue: Color, time: float, status: int, v: float) -> void:
	var pulse := 1. + .04 * sin(time * 2.41)
	if u.reduced:
		pulse = 1.
		v = 0.
	var r := 46. * pulse
	u.dot(x, y, 67., Color(hue, .06))
	u.dot(x, y, 57., Color(hue, .12))
	u.dot(x, y, r, Color("09213b"))
	u.loop(x, y, r, hue, 4.)
	var theta := time * .77
	u.arc(x, y, r + 13., theta, theta + 2.2, hue, 2.5)
	u.arc(x, y, r + 13., theta + PI, theta + PI + 2.2, hue, 2.5)
	u.star(x + cos(theta) * 59., y + sin(theta) * 59., 11., hue, .36, 4, theta)
	var height := [7., 14., 22., 14., 7.]
	for i in 5:
		var dx := x + (i - 2) * 11.
		var boost := sin(time * 7.2 + i * 1.42) if status in [2, 3] else v
		var h: float = height[i] * (1. + .44 * boost)
		u.line(dx, y - h, dx, y + h, hue, 6)
		u.dot(dx, y - h, 3, hue)
		u.dot(dx, y + h, 3, hue)


func constellation(u: Drawing, a, turn: int, hue: Color, time: float) -> void:
	var crew: int = a.seats.devices.size()
	var x := 1460. - 59. * (crew - 1)
	var y := 747.
	u.line(x, y, 1460., y, TINT, 3)
	for i in crew:
		var voted: bool = a.radio.study.run.done(i) if a.radio.study.showing() else a.seats.values[i] != -1
		var current := i == turn and not voted
		if current:
			u.loop(x, y, 25. + 1.7 * sin(time * 2.1), hue, 2.)
			u.dot(x, y, 20, hue)
		elif voted:
			u.star(x, y, 23., u.GOLD, .74, 5, -PI * .5)
		else:
			u.dot(x, y, 18, TINT)
		u.label(str(i + 1), x, y, 25, DEEP if voted or current else u.IVORY)
		x += 59.
