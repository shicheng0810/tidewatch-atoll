extends Node
## Local-only music, keyed chimes and sea ambience. Settings never touch system volume.
const LOOPS := ["sailing_home", "fog_front", "surf", "rain"]
const ONESHOTS := [
	"tick",
	"pick",
	"pip",
	"coin",
	"right",
	"oops",
	"depart",
	"open",
	"home",
	"flag",
	"gloss",
	"pixel",
	"marrow",
	"splash",
	"thunder"
]
# Whole semitones above the A4 = 432 Hz masters. Only transpose pitched cues.
const STEPS := [0, 2, 4, 5, 7, 9, 11, 12, 14, 16]
var tracks: Array[AudioStreamPlayer] = []
var shots: Array[AudioStreamPlayer] = []
var sounds: Dictionary = {}
var next := 0
var target_intensity := 0.
var intensity := 0.
var music := .5
var effects := .5
var quiet := false
var wet := 0.
var boost := 0.
var last_tick := -1.
var live := 0.
var theme := 0
var fade := 1.
var speech: AudioStreamPlayer
var queue: Array[String] = []
var playing_cue := ""
var duck := 1.
var streamed_voice := false
var slow_repeat := false
var envelopes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/voice_motion.json"))


func voice_level() -> float:
	# Playback time keeps pauses, repeats and interruptions in phase. This only
	# describes the teacher's output, never the pupil's microphone.
	if not effects or not speech.playing or playing_cue.is_empty():
		return 0.
	var key := ("slow/" if slow_repeat else "") + playing_cue
	return syllable(envelopes.get(key, ""), speech.get_playback_position())


static func syllable(curve: String, seconds: float) -> float:
	var frame := maxf(0., seconds * 25.)
	var left := floori(frame)
	if left >= curve.length():
		return .0
	var v := curve.unicode_at(left) - 48
	var w := curve.unicode_at(left + 1) - 48 if left + 1 < curve.length() else 0
	return clampf(lerpf(float(v), float(w), frame - left) / 9., 0., 1.)


func player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p


func _ready() -> void:
	speech = player()
	# The Web sample driver keeps a decoded copy for each newly loaded cue.
	# Stream the changing narration. Keep the fixed music and effects sampled.
	if OS.has_feature("web"):
		speech.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	speech.finished.connect(next_line)
	for name_key in LOOPS:
		var p := player()
		p.stream = load("res://audio/" + name_key + ".ogg")
		p.stream.loop = true
		p.volume_db = -80.
		tracks.append(p)
		if name_key != "fog_front":
			p.play()
	for id in ONESHOTS:
		sounds[id] = load("res://audio/" + id + ".ogg")
	for i in 14:
		shots.append(player())


func options(settings: Dictionary) -> void:
	music = 0. if settings.mute else settings.music * .1
	effects = 0. if settings.mute else settings.sound * .1
	if speech:
		speech.volume_db = linear_to_db(maxf(.00001, effects))
	if not effects:
		if speech:
			speech.stop()
			queue.clear()
			slow_repeat = false
		for p in shots:
			p.stop()


func speak(line: String, slower := false) -> void:
	speech.stop()
	queue.clear()
	# Use the separately narrated take. Preserve pronunciation, pitch and
	# mouth timing, including the follow-up question after a definition.
	slow_repeat = slower and effects > 0. and not line.is_empty()
	queue_line(line)


func queue_line(line: String) -> void:
	if effects and line and line.is_valid_identifier() and queue.size() < 4:
		queue.append(line)
		if not speech.playing:
			next_line()


func next_line() -> void:
	if not effects or queue.is_empty():
		slow_repeat = false
		return
	var line: String = queue.pop_front()
	if not line:
		return
	var folder := "slow" if slow_repeat else "radio"
	var path := "res://audio/" + folder + "/" + line + ".ogg"
	if ResourceLoader.exists(path):
		playing_cue = line
		speech.stream = load(path)
		speech.play()


func play(id: String, volume := 1., pitch := 1.) -> void:
	if not effects or not sounds.has(id):
		return
	if id == "tick":
		if live - last_tick < .083:
			return
		last_tick = live
	var p := shots[next]
	next = (next + 1) % shots.size()
	p.stream = sounds[id]
	p.volume_db = linear_to_db(.53 * volume * effects)
	p.pitch_scale = pitch
	p.play()
	if id in ["home", "right", "oops", "depart"]:
		boost = .54


static func transpose(steps: int) -> float:
	return pow(2., float(steps) / 12.)


func station(index: int, yes := true) -> void:
	play("pip" if yes else "flag", .47, transpose(STEPS[index]))


func _process(dt: float) -> void:
	live += dt
	boost = maxf(0., boost - dt)
	if tracks.size() != 4:
		return
	if target_intensity > 0 and not tracks[1].playing:
		tracks[1].play()
	if target_intensity == 0 and not tracks[0].playing:
		tracks[0].play()
	intensity = move_toward(intensity, target_intensity, dt * .56)
	if intensity >= 1. and tracks[0].playing:
		tracks[0].stop()
	if intensity <= 0. and tracks[1].playing:
		tracks[1].stop()
	fade = move_toward(fade, .37 if quiet else 1., dt * 3.)
	duck = move_toward(duck, .27 if speech.playing or streamed_voice else 1., dt * 4.)
	var m := music * (1. - boost) * .46 * fade * duck
	var weights := [m * (1. - intensity), m * intensity, effects * .164 * fade, effects * wet * .205 * fade]
	for i in tracks.size():
		tracks[i].volume_db = linear_to_db(maxf(0.00001, weights[i]))


func shutdown() -> void:
	set_process(false)
	queue.clear()
	for p in tracks + shots + [speech]:
		p.stop()
		p.stream = null
	sounds.clear()
