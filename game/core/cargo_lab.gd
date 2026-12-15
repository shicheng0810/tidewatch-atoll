extends RefCounted
## Counterfactual exercise built entirely from six settled Strait deliveries.
## Forecasts, stake vectors and test weather are separate. The two plans face
## identical outcomes. No test day is added to the voyage or to a training log.
const Forecast := preload("res://core/forecast.gd")
const Voyage := preload("res://core/voyage.gd")
const COPIES := 10
const TYPES := 3
const DAYS := 6
const SIZE := DAYS * COPIES
const ACTIONS := ["Repack", "Fresh days", "Report"]

var crew: int
var key: int
var batch := 0
var phase := "pack"
var rules: Array = []
var forecasts: Array = []
var original: Array = []
var days: Array = []
var replay := Vector2.ZERO
var fresh := Vector2.ZERO
var count := 0
var cursor := 0
var reusing := false
var quota: Array[int] = [0, 0, 0]
var hits: Array[int] = [0, 0, 0]
var totals: Array[int] = [0, 0, 0]
var generator := Forecast.new()


func _init(voyage: Voyage, seats: int, seed_value: int) -> void:
	assert(seats >= 1 and seats <= 10 and voyage.finished and not voyage.challenge)
	key = seed_value
	crew = seats
	var seen := {}
	for i in DAYS:
		var result: Dictionary = voyage.results["s3_" + str(i)][0]
		var f: Dictionary = result.f
		var code: String = f.wind + "+" + f.sky
		if not seen.has(code):
			# Rebuild the forecast using only the original training set.
			seen[code] = generator.forecast(f.wind, f.sky)
			forecasts.append(seen[code])
		original.append(
			{"code": code, "hit": f.hit, "stakes": result.stakes.duplicate(), "wind": f.wind, "sky": f.sky}
		)
	forecasts.sort_custom(func(a, b): return a.n * b.of < b.n * a.of)
	assert(forecasts.size() == TYPES)
	for item in original:
		item.row = forecasts.find(seen[item.code])
		assert(item.row >= 0)
		quota[item.row] += COPIES
	prepare()


func prepare() -> void:
	days.clear()
	for i in SIZE:
		var src: Dictionary = original[i % DAYS]
		var reading := generator.sample(key, "lab:test:%d:%d" % [batch, i], [src.wind, src.sky])
		days.append({"row": src.row, "hit": reading[2] == forecasts[src.row].call, "actual": reading[2]})


func valid(ballot: Array) -> bool:
	if ballot.size() != crew:
		return false
	for index in ballot:
		if not index is int or index < 0 or index >= TYPES:
			return false
	return true


func set_rule(ballot: Array) -> bool:
	if phase != "pack" or not valid(ballot):
		return false
	rules.append(ballot.map(func(i): return i + 1))
	cursor += 1
	if cursor == TYPES:
		begin()
	return true


static func mean_gain(loads: Array, hit: bool) -> float:
	var gain := 0
	for cargo in loads:
		gain += Forecast.pay(cargo, hit)
	return float(gain) / loads.size()


func pair(source: Dictionary, hit: bool) -> Vector2:
	return Vector2(mean_gain(source.stakes, hit), mean_gain(rules[source.row], hit))


func begin() -> void:
	count = 0
	phase = "run"
	replay = Vector2.ZERO
	fresh = Vector2.ZERO
	hits.fill(0)
	totals.fill(0)
	# A score compares the change per player before the tank floor, which
	# keeps plans comparable when the class size changes between sessions.
	for src in original:
		replay += pair(src, src.hit)


func run_to(limit: int) -> void:
	if phase != "run":
		return
	while count < mini(limit, SIZE):
		var d: Dictionary = days[count]
		var row: int = d.row
		var gain := pair(original[count % DAYS], d.hit)
		fresh += gain
		hits[row] += int(d.hit)
		totals[row] += 1
		count += 1
	if count == SIZE:
		phase = "results"


func choose(ballot: Array) -> String:
	if phase != "results" or not valid(ballot):
		return ""
	var tally := [ballot.count(0), ballot.count(1), ballot.count(2)]
	var top: int = tally.max()
	# A tie goes back to the report. New data is never drawn without a win.
	var winner := 2 if tally.count(top) > 1 else tally.find(top)
	if winner == 0:
		rules.clear()
		cursor = 0
		reusing = true
		phase = "pack"
	elif winner == 1:
		batch += 1
		reusing = false
		prepare()
		begin()
	return ACTIONS[winner]


func takeaway() -> String:
	var old := replay.y - replay.x
	var now := fresh.y - fresh.x
	if reusing:
		return "You tried these days before. Pick Fresh days to check your plan on unseen weather."
	if absf(old) < .01 and absf(now) < .01:
		return "Both plans earned the same amount. Repack one load to see how a miss changes the cost."
	if old * now < 0:
		return "The lead switched! A plan that wins on six days can lose on new days."
	if absf(now) < .01:
		return "It’s a draw. A new set of days can tell a different story."
	return (
		"Your new plan earned more here. Would it still win on fresh days?"
		if now > 0
		else "The old loads earned more here. Check the cost of a miss before you repack."
	)
