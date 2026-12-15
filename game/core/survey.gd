extends RefCounted
## Open-water fieldwork. The prefix for a training observation is always
## different from the prefix for a test day, even across repeated surveys.
const Forecast := preload("res://core/forecast.gd")
const Pilot := preload("res://core/pilot.gd")
const STOPS := 4
const TEST_DAYS := 20
const COLUMNS := [-9.85, 0., 9.85]
const BERTH := 1.36
const CONTEXTS := [
	["ice", "bright"], ["ice", "dark"], ["calm", "dark"], ["gusty", "dark"], ["calm", "bright"], ["gusty", "bright"]
]
const FORECASTS := ["More storms", "More clear days", "No leader"]
var model := Forecast.new()
var pilot := Pilot.new()
var crew: int
var random_key: int
var goal: Array
var phase := "brief"
var samples := []
var buoys := []
var positions := []
var chosen := -1
var votes := []
var tie_break := false
var boosters := []
var before: Dictionary
var forecast: Dictionary
var outcome: Dictionary
var set_no := 0
var last_match := false
var boost_time := .0
var wake_clock := .0
var total_distance := .0
var show_path := true
var mark: int:
	get:
		return samples.size() - set_no * STOPS


func _init(count: int, key: int) -> void:
	assert(count >= 1 and count <= 10)
	crew = count
	random_key = key
	goal = CONTEXTS[int(Forecast.Stream.new(key, "survey:goal").next() * 2)]
	before = model.forecast(goal[0], goal[1])
	forecast = before.duplicate()
	_present()


func _present() -> void:
	var rng := Forecast.Stream.new(random_key, "survey:routes:%d" % samples.size())
	var first := goal
	var second: Array = CONTEXTS[1] if first == CONTEXTS[0] else CONTEXTS[0]
	var third: Array = CONTEXTS[(2 if first[1] == "dark" else 4) + int(rng.next() * 2.)]
	buoys = [first, second, third]
	for i in [2, 1]:
		var j := int(rng.next() * (i + 1))
		var temp: Array = buoys[j]
		buoys[j] = buoys[i]
		buoys[i] = temp
	positions.clear()
	for i in 3:
		var z: float = (3.04 + rng.next() * 1.28) * (-1. if rng.next() < .5 else 1.)
		if absf(pilot.pos.x - COLUMNS[i]) < 3.76:
			z = absf(z) * (-1. if pilot.pos.y >= 0. else 1.)
		positions.append(Vector2(COLUMNS[i], z))
	# Never put all three buoys on the same line of the chart.
	if signf(positions[0].y) == signf(positions[1].y) and signf(positions[1].y) == signf(positions[2].y):
		var idx := 2 if pilot.pos.x < 0. else 0
		positions[idx].y *= -1.
	chosen = -1
	votes.clear()
	tie_break = false
	boosters.resize(crew)
	boosters.fill(false)
	boost_time = 0.


func start_sailing() -> void:
	if phase not in ["brief", "receipt", "results"]:
		return
	if phase == "results":
		set_no += 1
		outcome = {}
	if phase == "receipt" or samples.size() > 0:
		_present()
	phase = "sail"


func _ballot(values: Array) -> bool:
	if values.size() != crew:
		return false
	for value in values:
		if not value is int or value < 0 or value >= 3:
			return false
	return true


func navigate(values: Array) -> bool:
	if phase != "sail" or not _ballot(values) or (crew > 1 and chosen >= 0):
		return false
	var weights := [values.count(0), values.count(1), values.count(2)]
	var top: int = weights.max()
	tie_break = weights.count(top) > 1
	# A reproducible draw for ties. Never bias the winner toward the matching day.
	var rng := Forecast.Stream.new(random_key, "survey:tie:%d" % samples.size())
	var winners := []
	for i in 3:
		if weights[i] == top:
			winners.append(i)
	var selected: int = winners[int(rng.next() * winners.size())]
	if not pilot.course(positions[selected]):
		return false
	chosen = selected
	votes = values.duplicate()
	return true


func boost(index: int) -> bool:
	if phase != "sail" or index < 0 or index >= crew or (crew > 1 and (chosen < 0 or boosters[index])):
		return false
	boosters[index] = true
	boost_time = .85
	return true


func frame(dt: float, direction: Vector2, slow := false) -> bool:
	if phase != "sail" or dt <= 0.:
		return false
	dt = minf(dt, .08) * (.72 if slow else 1.)
	boost_time = maxf(0., boost_time - dt)
	var strength := minf(1., boost_time * 4.) if crew == 1 else float(boosters.count(true)) / crew
	if crew == 1 and direction.length_squared() > .032:
		chosen = -1
		votes.clear()
	var old := pilot.pos
	pilot.frame(dt, direction if crew == 1 else Vector2.ZERO, strength)
	total_distance += old.distance_to(pilot.pos)
	wake_clock += dt
	for i in 3:
		if chosen >= 0 and chosen != i:
			continue
		if pilot.pos.distance_to(positions[i]) <= BERTH:
			_log(i)
			return true
	return false


func _log(index: int) -> void:
	chosen = index
	pilot.cancel()
	pilot.moving = 0.
	var reading := model.sample(random_key, "survey:train:%d:%d" % [samples.size(), index], buoys[index])
	model.add_day(reading)
	samples.append(reading)
	last_match = reading[0] == goal[0] and reading[1] == goal[1]
	forecast = model.forecast(goal[0], goal[1])
	phase = "receipt"


func acknowledge() -> void:
	if phase == "brief":
		start_sailing()
	elif phase == "receipt":
		if mark < STOPS:
			start_sailing()
		else:
			phase = "predict"


func leader() -> int:
	if forecast.fog or forecast.tie:
		return 2
	return 0 if forecast.storms * 2 > forecast.of else 1


func test(values: Array) -> bool:
	if phase != "predict" or not _ballot(values):
		return false
	var batch := []
	var real_storms := 0
	var orig := 0
	var revised := 0
	for i in TEST_DAYS:
		var d := model.sample(random_key, "survey:test:%d:%d" % [set_no, i], goal)
		batch.append(d[2])
		real_storms += int(d[2] == "storm")
		orig += int(d[2] == before.call)
		revised += int(d[2] == forecast.call)
	outcome = {
		"days": batch,
		"storms": real_storms,
		"prior": orig,
		"after": revised,
		"right": values.count(leader()),
		"choice": values.duplicate(),
		"answer": leader()
	}
	phase = "results"
	return true
