extends "res://core/survey.gd"
## A three-delivery expedition with a separate log. A radio request can change
## the question and the route. Only a ballot or a boat can change a result.
const ROUTES := ["twins", "wind", "ice", "thin"]
const NAMES := {"twins": "Twin Beacons", "wind": "Wind Gap", "ice": "Ice Reach", "thin": "Sun Shoal"}
const SUBJECTS := {
	"twins": ["gusty", "dark"], "wind": ["gusty", "dark"], "ice": ["ice", "dark"], "thin": ["gusty", "bright"]
}
const CARGO := ["Box one", "Deck three", "Tow five"]
const CHANGE := [[1, 3, 5], [1, 0, -2]]
const TESTS := {
	"twins": ["A storm is certain", "Storms lead", "Clear days lead"],
	"wind": ["Use either wind", "Ignore the sky", "Match both clues"],
	"ice": ["Check ice days", "Use only old clouds", "No storms here"],
	"thin": ["Always a storm", "Ignore every log", "Try more days"]
}
const EXPECTED := {"twins": 1, "wind": 2, "ice": 0, "thin": 2}
const CLAIMS := ["A storm is certain", "A storm is likelier", "Both are equal"]
const REMATCH := ["Sail again", "Return to port"]
var lesson_route := ""
var route := "twins"
var next_route := ""
var first_route := ""
var chosen_route := false
var opening: Array = []
var goods: Array = []
var energy: Array[int] = []
var deliveries := []
var revisions: Array = []
var transfer: Array = []
var misses := 0
var near_miss := []
var hints := false
var slow_sailing := false
var requests := 0
var first_try := -1
var review_tries := 0
var last_change := 0
var replay_day := 0
var leg: int:
	get:
		return deliveries.size()


func _init(count: int, key: int, initial := "") -> void:
	super(count, key)
	phase = "claim"
	energy.resize(count)
	energy.fill(2)
	preview("twins")
	if initial in ROUTES:
		request(initial, false)


func teach(port: String) -> bool:
	if not port in ROUTES or phase != "claim" or leg != 0 or opening:
		return false
	# The diagnostic is a different problem. Never synthesize a student ballot.
	lesson_route = port
	chosen_route = true
	first_route = port
	preview(port)
	phase = "load"
	return true


func request(candidate: String, committed: bool) -> bool:
	if candidate not in ROUTES:
		return false
	# Ballots belong to one visible problem. Never transfer a vote to a new one.
	if not lesson_route and (phase == "claim" or (phase == "load" and leg == 0 and not committed)):
		chosen_route = true
		preview(candidate)
		if phase == "load":
			first_route = candidate
	elif phase == "transfer" and not committed and candidate != first_route:
		preview(candidate)
	elif leg <= 1 or (leg == 2 and phase in ["receipt", "review", "coach"]):
		if candidate == route:
			return false
		next_route = candidate
	else:
		return false
	requests += 1
	return true


func preview(port: String) -> void:
	route = port
	goal = SUBJECTS[route].duplicate()
	if route == "wind" and leg == 1:
		goal = ["calm", "dark"]
	forecast = model.forecast(goal[0], goal[1])
	# Chosen replay days are illustrations, never new observations.
	replay_day = 0
	if leg < 2:
		if port == "twins":
			replay_day = [3, 2][leg]
		if port == "wind":
			replay_day = [2, 4][leg]
	before = forecast.duplicate()
	near_miss.clear()
	hints = false
	_deploy()


func _deploy() -> void:
	# Use the survey's clearance and navigation graph. Its initial random goal
	# is discarded. A distractor matches only wind, the other only sky.
	_present()
	var other_wind := "calm" if goal[0] == "gusty" else "gusty"
	var other_sky := "dark" if goal[1] == "bright" else "bright"
	buoys = [goal.duplicate(), [other_wind, goal[1]], [goal[0], other_sky]]
	var rng := Forecast.Stream.new(random_key, "radio:flags:%s:%d:%d" % [route, leg, misses])
	for i in [2, 1]:
		var j := int(rng.next() * (i + 1))
		var old: Array = buoys[i]
		buoys[i] = buoys[j]
		buoys[j] = old
	# After a near miss, use new moorings outside the boat's docking radius.
	for i in 3:
		var point: Vector2 = positions[i]
		if point.distance_to(pilot.pos) < 3.2:
			point.y = -4. if pilot.pos.y > 0. else 4.
			positions[i] = point


func frame(dt: float, direction: Vector2, slow := false) -> bool:
	return super(dt, direction, slow or slow_sailing)


func options() -> Array:
	match phase:
		"claim":
			return CLAIMS
		"load":
			return CARGO
		"review", "transfer":
			return TESTS[route]
		"results":
			return REMATCH
	return []


func recommended() -> String:
	if opening.has(0):
		return "twins"
	if opening.has(2):
		return "wind"
	return "ice"


func _next_test() -> void:
	var other := next_route
	if other == "" or other == first_route:
		if first_try != crew or misses > 0:
			other = "wind" if first_route != "wind" else "twins"
		else:
			other = "thin" if first_route == "ice" else "ice"
	next_route = ""
	preview(other)
	phase = "transfer"


func respond(values: Array) -> bool:
	if options().is_empty() or not _ballot(values):
		return false
	match phase:
		"claim":
			opening = values.duplicate()
			if not chosen_route:
				preview(recommended())
			first_route = route
			phase = "load"
		"load":
			goods = values.duplicate()
			phase = "sail"
		"review":
			revisions = values.duplicate()
			review_tries += 1
			var right := values.count(EXPECTED[route])
			if first_try < 0:
				first_try = right
			if right < crew:
				phase = "coach"
			else:
				_next_test()
		"transfer":
			transfer = values.duplicate()
			phase = "load"
		_:
			return false
	return true


func keep_going() -> bool:
	match phase:
		"miss":
			_deploy()
			hints = true
			phase = "sail"
		"receipt":
			if leg == 1:
				preview(route)
				phase = "load"
			elif leg == 2:
				phase = "review"
			else:
				phase = "results"
		"coach":
			# Offer a second private attempt. A third lecture will not help.
			if review_tries < 2:
				phase = "review"
			else:
				_next_test()
		_:
			return false
	return true


func _log(index: int) -> void:
	if phase != "sail" or index < 0 or index > 2 or goods.size() != crew:
		return
	chosen = index
	pilot.cancel()
	pilot.moving = 0.
	var pair: Array = buoys[index]
	if pair != goal:
		near_miss = pair.duplicate()
		misses += 1
		phase = "miss"
		return
	var reading: Array
	if replay_day:
		reading = model.logbook[replay_day - 1].duplicate()
		assert(reading.slice(0, 2) == goal)
	else:
		# Independent of what players said, steering time, buoy index, cargo
		# or number of retries. The transfer day is held out of training.
		reading = model.sample(random_key, "radio:%s:%d" % [route, leg], goal)
		if leg < 2:
			model.add_day(reading)
	forecast = model.forecast(goal[0], goal[1])
	var rain := int(reading[2] == "storm")
	var delta := []
	last_change = 0
	for seat in crew:
		var amount: int = maxi(-energy[seat], CHANGE[rain][goods[seat]])
		energy[seat] += amount
		delta.append(amount)
		last_change += amount
	deliveries.append(
		{
			"route": route,
			"replay": replay_day,
			"reading": reading.duplicate(),
			"before": before.duplicate(),
			"after": forecast.duplicate(),
			"cargo": goods.duplicate(),
			"delta": delta,
			"holdout": leg == 2
		}
	)
	samples.append(reading)
	goods.clear()
	phase = "receipt"


func power() -> int:
	var total := 0
	for n in energy:
		total += n
	return total


func exact_text(f: Dictionary) -> String:
	if f.fog:
		return "0 matching days"
	return "%d storms in %d" % [f.storms, f.of]


func evidence() -> String:
	if route == "wind" and phase in ["review", "coach", "transfer"]:
		return "Gusty  7 / 10     •     Calm  4 / 8     •     Both dark"
	if route == "twins" and phase in ["review", "coach"]:
		return "Day 3   Storm     •     Day 2   Clear     •     Same clues"
	if route == "thin" and phase in ["review", "coach"]:
		return "Started with 2 storms in 2 days.   Now  " + exact_text(forecast)
	if route == "ice" and not forecast.fog:
		return "New ice log   •   " + exact_text(forecast)
	return "%s wind   •   %s sky   •   %s" % [goal[0].capitalize(), goal[1].capitalize(), exact_text(forecast)]
