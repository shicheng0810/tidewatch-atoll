extends SceneTree

const Forecast := preload("res://core/forecast.gd")
var failed := 0
var checks := 0


func expect(test: bool, details: String) -> void:
	checks += 1
	if not test:
		failed += 1
		printerr(details)


func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../tests/weather.json"))
	var m := Forecast.new()
	for s: String in data.streams:
		for i in data.streams[s].size():
			var f := m.predict_day(s, i)
			var vec := [
				f.wind, f.sky, f.actual, f.call, f.n, f.of, f.storms, int(f.thin), int(f.fog), m.recommended(f)
			]
			var expected: Array = data.streams[s][i].map(func(v): return int(v) if v is float else v)
			expect(vec == expected, str(s, " #", i, " ", vec, " vs ", data.streams[s][i]))
	for fog in 2:
		for hit in 2:
			for stake in 4:
				expect(m.pay(stake, hit == 1, fog == 1) == data.payments[fog][hit][stake], "payout")
	var c := m.check_days()
	expect(c.groups[70] == [28, 40] and c.groups[100] == [6, 10] and c.gloss == 54 and c.pixel == 70, str(c.groups))
	expect(m.logbook.size() == 30, "test set leaked into training")
	for i in 4:
		m.add_day(m.draw("s5log", i))
	var ice := m.forecast("ice", "dark")
	expect(ice.tie and ice.thin and not ice.fog and ice.of == 4, "incorrect update")
	print("Forecast parity and isolation: %s checks, %s failures" % [checks, failed])
	quit(int(failed != 0))
