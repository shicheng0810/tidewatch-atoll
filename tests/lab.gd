extends SceneTree
const Fixture := preload("res://../tests/voyage_fixture.gd")
const Lab := preload("res://core/cargo_lab.gd")
const Voyage := preload("res://core/voyage.gd")
var checks := 0
var failures := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 10:
			printerr("FAIL ", why)


func gain(stakes: Array, hit: bool) -> float:
	var sum := 0
	for stake: int in stakes:
		sum += stake if hit else [0, 0, -2, -6][stake]
	return float(sum) / stakes.size()


func test(seats: int, mixed: bool, changing: bool) -> void:
	var v := Fixture.at("finish", seats, mixed, changing)
	var before := v.pack()
	var logbook := v.model.logbook.duplicate(true)
	var prior := .0
	for day in 6:
		var receipt: Dictionary = v.results["s3_" + str(day)][0]
		prior += float(receipt.raw) / receipt.seats
	for batch in 12:
		var lab := Lab.new(v, seats, 33103 + batch)
		var copy := Lab.new(Voyage.restore(before), seats, 33103 + batch)
		check(lab.days == copy.days, "same seed gave different weather")
		check(lab.quota == [10, 30, 20], "changed test mix")
		check(not lab.set_rule([]) and not lab.set_rule(Fixture.every(seats, 3)), "invalid ballot")
		for i in 3:
			check(lab.set_rule(Fixture.every(seats, i)), "set plan")
		check(lab.phase == "run" and not lab.set_rule([1]), "fourth rule")
		check(absf(lab.replay.x - prior) < .0001, "old loads different from recorded payouts")
		check(absf(lab.replay.y - 4.) < .0001, "known six-day policy")
		check(lab.choose(Fixture.every(seats, 1)) == "", "changed weather before seeing results")
		lab.run_to(22)
		var partial := lab.fresh
		lab.run_to(9)
		check(lab.count == 22 and lab.fresh == partial, "animation ran backwards")
		lab.run_to(165)
		check(lab.count == 60 and lab.phase == "results" and lab.totals == lab.quota, "test did not finish once")
		var old := .0
		var plan := .0
		for i in 60:
			var r: Dictionary = v.results["s3_" + str(i % 6)][0]
			var hit: bool = lab.days[i].actual == r.f.call
			old += gain(r.stakes, hit)
			plan += gain([1 if r.f.tie else 2 if r.f.n == 7 else 3], hit)
		check(
			absf(old - lab.fresh.x) < .001 and absf(plan - lab.fresh.y) < .001,
			"different outcomes for original and new plans"
		)
		var final := lab.fresh
		var days := lab.days.duplicate(true)
		check(lab.choose(Fixture.every(seats, 0)) == "Repack", "repack")
		for i in 3:
			lab.set_rule(Fixture.every(seats, i))
		lab.run_to(60)
		check(lab.reusing and lab.days == days and lab.fresh == final, "moved goalposts when repacking")
		check(lab.takeaway().contains("before"), "failed to flag already-seen days")
		check(lab.choose(Fixture.every(seats, 1)) == "Fresh days", "fresh request")
		check(not lab.reusing and lab.days != days, "same test after fresh request")
		lab.run_to(60)
		var vote := Fixture.every(seats, 2)
		if seats % 2 == 0:
			for i in seats:
				vote[i] = i % 2
		check(lab.choose(vote) == "Report", "exit on majority or tie")
		check(v.pack() == before and v.model.logbook == logbook, "trial modified campaign or trained on test data")


func _initialize() -> void:
	for seats in range(1, 11):
		test(seats, false, false)
		test(seats, true, seats > 1)
	print("Cargo lab: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
