extends RefCounted
## Platform event translation. Reserved menu keys never become seat input.
const Seats := preload("res://app/stations.gd")
var axis_lock := {}
var dragged := false


func reset() -> void:
	axis_lock.clear()
	dragged = false


func handle(a, event: InputEvent) -> void:
	if a.pointer_parked and (event is InputEventMouse or event is InputEventScreenTouch):
		return
	if event is InputEventMouseMotion:
		_move_pointer(a, event)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			mouse(a, event.position, event.pressed)
	elif event is InputEventScreenTouch:
		if (
			event.index == 0
			and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)
		):
			mouse(a, event.position, event.pressed)
	elif event is InputEventJoypadMotion:
		_stick(a, event)
	elif event is InputEventKey or event is InputEventJoypadButton:
		_button(a, event)


func _move_pointer(a, event: InputEventMouseMotion) -> void:
	# A focus or resize event can report a zero delta.
	if a.hud.controller and event.relative.length_squared() < 1.:
		return
	if a.screen == "yard" and dragged:
		a.sea.yard_rotation += event.relative.x * .009
		return
	a.hud.point(event.position)
	if dragged and a.screen == "race" and not a.panel and a.channel.manual():
		_lane(a, event.position)


func _stick(a, event: InputEventJoypadMotion) -> void:
	if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		return
	if absf(event.axis_value) > .66 and not a.in_crew():
		a.hud.use_controller(true)
	if not a.panel and a.radio.helm.enabled:
		return
	if not a.panel and a.screen == "survey" and a.field.axis(a, event):
		return
	var key := Vector2i(event.device, event.axis)
	if absf(event.axis_value) < .39:
		axis_lock[key] = false
	if absf(event.axis_value) > .66 and not axis_lock.get(key, false):
		axis_lock[key] = true
		navigate(a, (Vector2.RIGHT if event.axis == JOY_AXIS_LEFT_X else Vector2.DOWN) * signf(event.axis_value))


func _button(a, event: InputEvent) -> void:
	if (
		event is InputEventKey
		and event.is_pressed()
		and (event.meta_pressed or event.ctrl_pressed or event.alt_pressed)
	):
		return
	if not a.seats.consume(event):
		return
	var code := Seats.source(event)
	var pad := event is InputEventJoypadButton
	var joy: int = event.button_index if pad else -1
	if not a.in_crew() or a.screen == "title":
		a.hud.use_controller(pad)
	if code in [KEY_ESCAPE, KEY_F24] or joy in [JOY_BUTTON_START, JOY_BUTTON_BACK]:
		a.back()
		return
	if code == KEY_F11:
		a.option("fullscreen")
		return
	if not a.panel and a.radio.helm.enabled:
		if code == KEY_F2 and not a.radio.helm.on_hold:
			a.open("radio_tools")
		return
	if code == KEY_F2 and not a.panel and a.radio.mentor.campaign(a):
		a.open("teach")
		return
	play_button(a, code, joy)


func play_button(a, code: int, joy: int) -> void:
	if a.panel == "chord" and code in a.seats.devices:
		a.seats.peak_held = maxi(a.seats.peak_held, a.seats.held_count())
		return
	if a.hud.block > 0:
		return
	# Assigned student buttons cannot select an item in the staff menus.
	if a.in_crew() and (a.panel or a.screen == "finish") and code in a.seats.devices:
		return
	var accept := code in [KEY_ENTER, KEY_KP_ENTER]
	if not a.panel and _activity(a, code, joy, accept):
		return
	_menu(a, code, joy, accept)


func _activity(a, code: int, joy: int, accept: bool) -> bool:
	match a.screen:
		"yard":
			return _paint(a, code, joy, accept)
		"lab":
			return a.laboratory.key(a, code, accept)
		"survey":
			return a.field.key(a, code, joy, accept)
		"pair":
			return _joining(a, code, accept)
		"play", "race":
			if a.in_crew():
				var seat: int = a.seats.devices.find(code)
				if seat >= 0:
					a.tap_seat(seat)
				elif a.screen == "play" and accept and a.seats.all_chosen:
					a.advance()
				return true
			if a.screen == "play":
				return _at_port(a, code, joy, accept)
			_at_sea(a, code, joy)
			return true
	return false


func _joining(a, code: int, accept: bool) -> bool:
	if code == KEY_BACKSPACE and a.seats.devices:
		a.action("undo")
	elif accept:
		if a.seats.pairing_phase == 0:
			a.action("pair")
	elif Seats.usable(code):
		a.bind_key(code)
	else:
		return false
	return true


func _paint(a, code: int, joy: int, accept: bool) -> bool:
	if joy in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] or code in [KEY_Q, KEY_E]:
		a.action("spin_left" if joy == JOY_BUTTON_LEFT_SHOULDER or code == KEY_Q else "spin_right")
	elif accept and not a.hud.nav:
		a.apply_paint()
	elif code >= KEY_1 and code <= KEY_6:
		a.hud.nav = false
		a.choose_paint(code - KEY_1)
	else:
		return false
	return true


func _at_port(a, code: int, joy: int, accept: bool) -> bool:
	if code == KEY_SPACE:
		a.hud.nav = false
		a.tap_seat(0)
		return true
	if not a.requires_vote():
		return false
	if joy == JOY_BUTTON_RIGHT_SHOULDER or (accept and not a.hud.nav):
		a.advance()
		return true
	if a.voyage.step.kind == "count":
		if joy in [JOY_BUTTON_X, JOY_BUTTON_Y]:
			a.action("count_more" if joy == JOY_BUTTON_X else "count_less")
			return true
		if code in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD]:
			a.hud.nav = false
			a.action("count_more")
			return true
		if code in [KEY_MINUS, KEY_KP_SUBTRACT] or (code == KEY_BACKSPACE and not a.hud.nav):
			a.hud.nav = false
			a.action("count_less")
			return true
	elif code >= KEY_1 and code <= KEY_4:
		a.select(0, code - KEY_1)
		return true
	return false


func _at_sea(a, code: int, joy: int) -> void:
	if code in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] or joy == JOY_BUTTON_A:
		a.tap_seat(0)
	elif code in [KEY_UP, KEY_W, KEY_LEFT, KEY_A] or joy in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT]:
		a.action("up")
	elif code in [KEY_DOWN, KEY_S, KEY_RIGHT, KEY_D] or joy in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]:
		a.action("down")
	elif joy == JOY_BUTTON_B:
		a.open("pause")


func _menu(a, code: int, joy: int, accept: bool) -> void:
	if joy == JOY_BUTTON_B or code == KEY_BACKSPACE:
		a.back()
	elif accept or code == KEY_SPACE or joy == JOY_BUTTON_A:
		a.hud.confirm()
	elif code in [KEY_UP, KEY_W] or joy == JOY_BUTTON_DPAD_UP:
		navigate(a, Vector2.UP)
	elif code in [KEY_DOWN, KEY_S, KEY_TAB] or joy == JOY_BUTTON_DPAD_DOWN:
		navigate(a, Vector2.DOWN)
	elif code in [KEY_LEFT, KEY_A] or joy == JOY_BUTTON_DPAD_LEFT:
		navigate(a, Vector2.LEFT)
	elif code in [KEY_RIGHT, KEY_D] or joy == JOY_BUTTON_DPAD_RIGHT:
		navigate(a, Vector2.RIGHT)


func navigate(a, direction: Vector2) -> void:
	if not a.panel and a.screen in ["race", "play", "lab"] and a.in_crew():
		return
	if not a.panel and a.screen == "race":
		if a.channel.manual():
			a.channel.steer(a.channel.selected + int(direction.x + direction.y))
		return
	a.hud.move(direction)


func mouse(a, pos: Vector2, down: bool) -> void:
	if not down:
		dragged = false
		a.hud.lift(pos)
		return
	a.hud.point(pos, true)
	if a.radio.helm.enabled or not a.hud.at(pos).is_empty() or a.hud.block > 0 or a.panel:
		return
	if a.screen == "yard" and pos.x > 698.:
		dragged = true
	elif a.screen == "race" and a.voyage.crew == 1:
		if a.channel.manual():
			dragged = true
			_lane(a, pos)
		else:
			a.tap_seat(0)
	elif a.screen == "play" and a.voyage.crew > 1:
		a.tip("Use your own crew button.", 1.8)


func _lane(a, pos: Vector2) -> void:
	# Project the visible lane centres into canvas coordinates, including
	# letterboxing, so mouse/touch steering matches the water at any aspect.
	var camera: Camera3D = a.sea.camera
	var p := Vector3(-4.21, 0, 0)
	var middle := camera.unproject_position(p).y
	var upper := camera.unproject_position(p + Vector3.FORWARD * a.channel.LANES).y
	var lower := camera.unproject_position(p + Vector3.BACK * a.channel.LANES).y
	a.channel.steer(0 if pos.y < (middle + upper) * .5 else (2 if pos.y > (middle + lower) * .5 else 1))
