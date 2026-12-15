extends RefCounted
## The authoritative campaign. Only settled actions are persisted. Replay is
## deterministic and never executes UI or file operations.
const Route := preload("res://content/route.gd")
const Forecast := preload("res://core/forecast.gd")
const VERSION := 3
const MAX_EVENTS := 2500
var model := Forecast.new()
var route: Array
var crew: int
var first_crew: int
var challenge: bool
var run_seed: int
var cursor := 0
var oil: int
var rival := 0
# The oil target accounts for changing class size. Before the first shipment,
# use today's crew size. Afterwards average the number of contributors.
var loads_made := 0
var contributors := 0
var lamp_unit: int:
	get:
		return maxi(1, roundi(float(contributors) / loads_made)) if loads_made else crew
var lanterns: int:
	get:
		return int(oil > 0) + int(oil >= 10 * lamp_unit) + int(oil >= 20 * lamp_unit)
var next_light: int:
	get:
		return [1, 10 * lamp_unit, 20 * lamp_unit, 20 * lamp_unit][lanterns]
var front_start := 0
var front_players := 0
var front_earned := 0
var rival_earned := 0
var signals := 0
var possible := 0
var record := 0
var points := 0
var pending := {}
var results := {}
var events: Array = []
var step: Dictionary:
	get:
		return route[cursor]
var finished: bool:
	get:
		return step.kind == "finish"


func _init(n := 1, is_run := false, key := 1) -> void:
	assert(n >= 1 and n <= 10)
	crew = n
	first_crew = n
	challenge = is_run
	run_seed = key
	route = Route.challenge() if challenge else Route.voyage()
	oil = n * 5
	rival = oil


func report() -> Dictionary:
	var seals := []
	for id in ["lock1", "lock2", "lock3", "transfer"]:
		if results.has(id):
			var r: Dictionary = results[id][0]
			seals.append([r.right, r.seats, results[id].size()])
	var high: Array = []
	var low: Array = []
	var safe := 0
	var fog := 0
	var missed := 0
	var hints := 0
	var risky := 0
	for id: String in results:
		var item: Dictionary = results[id][0]
		if item.kind == "count" and results[id].any(func(x): return x.hint):
			hints += 1
		if item.kind != "cargo":
			continue
		if item.f.fog:
			for v in item.stakes:
				fog += 1
				safe += int(v == 0)
		if id.begins_with("s3"):
			for v in item.stakes:
				if item.f.n * 10 > 8 * item.f.of:
					high.append(v)
				else:
					low.append(v)
				if v == 3:
					risky += 1
					missed += int(not item.f.hit)
	return {
		"seals": seals,
		"high": mean(high),
		"low": mean(low),
		"holds": safe,
		"fog": fog,
		"big": risky,
		"missed": missed,
		"hints": hints,
		"lanterns": lanterns,
		"signals": signals,
		"possible": possible,
		"oil": oil,
		"points": points,
		"record": record,
		"rival_gain": rival_earned,
		"crew_gain": front_earned,
		"started": front_players
	}


static func mean(a: Array) -> float:
	var s := 0.
	for v in a:
		s += v
	return s / maxi(1, a.size())


func day() -> Dictionary:
	return model.predict_day(step.stream, step.day)


func legal_loads() -> Array:
	match step.stream:
		"s5":
			return [0, 1]
		"g4":
			return [0, 1, 2, 3]
		_:
			return [1, 2, 3]


func attempts() -> int:
	return results.get(step.id, []).size()


func strip_range(seat: int) -> Vector2i:
	# Balance length by partition boundaries. Each of the thirty days has one owner.
	return Vector2i(floori(30. * seat / crew), floori(30. * (seat + 1) / crew))


func matches(i: int) -> bool:
	var d: Array = model.logbook[i]
	return d[0] == "gusty" and d[1] == "dark" and (step.stage == 0 or d[2] == "storm")


func correct_count(seat: int) -> int:
	var strip := strip_range(seat)
	var n := 0
	for i in range(strip.x, strip.y):
		if matches(i):
			n += 1
	return n


func options_for(i: int) -> int:
	match step.kind:
		"count":
			var span := strip_range(i)
			return span.y - span.x + 1
		"choice":
			return step.options.size()
		"cargo":
			return legal_loads().size()
	return 1


func _valid(values: Array) -> bool:
	if finished or events.size() >= MAX_EVENTS:
		return false
	if pending or step.kind in ["talk", "audit"]:
		return values.is_empty()
	var leg: bool = step.kind == "leg"
	if values.size() != (crew * step.count if leg else crew):
		return false
	for i in values.size():
		if not (values[i] is int) or values[i] < 0 or values[i] >= (2 if leg else options_for(i)):
			return false
	return true


# Count entry is an accessible alternative to the tile puzzle. If tiles were
# used, keep their identities so ten random tiles cannot pass as ten matches.
func _valid_evidence(values: Array, evidence: Dictionary) -> bool:
	if evidence.is_empty():
		return true
	if pending or step.kind != "count" or not evidence.get("hint") is bool:
		return false
	if evidence.size() != 2 or not evidence.get("tiles") is Array:
		return false
	var tiles: Array = evidence.tiles
	if tiles.size() > 30 or (tiles and (crew > 1 or tiles.size() != values[0])):
		return false
	var seen := {}
	for tile in tiles:
		if not whole(tile) or tile < 0 or tile >= 30 or seen.has(int(tile)):
			return false
		seen[int(tile)] = true
	return true


func commit(values: Array, evidence: Dictionary = {}) -> bool:
	if not _valid(values) or not _valid_evidence(values, evidence):
		return false
	var event := [cursor, crew, values.duplicate()]
	if evidence:
		event.append({"tiles": evidence.tiles.map(func(t): return int(t)), "hint": evidence.hint})
	events.append(event)
	if pending:
		if not pending.get("retry", false):
			cursor += 1
		pending = {}
		return true
	var entry := {"id": step.id, "kind": step.kind, "seats": crew, "values": values.duplicate(), "retry": false}
	match step.kind:
		"choice":
			entry.right = values.count(step.answer)
			entry.retry = step.lock and entry.right * 4 < crew * 3
			if step.id == "boast":
				entry.f = model.predict_day("s1", 0)
				var loss: int = crew - entry.right if entry.f.actual == "storm" else 0
				entry.delta = -loss
				oil = maxi(0, oil - loss)
			if step.id != "bet100":
				pending = entry
		"count":
			var good := []
			entry.marks = event[3].tiles if event.size() == 4 else []
			entry.hint = evidence.get("hint", false)
			entry.wrong = entry.marks.filter(func(t): return not matches(t))
			for i in crew:
				good.append(values[i] == correct_count(i) and entry.wrong.is_empty())
			entry.good = good
			entry.right = good.count(true)
			entry.retry = entry.right < crew
			pending = entry
		"cargo":
			_settle(entry)
			pending = entry
		"leg":
			_finish_leg(entry)
			pending = entry
		"talk", "audit":
			pass
	if not results.has(step.id):
		results[step.id] = []
	results[step.id].append(entry)
	if not pending:
		cursor += 1
	return true


func _settle(entry: Dictionary) -> void:
	loads_made += 1
	contributors += entry.seats
	var f := day()
	entry.f = f
	entry.stakes = []
	entry.raw = 0
	entry.earnings = []
	var loads := legal_loads()
	for v: int in entry.values:
		var n: int = loads[v]
		var pay := Forecast.pay(n, f.hit, f.fog)
		entry.stakes.append(n)
		entry.earnings.append(pay)
		entry.raw += pay
	var boss: bool = step.stream == "g4"
	if boss and step.day == 0:
		front_start = oil
		front_players = crew
		rival = oil
	var change := maxi(-oil, entry.raw)
	entry.delta = change
	oil += change
	entry.logged = false
	if boss:
		entry.rival_delta = maxi(-rival, crew * Forecast.pay(3, f.actual == "clear"))
		rival += entry.rival_delta
		front_earned += change
		rival_earned += entry.rival_delta
		# The whole team has to hold. Tomorrow's counts may change, never today's forecast.
		if f.fog and entry.stakes.count(0) == crew:
			model.add_day([f.wind, f.sky, f.actual])
			entry.logged = true


func _finish_leg(entry: Dictionary) -> void:
	var streaks: Array = []
	streaks.resize(crew)
	streaks.fill(0)
	var best := 0
	var score := 0
	for i in entry.values.size():
		var seat: int = i % crew
		if entry.values[i]:
			streaks[seat] += 1
			best = maxi(streaks[seat], best)
			score += 10 + mini(streaks[seat] - 1, 5) * 2
		else:
			streaks[seat] = 0
	var hits: int = entry.values.count(1)
	entry.right = hits
	entry.best = best
	entry.points = score
	signals += hits
	possible += entry.values.size()
	record = maxi(record, best)
	points += score
	# The navigation score does not change the oil used for the forecaster comparison.
	# Marrow supplies any missed readings. The same four real examples reach the model.
	if step.id == "frost_net":
		for i in 4:
			model.add_day(model.draw("s5log", i))


func change_players(n: int) -> bool:
	if n < 2 or n > 10 or first_crew == 1 or finished or challenge or events.size() >= MAX_EVENTS:
		return false
	if n != crew:
		events.append([cursor, n, "crew"])
		crew = n
	return true


func pack() -> Dictionary:
	return {"v": VERSION, "first": first_crew, "run": challenge, "seed": run_seed, "events": events.duplicate(true)}


static func whole(x: Variant) -> bool:
	return x is int or (x is float and is_finite(x) and x == floorf(x))


static func restore(data: Variant):
	if not data is Dictionary or not whole(data.get("v")) or data.v != VERSION or not whole(data.get("first")):
		return null
	if data.first < 1 or data.first > 10 or not data.get("run") is bool or not whole(data.get("seed")):
		return null
	if (
		data.seed < 0
		or data.seed > 0x7fffffff
		or not data.get("events") is Array
		or data.events.size() > MAX_EVENTS
	):
		return null
	var replay = load("res://core/voyage.gd").new(int(data.first), data.run, int(data.seed))
	for e in data.events:
		if not e is Array or e.size() not in [3, 4] or not whole(e[0]) or e[0] != replay.cursor or not whole(e[1]):
			return null
		if e[2] is String and e[2] == "crew":
			if (
				e.size() != 3
				or e[1] < 2
				or e[1] > 10
				or replay.first_crew == 1
				or not replay.change_players(int(e[1]))
			):
				return null
			continue
		if replay.crew != e[1] or not e[2] is Array or e[2].size() > 100:
			return null
		var vals: Array = []
		for n in e[2]:
			if not whole(n) or n < 0 or n > 30:
				return null
			vals.append(int(n))
		if e.size() == 4 and (not e[3] is Dictionary or not e[3]):
			return null
		if not replay.commit(vals, e[3] if e.size() == 4 else {}):
			return null
	return replay
