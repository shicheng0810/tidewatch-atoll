extends SceneTree
const Survey := preload("res://core/survey.gd")
const Pilot := preload("res://core/pilot.gd")
var fails := 0
var checks := 0
var routes := 0
var collided := 0
var longest := .0


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		if fails < 7:
			printerr("FAIL ", msg)
		fails += 1


func run(n: int, key: int) -> void:
	var s := Survey.new(n, key)
	var correct := key % 3 == 1
	var none := key % 3 == 0
	s.acknowledge()
	check(s.phase == "sail" and s.forecast.fog, "initial weather")
	check(not s.navigate([]), "empty ballot")
	var hits := 0
	var votes := []
	votes.resize(n)
	for batch in 2:
		for turn in 4:
			check(s.mark == turn and s.phase == "sail", "round")
			var right := s.buoys.find(s.goal)
			check(right >= 0 and s.buoys.count(s.goal) == 1, "findable")
			for i in n:
				votes[i] = right if correct else (right + 1) % 3 if none else i % 3
			var ok := s.navigate(votes)
			check(ok, "unreachable buoy")
			if not ok:
				return
			routes += 1
			var destination := s.chosen
			hits += int(destination == right)
			if n > 1:
				check(not s.navigate(votes), "changed majority after launch")
				check(s.boost(0) and not s.boost(0), "repeated boost")
			var frames := 0
			while s.phase == "sail" and frames < 590:
				frames += 1
				s.frame(1. / 30., Vector2.ZERO, key % 7 == 2)
				collided += int(not Pilot.water(s.pilot.pos))
			longest = maxf(longest, frames / 30.)
			check(
				frames < 590 and destination == s.chosen and s.phase == "receipt",
				"auto pilot did not reach chosen day"
			)
			check(s.forecast.exact == hits and s.samples.size() == batch * 4 + turn + 1, "training contamination")
			s.acknowledge()
		check(s.phase == "predict" and not s.test([]), "early audit")
		votes.fill(s.leader())
		var log_copy = s.model.logbook.duplicate(true)
		var q := s.test(votes)
		check(q and s.outcome.right == n and s.outcome.days.size() == 20, "score")
		check(s.outcome.storms == s.outcome.days.count("storm"), "test set count")
		check(log_copy == s.model.logbook and log_copy.size() == 30 + (batch + 1) * 4, "test set leaked")
		check(not s.test(votes), "can reroll result")
		if none:
			check(s.leader() == 2 and s.forecast.fog, "no evidence")
		if correct:
			check(s.forecast.exact == s.samples.size(), "all exact records")
		s.start_sailing()


func _initialize() -> void:
	for seed_index in range(1, 151):
		run(1 + seed_index % 10, seed_index + 73)
	check(collided == 0, "grounded on charted routes " + str(collided))
	var p := Pilot.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9113
	for i in 640:
		var stick := Vector2.RIGHT.rotated(rng.randf() * TAU)
		for j in 20:
			p.frame(1. / 24, stick, 1.)
		check(Pilot.water(p.pos), "free steering escaped " + str(p.pos))
		var goal := Vector2(rng.randf_range(-11., 11.), rng.randf_range(-4.9, 4.9))
		if not Pilot.water(goal):
			continue
		# The first tangent leg must work from a position against an island.
		if p.course(goal):
			var last := p.pos
			for end in p.waypoints:
				check(Pilot.clear(last, end), "path cutting rock")
				last = end
			p.cancel()
		else:
			check(false, "missing route from shore")
	print("Survey: %d checks, %d routes, longest %.2f s, %d failures" % [checks, routes, longest, fails])
	quit(int(fails > 0))
