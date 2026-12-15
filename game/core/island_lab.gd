extends RefCounted
## A disposable experiment between rounds. The inputs are snapshots, so no
## experiment can alter the original evidence, next exercise or voyage weather.
const Chart := preload("res://core/star_chart.gd")
const Forecast := preload("res://core/forecast.gd")
const OPTIONS := [
	["Sky only", "Both clues", "Start over"],
	["Try 10 nights", "Try 100 nights", "Start over"],
	["Add a dark night", "Add a glow", "Start over"],
	["Old wind", "Missing wind", "Start over"]
]
var skill: int
var action := -1
var elapsed := 0.
var wind: int
var sky: int
var rate: int
var stream: Forecast.Stream
var rows: Array
var books: Array
var sample := []
var lit := 0
var count := 0
var extra := 0
var previous := -1
var previous_n := 0
var last_shift := []


func _init(c: Chart, cycle: int) -> void:
	skill = c.skill
	wind = c.wind
	sky = c.sky
	rate = c.rate
	rows = c.rows.duplicate(true)
	books = c.books.duplicate(true)
	stream = Forecast.Stream.new(cycle + 1, "try:%d:%d:%d" % [skill, c.creature, rate])


func includes(row: Array) -> bool:
	return row[1] == sky and (action == 0 and skill == 0 or row[0] == wind)


func change(choice: int) -> bool:
	if choice < 0 or choice > 2:
		return false
	elapsed = .0
	if choice == 2:
		action = -1
		count = 0
		lit = 0
		previous = -1
		previous_n = 0
		extra = 0
		sample.clear()
		last_shift.clear()
		return true
	action = choice
	match skill:
		0:
			count = 0
			lit = 0
			for row in rows:
				if includes(row):
					count += 1
					lit += int(row[2])
		1:
			if count:
				previous = lit
				previous_n = count
			lit = 0
			count = 10 if choice == 0 else 100
			sample.clear()
			for i in count:
				var glow := stream.next() * 10. < rate
				lit += int(glow)
				sample.append(glow)
		2:
			last_shift.clear()
			for book in books:
				var before := fraction(book)
				var after: float = 100. * (book[0] + lit + choice) / (book[1] + extra + 1)
				last_shift.append(after - before)
			lit += choice
			extra += 1
		3:
			var seen_wind := wind if choice else (wind + 1 + extra % 2) % 3
			if sample.size() == 8:
				sample.pop_front()
			sample.append(seen_wind)
			if seen_wind == wind:
				count += 1
			extra += 1
	return true


func fraction(book: Array) -> float:
	return 100. * (book[0] + lit) / (book[1] + extra)


func finding() -> String:
	match skill:
		0:
			return "%d matched. %d glowed. %d stayed dark." % [count, lit, count - lit]
		1:
			var previous_line := (
				"Last time, %d in %d." % [previous, previous_n] if previous >= 0 else "Try again. Will it change?"
			)
			return "Now %d in %d glow. %s" % [lit, count, previous_line]
		2:
			return "Compare the rates before and after one more night."
		_:
			return "New nights  %d\nWith missing wind  %d" % [extra, count]
