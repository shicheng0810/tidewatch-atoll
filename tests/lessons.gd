extends SceneTree
## Independently reconstruct the correct answer from public observations.
const Lab := preload("res://core/island_lab.gd")
const Card := preload("res://core/star_chart.gd")
const Lesson := preload("res://core/lesson_run.gd")
var checks := 0
var errors := 0


func expect(condition: bool, why: String) -> void:
	checks += 1
	if condition:
		return
	errors += 1
	if errors < 8:
		printerr("FAIL ", why)


func solve(c: Card) -> void:
	expect(c.titles().size() == 3 and c.correct >= 0 and c.correct < 3, "three answers")
	expect(c.labels.count(c.labels[0]) == 1 and c.labels[1] != c.labels[2], "distinct choices")
	expect(c.accepts(c.proof) and not c.accepts(17), "incorrect reason key")
	var chosen: int = c.labels[c.correct]
	match c.skill:
		0:
			var glow := 0
			var dark := 0
			var traps := 0
			var total := 0
			for row in c.rows:
				total += int(row[2])
				if row[0] != c.wind:
					traps |= 1
				elif row[1] != c.sky:
					traps |= 2
				elif row[2]:
					glow += 1
				else:
					dark += 1
			expect(traps == 3 and c.rows.size() == 8, "missing distractors")
			expect(c.proof == glow + dark and dark > 0 and glow > 0, "not a count")
			expect(chosen == (10 if glow > dark else 11 if dark > glow else 12), "wrong result")
			expect(signi(glow - dark) != signi(total - 4), "counting entire log also works")
		1:
			expect(chosen - 20 == c.rate and c.rate > 0 and c.rate < 10, "expected glow count")
			var order := c.example.duplicate()
			order.sort()
			expect(order == range(10), "illustration must cover 10 nights")
			expect(c.proof == 11 and c.labels.has(30), "certainty not distinguished")
		2:
			var largest := 0
			for i in 3:
				if c.books[i][1] > c.books[largest][1]:
					largest = i
			expect(c.books[largest][0] < c.books[largest][1], "perfect record always wins")
			expect(chosen == 40 + largest and c.proof == 12, "largest log not accepted")
		3:
			var known := {}
			for row in c.rows:
				known[row[0]] = true
			expect(known.size() == 2 and not known.has(c.wind), "no missing wind")
			expect(c.proof == 13 + c.wind and chosen == 50, "new observation")
			for i in 3:
				expect(c.accepts(13 + i) == (i == c.wind), "wrong wind")
			expect(not c.accepts(16), "unnamed wind")


func variety() -> void:
	var cases := 0
	for unit in 4:
		var answers := [0, 0, 0]
		var targets := {}
		for cycle in 60:
			for seat in 10:
				var used := {}
				for part in 4:
					var c := Card.new(unit, cycle, seat, part)
					solve(c)
					cases += 1
					answers[c.correct] += 1
					targets[c.labels[c.correct]] = true
					var key := JSON.stringify([c.rows, c.rate, c.books, c.skill, c.wind, c.sky])
					expect(not used.has(key), "same evidence in one lesson")
					used[key] = true
					var repeat := Card.new(unit, cycle, seat, part)
					expect(
						(
							c.labels == repeat.labels
							and c.rows == repeat.rows
							and c.correct == repeat.correct
							and c.example == repeat.example
						),
						"unrepeatable"
					)
				var here := Card.new(unit, cycle, seat, 2)
				var revisit := Card.new(unit, cycle + 1, seat, 0)
				expect(
					(
						[here.wind, here.sky, here.rows, here.rate, here.books]
						!= [revisit.wind, revisit.sky, revisit.rows, revisit.rate, revisit.books]
					),
					"next-day copy"
				)
		expect(answers.min() > 565 and answers.max() < 1050, "biased position " + str(answers))
		expect(targets.size() == [3, 8, 3, 1][unit], "missing outcomes")
	print("Reconstructed ", cases, " questions.")


func sequence(seats: int, unit: int, previous: int) -> void:
	var r := Lesson.new(unit, previous, 19, seats)
	var turn_count := 0
	var answers := {}
	while r.task != "dock" and turn_count < 150:
		turn_count += 1
		expect(r.report().is_empty(), "partial report")
		var key := r.stage + str(r.turn)
		var i := r.turn
		match r.task:
			"puzzle":
				expect(not answers.has(key) and not r.done(i), "already done")
				answers[key] = true
				expect(not r.answer("proof", r.chart.proof) and not r.answer("choose", 3), "skip decision")
				if r.stage == "practice":
					expect(i % 4 != 0, "help assigned after correct answer")
					expect(r.answer("choose", r.chart.correct), "fresh practice")
				else:
					if i % 4 == 2:
						r.support()
					if i % 4 == 3:
						expect(r.answer("unsure", 0), "no abstention")
					else:
						expect(r.answer("choose", r.chart.correct), "no choice")
			"basis":
				expect(not r.answer("choose", 1) and not r.answer("advance", 0), "bypassed evidence")
				if i % 4 == 2 and r.stage != "practice":
					expect(r.answer("rethink", 0) and r.task == "puzzle", "correction blocked")
					expect(r.rows()[i].pick < 0 and r.rows()[i].help, "correction reset help")
					expect(r.answer("choose", r.chart.correct) and r.task == "basis", "recovery lost turn")
				if i % 4 == 3:
					expect(r.answer("unsure", 0), "unsure evidence")
				elif i % 4 == 1 and r.stage != "practice":
					var wrong: int = [0, 17, 17, 13 + (r.chart.wind + 1) % 3][r.skill()]
					expect(not r.answer("proof", [11, 1, 13, 17][r.skill()]), "reason from wrong island")
					expect(r.answer("proof", wrong), "unrecognized claim")
				else:
					expect(r.answer("proof", r.chart.proof), "basis")
			"reflect":
				expect(r.answer("advance", 0), "advance")
			_:
				expect(r.stage == "water" and unit >= 0, "no water")
				expect(r.begin_test() and not r.begin_test(), "twice")
	var summary := r.report()
	expect(r.task == "dock" and summary.seats.size() == seats, "missing results")
	var totals := r.totals()
	expect(totals.direct == ceili(seats / 4.) and totals.review == floori(seats / 4.), "totals")
	expect(totals.supported + totals.direct + totals.review == seats, "overlap")
	expect(not r.answer("choose", 1) and summary == r.report(), "repeated response")
	for i in seats:
		var learner: Array = summary.seats[i]
		expect(learner.size() == 12 and learner[1] == -1, "mark layout")
		expect((learner[0] == -1) == (unit < 0) and (learner[9] == -1) == (previous < 0), "unasked")
		expect((learner[6] == -1) == (i % 4 == 0), "extra help")
		expect((learner[3] == -1) == (unit < 0), "standalone recheck")
		var j := 9 if unit < 0 else 3
		expect(learner[j + 1] == [1, 0, 1, 2][i % 4], "overwritten evidence")
		expect(learner[j + 2] == int(i % 4 == 2), "hint flag")


func playground() -> void:
	var distributions := {}
	var observed := {}
	for i in 80:
		for kind in 4:
			var card := Card.new(kind, i, i / 8, 1)
			var original := JSON.stringify([card.rows, card.books, card.labels, card.rate, card.example])
			var lab := Lab.new(card, i)
			expect(not lab.change(-1) and not lab.change(3), "invalid demonstration")
			for n in 20:
				var option := n % 2
				var old := lab.lit
				var old_n := lab.count
				expect(lab.change(option) and lab.action == option, "missing demonstration")
				match kind:
					0:
						var matches := 0
						var lights := 0
						for row in card.rows:
							if row[1] == card.sky and (not option or row[0] == card.wind):
								matches += 1
								lights += int(row[2])
						expect(matches == lab.count and lights == lab.lit, "experiment counts")
						expect(lab.count == card.count if option else lab.count > card.count, "wind filter")
					1:
						var goal := 100 if option else 10
						expect(
							lab.sample.size() == goal and lab.sample.count(true) == lab.lit,
							"trial disagrees with picture"
						)
						if old_n:
							expect(lab.previous == old and lab.previous_n == old_n, "comparison lost")
						var rate := card.rate
						distributions[rate] = distributions.get(rate, 0) + lab.lit
						observed[rate] = observed.get(rate, 0) + goal
					2:
						for j in 3:
							var book: Array = card.books[j]
							var percent: float = 100. * (book[0] + floorf((n + 1.) / 2.)) / (book[1] + n + 1)
							expect(is_equal_approx(lab.fraction(book), percent), "wrong update to book")
							expect((lab.last_shift[j] >= 0.) == bool(option), "a dark night raised the rate")
					3:
						expect(lab.count == (n + 1) / 2 and lab.extra == n + 1, "missing wind count")
						expect(
							(
								lab.sample.size() == mini(n + 1, 8)
								and (lab.sample.back() == card.wind) == bool(option)
							),
							"wind trace"
						)
			expect(
				lab.change(2) and lab.action < 0 and lab.extra == 0 and lab.sample.is_empty() and lab.previous < 0,
				"reset"
			)
			expect(
				original == JSON.stringify([card.rows, card.books, card.labels, card.rate, card.example]),
				"experiment changed source"
			)
	expect(distributions.size() == 8, "missing rates")
	for rate in distributions:
		expect(absf(float(distributions[rate]) / observed[rate] - float(rate) / 10.) < .025, "biased trial")


func _initialize() -> void:
	variety()
	playground()
	for i in 10:
		for unit in 4:
			sequence(i + 1, unit, -1)
			sequence(i + 1, unit, (unit + 1) % 4)
			sequence(i + 1, -1, unit)
	print("Island lessons: ", checks, " checks, ", errors, " failures")
	quit(int(errors > 0))
