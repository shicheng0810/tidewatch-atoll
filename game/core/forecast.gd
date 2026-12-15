extends RefCounted
## Data model for Episode 3. The two context tokens in the source Markov chain
## are (wind, sky). The log only contains triples, so a direct count of matching
## observations gives the same answer. Outcome generation is a separate stream.
const MASK := 0xffffffff
const COST := [[0, 0, -2, -6], [0, -1, -2, -6]]


class Stream:
	var word: int

	func _init(root: int, label: String) -> void:
		var h := 0x811c9dc5
		for c in label.to_ascii_buffer():
			h = ((h ^ c) * 0x01000193) & MASK
		word = h ^ ((root * 0x9e3779b1) & MASK)

	func next() -> float:
		word = (word + 0x6d2b79f5) & MASK
		var t := ((word ^ (word >> 15)) * (1 | word)) & MASK
		t = ((t + ((t ^ (t >> 7)) * (61 | t))) ^ t) & MASK
		return float((t ^ (t >> 14)) & MASK) / 4294967296.0


var root: int
var logbook: Array
var truth: Dictionary
var draws: Dictionary


func _init() -> void:
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/season.json"))
	var front: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/front.json"))
	root = int(s.seed)
	logbook = s.log
	truth = s.truth.merged(front.truth)
	draws = s.draws.merged(front.draws)
	var test_days := []
	for pair: String in draws.s4:
		for i in int(draws.s4[pair]):
			test_days.append(Array(pair.split("+")))
	var mix := Stream.new(root, "s4:mix")
	for i in range(test_days.size() - 1, 0, -1):
		var j := int(mix.next() * (i + 1))
		var first: Array = test_days[i]
		test_days[i] = test_days[j]
		test_days[j] = first
	draws.s4 = test_days


func forecast(wind: String, sky: String) -> Dictionary:
	var exact := 0
	var storms := 0
	var same_sky := 0
	var sky_storms := 0
	for d: Array in logbook:
		if d[1] == sky:
			same_sky += 1
			sky_storms += int(d[2] == "storm")
			if d[0] == wind:
				exact += 1
				storms += int(d[2] == "storm")
	if not exact:
		storms = sky_storms
	var of := exact if exact else same_sky
	var n := maxi(storms, of - storms)
	return {
		"wind": wind,
		"sky": sky,
		"storms": storms,
		"n": n,
		"of": of,
		"call": "storm" if storms * 2 >= of else "clear",
		"thin": of < 5,
		"tie": storms * 2 == of,
		"fog": exact == 0,
		"exact": exact
	}


func draw(stream: String, index: int) -> Array:
	var p: Array = draws[stream][index]
	return sample(root, "%s:%d" % [stream, index], p)


func sample(seed_value: int, key: String, pair: Array) -> Array:
	var rate: float = truth[pair[0] + "+" + pair[1]]
	return [pair[0], pair[1], "storm" if Stream.new(seed_value, key).next() < rate else "clear"]


func predict_day(stream: String, index: int) -> Dictionary:
	return observed(draw(stream, index))


func observed(day: Array) -> Dictionary:
	var f := forecast(day[0], day[1])
	f["actual"] = day[2]
	f["hit"] = f.call == day[2]
	return f


func add_day(d: Array) -> void:
	logbook.append(d.duplicate())


func check_days(count: int = 100) -> Dictionary:
	# Test days never train the model. Compare confidence groups over one test set.
	var hits := 0
	var sunny := 0
	var groups := {}
	var tiles := []
	for i in clampi(count, 0, draws.s4.size()):
		var f := predict_day("s4", i)
		var pct := roundi(100.0 * f.n / f.of)
		if not groups.has(pct):
			groups[pct] = [0, 0]
		groups[pct][0] += int(f.hit)
		groups[pct][1] += 1
		sunny += int(f.actual == "clear")
		hits += int(f.hit)
		tiles.append([pct, f.hit, f.actual])
	return {"groups": groups, "pixel": hits, "gloss": sunny, "tiles": tiles}


static func pay(load_count: int, correct: bool, fog: bool = false) -> int:
	assert(load_count >= 0 and load_count <= 3)
	return load_count if correct else COST[int(fog)][load_count]


static func recommended(f: Dictionary) -> int:
	if f.fog:
		return 0
	if f.thin:
		return 1
	if f.n * 5 > f.of * 4:
		return 3
	if f.n * 3 > f.of * 2:
		return 2
	return 1
