extends "res://../tests/playthrough.gd"
## Simulated USB HID key chords and four independent local classes. The same
## tests run against screen-space controls as the full voyage test.
const Saves := preload("res://app/saves.gd")
var original := {}


func open_game() -> void:
	a = load("res://scenes/main.tscn").instantiate()
	a.testing = true
	a.test_slot = run_root
	root.add_child(a)
	u = a.hud
	u.testing = true
	for node in [a, u, a.sea]:
		node.set_process(false)
	await draw_view()


func hold(k: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = down
	root.push_input(ev, true)


func act(id: String) -> void:
	click(id)
	await draw_view(.53)


func assign(size: int) -> void:
	check(a.screen == "pair", "lobby missing")
	for code in Seats.DEFAULT_KEYS.slice(0, size):
		key(code)
	await draw_view(.51)
	if size == 10:
		await snap("gather", true)
		await act("chord")
		for code in Seats.DEFAULT_KEYS:
			hold(code, true)
		await draw_view(2.5)
		check(a.panel == "chord" and a.seats.peak_held == 10, "lost a button or escaped the test")
		check(a.seats.held_count() == 10, "not all buttons reported")
		await snap("together", true)
		for code in Seats.DEFAULT_KEYS:
			hold(code, false)
		await draw_view(.46)
		check(a.seats.held_count() == 0 and a.seats.peak_held == 10, "release lost peak")
		await snap("released", true)
		key(KEY_ENTER)
		await draw_view(.78)
		check(not a.panel and not a.seats.pairing_phase, "hold started real pairing")
	await act("pair")
	for k in Seats.DEFAULT_KEYS.slice(0, size):
		key(k)
	await draw_view(1.2)
	check(a.screen == "play" and a.seats.devices.size() == size, "pairing failed")


func test_classes() -> void:
	for idx in 4:
		await act("crew")
		if idx == 1:
			await snap("first-slot", true)
			await act("crews")
			await snap("more-crews", true)
		if idx > 0:
			check(a.panel == "crews", "no shelf after initial save")
			await act("berth" + str(idx + 1))
		if not check(a.slot == Saves.CREWS[idx], "selected wrong save"):
			return
		var size: int = [10, 5, 2, 7][idx]
		await assign(size)
		if errors:
			return
		for k in Seats.DEFAULT_KEYS.slice(0, size):
			key(k)
		await draw_view(2.5)
		check(a.voyage.pending.seats == size, "result in wrong save")
		check(a.saves.game(a.slot).pack() == a.voyage.pack(), "disk disagrees")
		original[a.slot] = a.voyage.pack()
		await act("pause")
		await act("leave")
		await act("home")
		for other in original:
			check(a.saves.game(other).pack() == original[other], "contaminated " + other)
	# Recreate the application from disk to verify the shelf is not a RAM cache.
	a.mixer.shutdown()
	a.queue_free()
	await process_frame
	await process_frame
	await open_game()
	await act("crew")
	await snap("four-crews", true)
	for idx in 4:
		await act("berth" + str(idx + 1))
		check(a.panel == "slot" and a.slots[a.slot].pack() == original[a.slot], "read wrong save")
		await act("new")
		if idx == 0:
			await snap("new-cancel", true)
		key(KEY_ENTER)
		await draw_view(.6)
		check(a.panel == "slot", "destructive confirm as default focus")
		await act("crews")
	await act("berth2")
	await act("new")
	await act("fresh")
	key(KEY_ESCAPE)
	await draw_view(.7)
	check(a.screen == "title", "cancel from pairing")
	await act("crew")
	await act("berth4")
	await act("continue")
	await assign(4)
	check(a.voyage.crew == 4 and a.voyage.pending.seats == 7, "could not resume with different group size")
	check(a.voyage.pending == Voyage.restore(original.crew4).pending, "prior answers changed")
	for key_id in ["crew", "crew2", "crew3"]:
		check(a.saves.game(key_id).pack() == original[key_id], "changed another class")
	check(not a.saves.game("solo"), "wrote a solo slot")
	check(not a.saves.save_game("settings", a.voyage), "wrote to a settings slot")


func start() -> void:
	path = ProjectSettings.globalize_path("res://../build/lobby")
	DirAccess.make_dir_recursive_absolute(path)
	run_root = path.path_join("profile-" + str(Time.get_ticks_usec()))
	screenshot = "selected"
	await open_game()
	await test_classes()
	print("PASS: " if not errors else "FAIL: ", checks, " checks, ", errors, " errors during four crew changes")
	await a.shutdown()
