extends RefCounted
## Turn-level evidence, separate from oil, races, buttons and campaign saves.
## A demonstration or a second answer can never overwrite the first answer.
const Chart := preload("res://core/star_chart.gd")
const UNSEEN := -1
const MISS := 0
const MATCH := 1
const PASS_TURN := 2
var unit: int
var previous: int
var cycle: int
var seats: int
var stage := ""
var task := ""
var turn := 0
var order: Array = []
var current := 0
var chart: Chart
var pre: Array = []
var post: Array = []
var recall: Array = []
var practice: Array = []
var selected := -1
var hinted := false
var needs: Array = []
var recap_only: bool


static func blank(n: int) -> Array:
	var rows := []
	for i in n:
		rows.append({"pick": UNSEEN, "basis": UNSEEN, "help": false, "word": false, "clue": false})
	return rows


func _init(target: int, prior: int, sequence: int, people: int) -> void:
	assert(target in range(-1, 4) and prior in range(-1, 4) and people in range(1, 11))
	assert(sequence >= 0 and (target != -1 or prior != -1))
	recap_only = target < 0
	unit = target if not recap_only else prior
	previous = prior
	cycle = sequence
	seats = people
	pre = blank(seats)
	post = blank(seats)
	recall = blank(seats)
	practice = blank(seats)
	start_round("recall" if previous >= 0 else "warm")


func rows() -> Array:
	match stage:
		"warm", "launch":
			return pre
		"recall", "remember":
			return recall
		"practice":
			return practice
		_:
			return first()


func first() -> Array:
	return recall if recap_only else post


func skill() -> int:
	return previous if stage in ["recall", "remember"] else unit


func start_round(name: String) -> void:
	stage = name
	task = "puzzle"
	current = 0
	order = []
	# Practice starts with the first player who needs another example.
	var lead: int = (cycle + int({"recall": 3, "warm": 0, "test": 1, "practice": 2}[stage])) % seats
	for i in seats:
		var seat: int = (lead + i) % seats
		if name != "practice" or seat in needs:
			order.append(seat)
	assert(not order.is_empty())
	show_question()


func show_question() -> void:
	turn = order[current]
	task = "puzzle"
	selected = -1
	hinted = false
	var part: int = {"recall": 0, "warm": 1, "test": 2, "practice": 3}[stage]
	chart = Chart.new(skill(), cycle, turn, part)


func begin_test() -> bool:
	if stage != "water":
		return false
	start_round("test")
	return true


func support(word_only := false) -> void:
	if task in ["puzzle", "basis"]:
		# Word help counts as support. It must not color matching observations
		# or reveal a solution strategy. Keep an earlier clue if one was given.
		var row: Dictionary = rows()[turn]
		row.help = true
		if word_only:
			row.word = true
		else:
			row.clue = true
			hinted = true


func answer(op: String, value: int) -> bool:
	# Playback errors can be corrected before any feedback. Keep the help
	# marker, so repeating a hinted item cannot become an independent answer.
	if task == "basis" and op == "rethink" and value == 0:
		selected = -1
		rows()[turn].pick = UNSEEN
		task = "puzzle"
		return true
	if op == "advance" and value == 0 and task == "reflect":
		return proceed()
	if task not in ["puzzle", "basis"]:
		return false
	var skip := op == "unsure" and value == 0
	var record: Dictionary = rows()[turn]
	if task == "puzzle":
		if not skip and (op != "choose" or value < 0 or value > 2):
			return false
		selected = Chart.DUNNO if skip else value
		record.pick = PASS_TURN if skip else int(value == chart.correct)
		if stage != "warm" and not skip:
			task = "basis"
			hinted = false
			return true
		if skip and stage != "warm":
			record.basis = PASS_TURN
	else:
		if not skip and (op != "proof" or not chart.valid_explanation(value)):
			return false
		record.basis = PASS_TURN if skip else int(chart.accepts(value))
	complete_turn()
	return true


func complete_turn() -> void:
	if current + 1 < order.size():
		current += 1
		show_question()
		return
	selected = -1
	hinted = false
	task = "reflect"
	match stage:
		"warm":
			stage = "launch"
			demonstrate(pre)
		"recall":
			if recap_only:
				plan_support()
			else:
				stage = "remember"
				demonstrate(recall)
		"test":
			plan_support()
		"practice":
			finish()


func demonstrate(attempts: Array) -> void:
	# Replay the first hard case anonymously only after everybody has tried.
	for i in order:
		var row: Dictionary = attempts[i]
		if row.pick != MATCH or row.help or (row.basis not in [MATCH, UNSEEN]):
			var part := 1 if stage == "launch" else 0 if stage == "remember" or recap_only else 2
			chart = Chart.new(skill(), cycle, i, part)
			return


static func independent(row: Dictionary) -> bool:
	return row.pick == MATCH and row.basis == MATCH and not row.help


func plan_support() -> void:
	needs = []
	for i in seats:
		var row: Dictionary = first()[i]
		if not independent(row):
			needs.append(i)
	if needs.is_empty():
		finish()
	else:
		stage = "coach"
		demonstrate(first())


func finish() -> void:
	stage = "summary"
	task = "dock"


func proceed() -> bool:
	match stage:
		"remember":
			start_round("warm")
		"launch":
			stage = "water"
			task = ""
		"coach":
			start_round("practice")
		_:
			return false
	return true


func done(i: int) -> bool:
	if task not in ["puzzle", "basis"]:
		return true
	return i not in order or order.find(i) < current


func totals() -> Dictionary:
	var out := {"pre": 0, "direct": 0, "supported": 0, "review": 0, "return": 0}
	for i in seats:
		out.pre += int(pre[i].pick == MATCH and not pre[i].help)
		out["return"] += int(independent(recall[i]))
		if independent(first()[i]):
			out.direct += 1
		elif practice[i].pick == MATCH and practice[i].basis == MATCH:
			out.supported += 1
		else:
			out.review += 1
	return out


func report() -> Dictionary:
	if stage != "summary":
		return {}
	# Only bounded codes leave this object. Neither spoken words nor the answer keys do.
	var data := {"v": 1, "unit": unit, "previous": previous, "sequence": cycle, "review": recap_only, "seats": []}
	# Keep the original 12 values and binary help flags for older readers.
	# Only word-assisted reports need the extra per-stage detail. No words,
	# questions or vocabulary IDs are included in the report.
	var word_help := []
	var used_word := false
	for i in seats:
		var marks := []
		var support_types := []
		for row in [pre[i], post[i], practice[i], recall[i]]:
			marks.append_array([row.pick, row.basis, int(row.help)])
			support_types.append((2 if row.clue else 1) if row.word else 0)
			used_word = used_word or row.word
		data.seats.append(marks)
		word_help.append(support_types)
	if used_word:
		data.wordHelp = word_help
	return data
