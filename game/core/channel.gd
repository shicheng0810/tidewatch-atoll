extends RefCounted
## Three-lane arcade simulation, independent of rendering, input device and UI.
## Each row resolves once at the bow. Invalid early presses never carry over.
const Forecast := preload("res://core/forecast.gd")
const CROSS := .79
const OPEN := .14
const JUMP_OPEN := .424
const BOW := 1.32
const WIDTH := 10.8
const LANES := 2.83
const SCHEDULE := [1, 0, 2, 1, 2, 0, 1, 2, 1, 0]
var count: int
var crew: int
var style: String
var waves := []
var beat: float
var index := 0
var phase := .0
var selected := 1
var position := 1.
var jump := 0.
var answers := []
var fired := []
var resolved := false
var result := []
var streak := 0
var per_seat := []
var raised_at := -1.
var best := 0
var hits := 0
var score := 0
var last: Dictionary = {}
var is_run: bool
var slow: bool


func _init(mission, relaxed := false) -> void:
	var s: Dictionary = mission.step
	style = s.style
	count = s.count
	crew = mission.crew
	is_run = mission.challenge
	slow = relaxed
	beat = (2.68 if is_run else 3.45)
	if style == "signal":
		beat += .88
	if is_run and style == "rings":
		beat = 2.43
	var random_stream := Forecast.Stream.new(mission.run_seed, "leg:" + s.id)
	var tests := [0, 1, 2, 4, 3, 6, 5, 0, 7, 2]
	var ice_slots: Array = [true, false, true, false, false, true, true, false, true, false]
	if is_run:
		for i in range(count - 1, 0, -1):
			var r := int(random_stream.next() * (i + 1))
			var a: int = tests[r]
			tests[r] = tests[i]
			tests[i] = a
			var b: bool = ice_slots[r]
			ice_slots[r] = ice_slots[i]
			ice_slots[i] = b
	for i in count:
		var lane: int = SCHEDULE[i % 10]
		if is_run:
			lane = (lane + int(random_stream.next() * 3)) % 3
		var row: Dictionary = {"lane": lane, "wanted": true, "rock": (lane + (1 if i % 2 == 0 else 2)) % 3}
		row.high = manual() and style == "rings" and (i in [2, 5, 8] or (is_run and i == 4))
		if style == "signal":
			var f: Dictionary = mission.model.predict_day("s4", tests[i])
			# Use log counts only. The observed test-set outcomes are never shown here.
			row.f = mission.model.forecast(f.wind, f.sky)
			row.wanted = f.storms * 2 > f.of
		elif style == "ice":
			row.wanted = ice_slots[i]
		waves.append(row)
	per_seat.resize(crew)
	per_seat.fill(0)
	answers.resize(crew)
	answers.fill(false)
	fired.resize(crew)
	fired.fill(false)


func manual() -> bool:
	return crew == 1 and style in ["pages", "rings"]


func done() -> bool:
	return index >= count


func active() -> bool:
	return not done() and phase >= OPEN and phase < CROSS and not resolved


func steer(lane: int) -> void:
	if manual():
		selected = clampi(lane, 0, 2)


func elevated() -> bool:
	return not done() and waves[index].high and not resolved


func jump_window() -> bool:
	return elevated() and phase >= JUMP_OPEN and phase < CROSS


func tap(seat: int) -> bool:
	if seat < 0 or seat >= crew or done():
		return false
	if manual():
		if elevated():
			if not jump_window() or raised_at >= 0.:
				return false
			raised_at = phase
		elif jump > 0:
			return false
		jump = 1.
		return true
	if not active() or fired[seat]:
		return false
	fired[seat] = true
	answers[seat] = true
	return true


func x_for(i: int) -> float:
	return (i - index + CROSS - phase) * WIDTH + BOW


func advance(dt: float) -> String:
	if done() or dt <= 0:
		return ""
	dt = minf(dt, .08) * (.66 if slow else 1.)
	jump = maxf(0., jump - dt * 1.23)
	if not manual():
		selected = waves[index].lane if style != "signal" else 1
	position = move_toward(position, float(selected), dt * 2.93)
	phase += dt / beat
	if raised_at >= 0. and phase < CROSS:
		# Time the arc to meet the elevated ring exactly at the bow.
		jump = 1. - .5 * clampf((phase - raised_at) / maxf(.056, CROSS - raised_at), 0., 1.)
	if phase >= CROSS and not resolved:
		resolved = true
		return _resolve()
	if phase >= 1.:
		index += 1
		phase -= 1.
		resolved = false
		raised_at = -1.
		answers.fill(false)
		fired.fill(false)
		if done():
			return "done"
		return "wave"
	return ""


func _resolve() -> String:
	var w: Dictionary = waves[index]
	var caught := 0
	var crashed := false
	if manual():
		answers[0] = absf(position - w.lane) < .53 and (not w.high or raised_at >= 0.)
		crashed = absf(position - w.rock) < .49 and (jump < .14 or jump > .9)
	for seat in crew:
		var good: bool = answers[seat] == w.wanted
		result.append(int(good))
		caught += int(good)
		per_seat[seat] = per_seat[seat] + 1 if good else 0
		if good:
			score += 10 + mini(per_seat[seat] - 1, 5) * 2
	hits += caught
	streak = streak + 1 if caught == crew else 0
	best = maxi(best, streak)
	last = {"row": index, "caught": caught, "wanted": w.wanted, "rock": crashed}
	if crashed:
		return "rock"
	return "hit" if caught == crew else ("partial" if caught else "miss")
