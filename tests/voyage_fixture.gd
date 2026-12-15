extends RefCounted
## Reproducible scenes for the acceptance suite and store capture. Only public
## model commands are used. This file lives outside the shipped project.
const Voyage := preload("res://core/voyage.gd")
const Seats := preload("res://app/stations.gd")


static func every(n: int, value: int) -> Array:
	var a: Array = []
	a.resize(n)
	a.fill(value)
	return a


static func at(id: String, seats := 1, mixed := false, changing := false) -> Voyage:
	var challenge := id.begins_with("dash") or id == "end_run"
	var v := Voyage.new(seats, challenge, 48822 if challenge else 1)
	for turn in 170:
		if not v.pending and v.step.id == id:
			return v
		var values := []
		var s := v.step
		if not v.pending:
			match s.kind:
				"choice":
					values = every(v.crew, s.answer)
				"count":
					for seat in v.crew:
						values.append(v.correct_count(seat))
				"cargo":
					if changing and s.stream == "s3":
						v.change_players(2 + (s.day * 3) % 9)
					var index := v.legal_loads().find(v.model.recommended(v.day()))
					values = every(v.crew, index)
					if mixed and s.stream == "s3":
						for player in v.crew:
							values[player] = (player + s.day) % 3
				"leg":
					values = every(v.crew * s.count, 1)
		if not v.commit(values):
			push_error("Cannot reach " + id + " from " + s.id)
			return null
	push_error("Unknown step " + id)
	return null


static func pair(a, count: int) -> void:
	a.seats.reset()
	if count == 1:
		a.slot = "solo"
		a.seats.solo()
		return
	a.slot = "crew"
	for i in count:
		a.seats.pair(Seats.DEFAULT_KEYS[i])
	a.seats.verify()
	for i in count:
		a.seats.pair(Seats.DEFAULT_KEYS[i])
	a.seats.clear_answers()
