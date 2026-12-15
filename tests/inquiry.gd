extends SceneTree
const Inquiry := preload("res://core/inquiry.gd")
const Fixture := preload("res://../tests/voyage_fixture.gd")
var checks := 0
var errors := 0


func test(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors < 12:
			printerr("FAIL ", reason)


func sail(s: Inquiry, i: int) -> void:
	test(s.navigate(Fixture.every(s.crew, i)), "cannot navigate")
	for seat in s.crew:
		if seat % 2:
			s.boost(seat)
	for frame in 680:
		if s.frame(1. / 50., Vector2.ZERO):
			break
	test(s.phase in ["receipt", "miss"], "docking")
	test(s.chosen == i, "unexpected buoy")


func run(count: int, port: String, seed_key: int) -> void:
	var s := Inquiry.new(count, seed_key)
	var initial := s.model.logbook.duplicate(true)
	test(s.request(port, false), "route missing")
	test(not s.respond([]) and not s.respond(Fixture.every(count, -1)), "invalid ballot")
	test(not s.respond(Fixture.every(count, 3)), "out of range")
	test(not s.request("finish", false) and not s.request("", false), "unknown route")
	test(s.respond(Fixture.every(count, 0)), "opening")
	test(s.route == port and s.phase == "load", "ignored plan")
	var original := s.route
	var draws := []
	for i in 3:
		if s.phase == "review":
			var wrong := Fixture.every(count, (Inquiry.EXPECTED[port] + 1) % 3)
			test(s.respond(wrong) and s.phase == "coach", "respond to misunderstanding")
			test(s.keep_going() and s.phase == "review", "opportunity to revise")
			test(s.respond(Fixture.every(count, Inquiry.EXPECTED[port])), "revise")
			test(s.first_try == 0 and s.review_tries == 2, "retry overwrote understanding")
			test(s.phase == "transfer" and s.route != original, "same transfer")
			test(s.respond(Fixture.every(count, Inquiry.EXPECTED[s.route])), "transfer")
		var loadout := Fixture.every(count, 0)
		for seat in count:
			loadout[seat] = (i + seat) % 3
		test(s.respond(loadout) and s.phase == "sail", "launch")
		var goal := s.goal.duplicate()
		test(s.buoys.count(goal) == 1, "ambiguous buoy")
		if i == 0:
			var extra := "ice" if s.route != "ice" else "thin"
			test(s.request(extra, true), "next port")
			test(s.goal == goal and s.goods == loadout, "reassigned cargo or changed goal")
		var old := s.energy.duplicate()
		var old_days := s.model.logbook.size()
		if seed_key % 4 == 1:
			sail(s, (s.buoys.find(s.goal) + 1) % 3)
			test(
				s.phase == "miss" and s.model.logbook.size() == old_days and s.deliveries.size() == i,
				"mistake added a sample"
			)
			test(s.energy == old and s.goods == loadout, "mistake cost cargo")
			test(s.keep_going() and s.hints and s.goal == goal, "no hint")
		sail(s, s.buoys.find(s.goal))
		test(s.phase == "receipt" and s.leg == i + 1, "lost a delivery")
		var d: Dictionary = s.deliveries[i]
		var day: Array = d.reading
		draws.append(day[2])
		if d.replay:
			test(initial[d.replay - 1] == day, "rewrote history")
		else:
			test(day == s.model.sample(seed_key, "radio:%s:%d" % [s.route, i], goal), "future depends on action")
		test(
			s.model.logbook.size() == old_days + int(not d.holdout and not d.replay),
			"double counted or trained on test"
		)
		for seat in count:
			var expected := maxi(0, old[seat] + Inquiry.CHANGE[int(day[2] == "storm")][loadout[seat]])
			test(s.energy[seat] == expected, "cargo paid wrong seat")
		test(s.keep_going(), "stuck on receipt")
	if port == "twins":
		test(draws.slice(0, 2) == ["storm", "clear"], "missing counterexample")
	test(s.phase == "results" and s.leg == 3, "lost report")
	test(s.model.logbook.slice(0, 30) == initial, "changed original history")
	test(not s.respond([0]) and not s.request("ice", false), "modified finished run")


func _initialize() -> void:
	for count in range(1, 11):
		for port in Inquiry.ROUTES:
			for i in range(1, 11):
				run(count, port, i)
		for value in 3:
			var s := Inquiry.new(count, 317)
			s.respond(Fixture.every(count, value))
			test(s.route == ["twins", "ice", "wind"][value], "automatic adaptation")
	print("Pixel radio: ", checks, " checks, 400 routes, ", errors, " failures")
	quit(int(errors > 0))
