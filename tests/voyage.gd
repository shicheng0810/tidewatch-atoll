extends SceneTree
const Voyage := preload("res://core/voyage.gd")
const Channel := preload("res://core/channel.gd")
var checks := 0
var fails := 0


func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		fails += 1
		if fails < 20:
			printerr("FAIL ", detail)


func leg(m, ideal: bool, hz: float) -> Array:
	var a := Channel.new(m, hz == 30.)
	var t := 0
	var n := 0
	var press := 0
	var wanted := 0
	for w in a.waves:
		wanted += int(w.wanted)
	if a.style in ["signal", "ice"]:
		check(wanted >= 2 and wanted <= a.count - 2, "one-sided stream %d/%d %s" % [wanted, a.count, a.style])
	while not a.done() and t < 10000:
		t += 1
		var w: Dictionary = a.waves[a.index]
		if ideal:
			a.steer(w.lane)
			if a.jump_window() and a.raised_at < 0:
				check(a.tap(0) and not a.tap(0), "high ring jump")
			if not a.manual() and w.wanted and a.active():
				for s in a.crew:
					if not a.fired[s]:
						if a.tap(s):
							press += 1
						check(not a.tap(s), "double counted a seat")
		else:
			a.steer(w.rock)
		var ev := a.advance(1. / hz)
		if ev in ["miss", "partial", "hit", "rock"]:
			n += 1
	check(n == a.count and a.result.size() == a.count * m.crew, "wrong row count")
	if ideal:
		check(a.hits == a.count * a.crew, "miss in optimal lane")
		if not a.manual():
			check(press == wanted * a.crew, "input count")
	return a.result


func run(n: int, short_run: bool, ideal: bool) -> void:
	var m = Voyage.new(n, short_run, 12 + n)
	var ids := []
	var step := 0
	while not m.finished and step < 160:
		step += 1
		var s: Dictionary = m.step
		var votes: Array = []
		if not m.pending:
			ids.append(s.id)
			match s.kind:
				"count":
					var sum := 0
					for i in n:
						sum += m.correct_count(i)
						votes.append(
							(
								m.correct_count(i)
								if ideal or m.attempts()
								else (m.correct_count(i) + 1) % m.options_for(i)
							)
						)
					check(sum == [10, 7][s.stage], "strip partition")
				"choice":
					votes.resize(n)
					votes.fill(s.answer if ideal or m.attempts() else (s.answer + 1) % s.options.size())
				"leg":
					votes = leg(m, ideal, 30. if n % 2 else 60.)
				"cargo":
					var f = m.day()
					votes.resize(n)
					votes.fill(
						m.legal_loads().find(m.model.recommended(f)) if ideal else m.legal_loads().size() - 1
					)
				"talk", "audit":
					pass
				_:
					check(false, "missing view " + s.id)
		var before: int = m.oil
		var ack: bool = not m.pending.is_empty()
		check(m.commit(votes), "rejected " + s.id)
		check(m.oil >= 0, "negative oil")
		if ack:
			check(before == m.oil, "double charge")
		if n in [1, 5, 10] or m.finished:
			var r = Voyage.restore(JSON.parse_string(JSON.stringify(m.pack())))
			check(r != null, "save corrupt")
			if r:
				check(
					(
						r.report() == m.report()
						and r.pending == m.pending
						and m.model.logbook == r.model.logbook
						and r.cursor == m.cursor
					),
					"replay " + s.id
				)
	check(step < 160 and m.finished, "failed to finish")
	check(not m.commit([]), "played after ending")
	if not short_run:
		var report: Dictionary = m.report()
		check(report.seals.size() == 4, "transfer missing")
		for seal in report.seals:
			check(seal[0] == (n if ideal else 0), "first answer was replaced")
		check(m.model.logbook.size() == (35 if ideal else 34), "fog records")
		if ideal:
			check(report.high > report.low and report.holds == report.fog, "skill tracking")
			check(report.crew_gain > report.rival_gain, "careful play unrewarded")
		if n == 5:
			print("5 seats, sound choices=", ideal, ", steps=", step, ", report ", report)
	else:
		check(m.possible == 30 * n, "challenge length")


func _initialize() -> void:
	for n in range(1, 11):
		for ideal in [false, true]:
			run(n, false, ideal)
			run(n, true, ideal)
	var m := Voyage.new(5)
	check(not m.commit([1]), "missing seats accepted")
	check(not m.commit([0, 0, 0, 0, 2]), "invalid index accepted")
	check(m.commit([0, 1, 0, 1, 1]), "split choice")
	check(m.change_players(7), "join refused")
	check(m.commit([]), "ack after change")
	var r = Voyage.restore(JSON.parse_string(JSON.stringify(m.pack())))
	check(r != null and r.crew == 7 and r.oil == m.oil, "seat change not resumed")
	for bad in [
		null,
		7,
		[],
		{},
		{"v": 2},
		{"v": 3, "first": {}},
		{"v": 3, "first": 6, "seed": 1, "run": false, "events": [[1, 6, [42]]]}
	]:
		check(Voyage.restore(bad) == null, "corrupt checkpoint accepted")
	print("Voyage and channel: %d checks, %d failures" % [checks, fails])
	quit(int(fails > 0))
