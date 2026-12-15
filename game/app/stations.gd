extends RefCounted
## Physical keys, arcade USB buttons and individual gamepad buttons all become
## a single press per station. A held button cannot leak into another screen.
const PAD_BASE := 1 << 27
const RESERVED := [
	KEY_ESCAPE,
	KEY_F11,
	KEY_F24,
	KEY_BACKSPACE,
	KEY_ENTER,
	KEY_KP_ENTER,
	KEY_LEFT,
	KEY_RIGHT,
	KEY_UP,
	KEY_DOWN,
	KEY_TAB,
	KEY_META,
	KEY_SHIFT,
	KEY_CTRL,
	KEY_ALT,
	KEY_CAPSLOCK,
	KEY_NUMLOCK,
	KEY_PRINT,
	KEY_PAUSE
]
const DEFAULT_KEYS := [KEY_Q, KEY_Y, KEY_P, KEY_SPACE, KEY_Z, KEY_M, KEY_A, KEY_L, KEY_1, KEY_2]
const LIMIT := 10
const HOLD_SECONDS := 1.25
var devices: Array[int] = []
var confirmed: Array[bool] = []
var values: Array[int] = []
var held: Dictionary = {}
var last: Dictionary = {}
var join_hold := 0.
var join_armed := false
var idle := 0.
var all_chosen := false
var pairing_phase := 0
var time := .0
var settle := 0.
var timeout := 2.
var press_age: Array[float] = []
var peak_held := 0


func held_count() -> int:
	var pressed := 0
	for code in devices:
		pressed += int(held.has(code))
	return pressed


func begin_chord_test() -> void:
	join_hold = .0
	join_armed = false
	peak_held = held_count()


static func source(event: InputEvent) -> int:
	if event is InputEventKey:
		return event.physical_keycode if event.physical_keycode else event.keycode
	if event is InputEventJoypadButton:
		return PAD_BASE + (event.device << 8) + event.button_index
	return 0


static func usable(code: int) -> bool:
	if code >= PAD_BASE:
		return (
			(code & 255)
			not in [
				JOY_BUTTON_START,
				JOY_BUTTON_GUIDE,
				JOY_BUTTON_BACK,
				JOY_BUTTON_DPAD_UP,
				JOY_BUTTON_DPAD_DOWN,
				JOY_BUTTON_DPAD_LEFT,
				JOY_BUTTON_DPAD_RIGHT
			]
		)
	return (
		code not in RESERVED
		and (
			code == KEY_SPACE
			or (code >= KEY_A and code <= KEY_Z)
			or (code >= KEY_0 and code <= KEY_9)
			or (code >= KEY_F1 and code <= KEY_F23)
			or (code >= KEY_KP_0 and code <= KEY_KP_9)
			or (
				code
				in [
					KEY_BRACKETLEFT,
					KEY_BRACKETRIGHT,
					KEY_MINUS,
					KEY_EQUAL,
					KEY_COMMA,
					KEY_PERIOD,
					KEY_SLASH,
					KEY_SEMICOLON,
					KEY_APOSTROPHE,
					KEY_BACKSLASH
				]
			)
		)
	)


static func cap(code: int) -> String:
	if code >= PAD_BASE:
		return "P%d·%d" % [((code - PAD_BASE) >> 8) + 1, (code & 255) + 1]
	if code == KEY_SPACE:
		return "Space"
	return OS.get_keycode_string(code).replace("Kp ", "K").replace("Keypad ", "K")


func reset() -> void:
	devices.clear()
	confirmed.clear()
	pairing_phase = 0
	clear_answers()


func clear_answers() -> void:
	join_hold = 0.
	join_armed = false
	settle = 0.
	all_chosen = false
	idle = 0.
	values.resize(devices.size())
	values.fill(-1)
	press_age.resize(devices.size())
	press_age.fill(2.)


func solo() -> void:
	reset()
	devices.append(KEY_SPACE)
	confirmed.append(true)
	clear_answers()


func pair(code: int) -> String:
	if not usable(code):
		return "reserved"
	var idx := devices.find(code)
	if pairing_phase == 1:
		if idx < 0:
			return "unknown"
		confirmed[idx] = true
		press_age[idx] = 0.
		return "checked"
	if idx >= 0:
		press_age[idx] = 0.
		if idx == 0 and devices.size() >= 2:
			join_armed = true
			return "captain"
		return "existing"
	if devices.size() >= LIMIT:
		return "full"
	devices.append(code)
	confirmed.append(false)
	clear_answers()
	press_age[-1] = 0.
	return "added"


func verify() -> bool:
	if devices.size() < 2:
		return false
	pairing_phase = 1
	confirmed.fill(false)
	clear_answers()
	return true


func roll_back() -> void:
	if pairing_phase == 1:
		pairing_phase = 0
		confirmed.fill(false)
	elif devices:
		devices.pop_back()
		confirmed.pop_back()
	clear_answers()


func consume(event: InputEvent) -> bool:
	var code := source(event)
	if code == 0:
		return false
	if not event.is_pressed():
		held.erase(code)
		return false
	if event.is_echo() or held.has(code):
		return false
	held[code] = true
	if time - last.get(code, -100.) < .058:
		return false
	last[code] = time
	return true


func tap(i: int, options: int) -> void:
	assert(i >= 0 and i < values.size() and options >= 1)
	values[i] = (values[i] + 1) % options
	press_age[i] = 0.
	all_chosen = not values.has(-1)
	settle = 0.
	idle = 0.


func choose(i: int, option: int) -> void:
	values[i] = option
	press_age[i] = 0.
	all_chosen = not values.has(-1)
	settle = 0.
	idle = 0.


func captain_ready(dt: float) -> bool:
	if not join_armed or pairing_phase != 0 or devices.size() < 2 or not held.has(devices[0]):
		join_hold = 0.
		join_armed = false
		return false
	join_hold += minf(dt, .08)
	return join_hold >= HOLD_SECONDS


func release_all() -> void:
	held.clear()
	last.clear()
	join_armed = false
	join_hold = .0
	settle = .0


func tick(dt: float, allow_settle: bool) -> bool:
	time += dt
	for i in press_age.size():
		press_age[i] += dt
	idle += dt
	if not allow_settle:
		return false
	if all_chosen:
		for d in devices:
			if held.has(d):
				settle = 0.
				return false
		settle += dt
		if settle >= timeout:
			settle = 0.
			return true
	return false
