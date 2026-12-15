extends SceneTree
## Save damage, input isolation and class transitions. Uses a disposable folder.
const Voyage := preload("res://core/voyage.gd")
const Seats := preload("res://app/stations.gd")
const Saves := preload("res://app/saves.gd")
var checks := 0
var fails := 0
var a
var dir := "res://../build/safety-%s" % str(Time.get_ticks_usec())


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		if fails < 20:
			printerr("FAIL ", why)


func write(path: String, s: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(s)
	f.close()


func saves() -> void:
	var store := Saves.new(dir.path_join("files"))
	var solo := Voyage.new()
	var crew := Voyage.new(4)
	check(store.save_game("solo", solo) and store.save_game("crew", crew), "initial saves")
	check(not store.save_game("crew", solo) and not store.save_game("solo", crew), "wrong slot")
	check(not store.save_game("solo", Voyage.new(1, true)), "run replaced save")
	var path := store.file("solo")
	solo.commit([1])
	check(store.save_game("solo", solo), "advance")
	var before := FileAccess.get_file_as_string(path)
	write(path, "broken")
	check(store.game("solo").events.size() == 0 and store.recovered, "damaged primary")
	check(store.save_game("solo", solo), "write after recovery")
	write(path + ".part", before)
	DirAccess.remove_absolute(path)
	store = Saves.new(dir.path_join("files"))
	check(store.game("solo").pending == solo.pending, "interrupted rename")
	var snapshot := solo.pack()
	solo.commit([])
	check(store.save_game("solo", solo), "write after temporary recovery")
	write(path, "!" + before)
	check(store.game("solo").pack() == snapshot, "last validated copy survived")
	check(store.game("crew").pack() == crew.pack(), "independent slots")
	var bad := {"v": 3, "first": 1, "seed": 1, "run": false, "events": [[0, 1, [88]]]}
	var b := JSON.stringify(bad)
	write(path, b.sha256_text() + "\n" + b)
	check(store.game("solo").pack() == snapshot, "invalid event with valid checksum")
	check(store.save_game("solo", solo), "next checkpoint")
	write(path, "x".repeat(Saves.CAP + 10))
	check(store.game("solo").pack() == snapshot, "oversized primary or clobbered backup")
	for value in [false, "3", {}, [], null, 2.5, INF]:
		var corrupt := snapshot.duplicate(true)
		corrupt.v = value
		check(Voyage.restore(corrupt) == null, "bad version")
		corrupt = snapshot.duplicate(true)
		corrupt.events[0][2][0] = value
		check(Voyage.restore(corrupt) == null, "bad event")
	check(
		store.save_options({"mute": true, "music": 345, "slow": "false", "sound": -12, "high": null}),
		"settings write"
	)
	var o := store.options()
	check(o.mute and o.music == 10 and o.sound == 0 and not o.slow and o.high, "settings defaults and bounds")
	DirAccess.rename_absolute(store.file("settings"), store.file("settings") + ".part")
	check(store.options().mute, "settings interruption")
	# A newer version cannot be silently reset when opening a slot.
	var unsupported := store.file("crew4")
	write(unsupported, "newer bytes")
	check(not store.game("crew4") and store.unreadable.has("crew4"), "lost incompatible slot")
	check(store.save_game("crew4", crew), "replace incompatible slot failed")
	check(
		(
			not store.unreadable.has("crew4")
			and FileAccess.get_file_as_string(unsupported + ".unreadable") == "newer bytes"
		),
		"never preserved original"
	)
	check(
		not store.save_game("settings", crew) and not store.save_game("crew3", solo),
		"write outside correct campaign slot"
	)
	var folder := ProjectSettings.globalize_path(dir).path_join("closed")
	write(folder, "this is a file, not a directory")
	var broken := Saves.new(folder)
	check(not broken.save_game("solo", solo) and not broken.fault.is_empty(), "failed storage warning")


func tiles() -> void:
	var m := Voyage.new()
	for values in [[0], [], [], [0, 0, 0, 1, 0, 1, 1], [], []]:
		check(m.commit(values), "advance to log")
	check(m.step.id == "match", "match puzzle")
	check(not m.commit([2], {"tiles": [0, 0], "hint": true}), "duplicate marks")
	check(not m.commit([1], {"tiles": [30], "hint": false}), "invalid marks")
	check(not m.commit([3], {"tiles": [2], "hint": false}), "spoofed count")
	check(m.commit([10], {"tiles": range(10), "hint": false}), "record first attempt")
	check(m.pending.retry and m.pending.wrong.size() > 0, "ten random tiles passed")
	var snap = Voyage.restore(JSON.parse_string(JSON.stringify(m.pack())))
	check(snap.pending == m.pending, "lost tile feedback")
	check(snap.commit([]) and snap.step.id == "match", "retry goes to correct puzzle")
	var marked := []
	for i in 30:
		if snap.matches(i):
			marked.append(i)
	check(
		snap.commit([10], {"tiles": marked, "hint": true}) and not snap.pending.retry, "correct evidence rejected"
	)
	check(
		snap.results.match.size() == 2 and not snap.results.match[0].hint and snap.results.match[1].hint,
		"hint history"
	)
	check(snap.commit([]) and snap.commit([7]) and not snap.pending.retry, "numeric route unavailable")


func tick(t: float) -> void:
	while t > .0001:
		var dt := minf(.05, t)
		a.hud._process(dt)
		a._process(dt)
		t -= dt


func press(code: int, down := true, echo := false) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	ev.echo = echo
	root.push_input(ev, true)


func tap(code: int) -> void:
	press(code)
	press(code, false)


func joy(index: int, source := 0) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = source
		e.button_index = index
		e.pressed = down
		root.push_input(e, true)


func pairing() -> void:
	a.choose_slot("crew")
	tick(.6)
	a.action("park_mouse")
	tap(KEY_SPACE)
	tap(KEY_A)
	joy(JOY_BUTTON_A, 0)
	joy(JOY_BUTTON_A, 1)
	check(a.seats.devices.size() == 4, "device and pad button identity")
	tick(.3)
	press(KEY_SPACE)
	tick(.55)
	press(KEY_SPACE, false)
	tick(.8)
	check(a.seats.pairing_phase == 0, "short hold confirmed")
	press(KEY_SPACE)
	tick(1.7)
	check(a.seats.pairing_phase == 1, "captain could not confirm")
	press(KEY_SPACE, true, true)
	tick(.6)
	check(not a.seats.confirmed.has(true), "held button crossed phase")
	press(KEY_SPACE, false)
	tap(KEY_A)
	tap(KEY_SPACE)
	joy(JOY_BUTTON_A, 1)
	tick(1.)
	check(a.screen == "pair", "started with missing seat")
	joy(JOY_BUTTON_A)
	tick(1.12)
	check(a.screen == "play" and a.voyage.crew == 4, "paired crew launch")
	check(a.pointer_parked, "local class guard")
	a.hud.targets = {"pause": Rect2(0, 0, 100, 100)}
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = Vector2(20, 20)
		root.push_input(ev, true)
	check(not a.panel, "mouse active in button-only mode")
	press(KEY_SPACE)
	tick(.5)
	for i in 6:
		press(KEY_SPACE, true, true)
		tick(.2)
	check(a.seats.values[0] == 0, "auto repeat")
	tap(KEY_A)
	tap(KEY_A)
	check(a.seats.values[1] == 0, "switch bounce")
	joy(JOY_BUTTON_A)
	joy(JOY_BUTTON_A, 1)
	tick(4.)
	check(a.seats.all_chosen and not a.voyage.pending, "held vote locked in")
	press(KEY_SPACE, false)
	tick(1.)
	tap(KEY_A)
	tick(1.4)
	check(not a.voyage.pending, "old timeout after changed vote")
	tick(.67)
	check(a.voyage.pending.values == [0, 1, 0, 0], "final crew vote")
	tick(.59)
	tap(KEY_ESCAPE)
	tick(.38)
	check(a.panel == "pause" and not a.pointer_parked, "pause and release")
	a.hud.primed = "resume"
	a.hud.targets = {"resume": Rect2(0, 0, 100, 100)}
	tap(KEY_SPACE)
	joy(JOY_BUTTON_A)
	tap(KEY_A)
	tick(3.)
	check(a.panel == "pause" and not a.seats.all_chosen, "crew press leaked through pause")
	a.action("repair")
	tick(.7)
	tap(KEY_SPACE)
	tap(KEY_B)
	tick(.12)
	tap(KEY_ESCAPE)
	tick(.46)
	check(a.panel == "pause" and a.seats.devices.size() == 4, "pair again cancel")
	a.action("repair")
	tick(.52)
	tap(KEY_SPACE)
	tap(KEY_D)
	tap(KEY_ENTER)
	tick(.45)
	tap(KEY_SPACE)
	tap(KEY_D)
	tick(1.1)
	check(
		a.voyage.crew == 2 and a.voyage.pending.seats == 4 and a.screen == "play", "prior result changed on re-pair"
	)
	tap(KEY_SPACE)
	tap(KEY_D)
	tick(.98)
	check(a.voyage.step.id == "mission", "advance dialogue")
	a._controller_change(0, false)
	check(a.panel == "pause" and a.seats.held.is_empty(), "controller disconnect")
	tick(.5)
	a.back()
	tick(.5)
	a.testing = false
	a._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	a.testing = true
	check(a.panel == "pause", "window focus")
	a.to_title()
	tick(.45)
	a.choose_slot("crew")
	check(a.panel == "slot" and not a.pointer_parked and not a.park_mouse, "lost resume or kept mouse parked")
	tick(.5)
	a.action("new")
	tick(.7)
	a.back()
	check(a.panel == "slot" and a.saves.game("crew").step.id == "mission", "new cancelled erased voyage")
	a.to_title()
	tick(.43)
	a.settings.manual_confirm = true
	a.slot = "crew"
	a.begin_pair("fresh")
	tick(.35)
	tap(KEY_Q)
	tap(KEY_P)
	tap(KEY_ENTER)
	tick(.45)
	tap(KEY_Q)
	tap(KEY_P)
	tick(1.1)
	tap(KEY_ENTER)
	tap(KEY_SPACE)
	check(a.seats.values == [-1, -1] and not a.panel, "unassigned controls")
	tap(KEY_Q)
	tap(KEY_P)
	tick(100.)
	check(not a.voyage.pending and a.seats.all_chosen, "manual mode timeout")
	tap(KEY_ENTER)
	check(a.voyage.pending.seats == 2, "manual commit")


func disk_errors() -> void:
	a.to_title()
	tick(.5)
	var path: String = a.saves.file("solo")
	write(path, "newer save")
	check(not a.saves.game("solo"), "unsupported fixture was loaded")
	a.choose_slot("solo")
	check(
		a.panel == "new" and FileAccess.get_file_as_string(path) == "newer save", "overwrote damaged slot on open"
	)
	tick(.5)
	a.action("back")
	check(
		a.screen == "title" and not a.panel and FileAccess.get_file_as_string(path) == "newer save",
		"overwrote damaged save on cancel"
	)
	a.choose_slot("solo")
	tick(.5)
	a.action("fresh")
	tick(.5)
	check(
		a.screen == "play" and FileAccess.get_file_as_string(path + ".unreadable") == "newer save",
		"replacement did not preserve backup"
	)
	var expected: String = a.saves.base
	var unavailable := expected.path_join("not-a-folder")
	write(unavailable, "closed")
	a.saves.base = unavailable
	a.select(0, 1)
	a.advance()
	tick(.6)
	check(a.error_state != "" and a.not_written.has("solo"), "write failure not signalled")
	a._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(a.panel == "quit", "lost progress when closing during an error")
	tick(.6)
	a.back()
	a.saves.base = expected
	tick(.55)
	a.open("pause")
	tick(.55)
	a.action("retry_save")
	check(a.not_written.is_empty() and not a.error_state, "retry after restoring storage")
	check(a.saves.game("solo").pack() == a.voyage.pack(), "retry saved an old checkpoint")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	saves()
	tiles()
	a = load("res://scenes/main.tscn").instantiate()
	a.testing = true
	a.test_slot = dir.path_join("interaction")
	root.add_child(a)
	a.set_process(false)
	a.hud.set_process(false)
	pairing()
	disk_errors()
	print("Safety: %d checks, %d failures" % [checks, fails])
	a.mixer.shutdown()
	await create_timer(.55).timeout
	quit(int(fails > 0))
