extends RefCounted
## New observation sets for an island, held apart from the voyage log.
## The same card drives the display and the evidence check. An answer is
## derived from the displayed records, never supplied by a speech service.
const Forecast := preload("res://core/forecast.gd")
const UNITS := ["wind", "twins", "thin", "ice"]
const NAMES := ["Wind Gap", "Twin Beacons", "Sun Shoal", "Ice Reach"]
const CREATURES := ["Fireflies", "Moon shells", "Star flowers", "Sky rays"]
const WINDS := ["calm", "gusty", "ice"]
const SKIES := ["bright", "dark"]
const COUNTS := [3, 4, 5, 4, 3, 5]
const RATES := [7, 3, 8, 4, 9, 6, 2, 1]
const LIGHT := 10
const DARK := 11
const EVEN := 12
const EXPECT := 20
const BOOK := 40
const COLLECT := 50
const OLD := 51
const PROMISE := 52
const OPEN := -1
const DUNNO := -2
# A spoken number remains a number. Other explanations are limited concepts.
const CHANCE := 11
const SIZE := 12
const WIND := 13
const ALWAYS := 17
const QUESTIONS := [
	"On matching nights, which result is more common?",
	"About how often will they glow on ten similar nights?",
	"Which log has the most evidence for a typical night?",
	"What should Pixel do before trusting a prediction?"
]
const WHY := [
	"How many nights matched both clues?",
	"Could the very next night go either way? Why?",
	"Why could a tiny, perfect log fool us?",
	"Which wind is missing from our log?"
]
const ACTIONS := [
	"Count only nights with the same wind and the same sky.",
	"Picture ten similar nights. Leave room for either result.",
	"Look at the number of nights behind each glow rate.",
	"Compare tonight’s wind with every wind in the log."
]
const PRINCIPLES := [
	"Match both clues first. Only then count how often each result happened.",
	"A forecast describes a pattern across many nights. One night can surprise us.",
	"A very small group can look perfect by luck. Collect more similar examples.",
	"A new kind of wind calls for new observations. Say what you still need."
]
var skill: int
var creature: int
var wind: int
var sky: int
var rows := []
var books := []
var labels := []
var example := []
var rate := 0
var correct := OPEN
var proof := OPEN
var lit := 0
var count := 0


static func shuffled(entries: Array, stream) -> Array:
	var values := entries.duplicate(true)
	for i in range(values.size() - 1, 0, -1):
		var j := int(stream.next() * (i + 1))
		var old = values[i]
		values[i] = values[j]
		values[j] = old
	return values


func _init(unit: int, cycle: int, seat: int, round_id: int) -> void:
	assert(unit in range(4) and cycle >= 0 and seat in range(10) and round_id in range(4))
	skill = unit
	var serial := cycle * 7 + seat * 3 + round_id
	# Distinct examples for the cold check, first idea, transfer and extra practice.
	creature = (2 + round_id + seat + cycle) % 4
	wind = (cycle + seat + round_id + unit) % 3
	sky = (cycle + seat / 2 + round_id + unit) % 2
	var stream := Forecast.Stream.new(cycle + 1, "class:%d:%d:%d" % [seat, unit, round_id])
	var options: Array
	var solution: int
	match unit:
		0:
			# Include both kinds of distractors. Counting all eight leads
			# to a different result from counting the matched nights.
			var matched: int = COUNTS[serial % COUNTS.size()]
			var mode: int = (cycle + seat + round_id) % 3
			if mode == 2:
				matched = 4
			var bright := 1 if mode == 0 else matched - 1 if mode == 1 else 2
			var extra := bright * 2 <= matched
			for i in 8:
				if i < matched:
					rows.append([wind, sky, i < bright])
				elif i % 2:
					rows.append([(wind + 1) % 3, sky, extra])
				else:
					rows.append([wind, 1 - sky, extra])
			rows = shuffled(rows, stream)
			for row in rows:
				if row[0] == wind and row[1] == sky:
					count += 1
					lit += int(row[2])
			proof = count
			solution = LIGHT if 2 * lit > count else DARK if 2 * lit < count else EVEN
			options = [LIGHT, DARK, EVEN]
		1:
			rate = RATES[serial % RATES.size()]
			options = [EXPECT + rate, EXPECT + 10 - rate, EXPECT + 10]
			solution = EXPECT + rate
			proof = CHANCE
		2:
			var small := 2 + serial % 2
			var large := 10 + 2 * (serial % 4)
			books = shuffled([[small, small], [4 + serial % 2, 6 + serial % 2], [large - 3, large]], stream)
			var most := -1
			for i in 3:
				if books[i][1] > most:
					most = books[i][1]
					solution = BOOK + i
			proof = SIZE
			options = [BOOK, BOOK + 1, BOOK + 2]
		3:
			for i in 8:
				rows.append([(wind + 1 + i % 2) % 3, sky if i < 5 else 1 - sky, stream.next() > .38])
			rows = shuffled(rows, stream)
			solution = COLLECT
			proof = WIND + wind
			options = [COLLECT, OLD, PROMISE]
	# Keep log labels aligned with their positions. The largest moves with its log.
	labels = options if unit == 2 else shuffled(options, stream)
	if unit == 1:
		# One possible set, not an order in which the next ten nights must occur.
		# Draw once after the answer positions, never from the animation loop.
		example = shuffled(range(10), stream)
	correct = labels.find(solution)
	assert(correct in range(3))


func valid_explanation(code: int) -> bool:
	match skill:
		0:
			return code >= 0 and code <= 10
		3:
			return code >= WIND and code < WIND + WINDS.size()
		_:
			return code in [CHANCE, SIZE, ALWAYS]


func accepts(code: int) -> bool:
	return proof == code


func focus() -> String:
	return "%s wind   /   %s sky" % [WINDS[wind].capitalize(), SKIES[sky]]


func titles() -> Array:
	var out := []
	for value in labels:
		match value:
			LIGHT:
				out.append("Glow more often")
			DARK:
				out.append("Dark more often")
			EVEN:
				out.append("A tie")
			COLLECT:
				out.append("Collect new matches")
			OLD:
				out.append("Use old winds only")
			PROMISE:
				out.append("Promise a glow")
			_:
				if value >= BOOK:
					out.append("Log " + ["A", "B", "C"][value - BOOK])
				else:
					out.append("About %d in 10" % (value - EXPECT) if value - EXPECT < 10 else "All ten nights")
	return out


func finding() -> String:
	match skill:
		0:
			return "%d nights match. %d glowed and %d stayed dark." % [count, lit, count - lit]
		1:
			return "About %d in 10. The next ten could look different." % rate
		2:
			return (
				"Log %s covers %d nights. A perfect tiny log can change fast."
				% [["A", "B", "C"][correct], books[correct][1]]
			)
		_:
			return "No %s wind in the log. Collect nights like this one first." % WINDS[wind]


func cue(suffix: String) -> String:
	return "island_" + UNITS[skill] + "_" + suffix
