extends SceneTree
## Film the real scenes and interface at 60 Hz. All replay and camera cuts
## stay outside the exported game. Slates use a separate, temporary save slot.
const Fixture := preload("res://../tests/voyage_fixture.gd")
const Survey := preload("res://core/survey.gd")
const PRE_ROLL := 75
const LENGTH := 3000
var app
var tiles := []
var checkpoint := ""


func _initialize() -> void:
	record.call_deferred()


func record() -> void:
	app = load("res://scenes/main.tscn").instantiate()
	app.testing = true
	app.test_slot = "res://../build/qa/capture-" + str(Time.get_ticks_usec())
	root.add_child(app)
	app.set_process_input(false)
	# Use one uninterrupted pass of the original score in the edit.
	app.mixer.music = .0
	for frame in range(-PRE_ROLL, LENGTH):
		await process_frame
		cut(frame)
		play(frame)
		var now: String = app.screen
		if app.voyage:
			now += "/" + app.voyage.step.id
			if app.voyage.pending:
				now += "/receipt"
		if app.survey:
			now += "/" + app.survey.phase
		if now != checkpoint:
			print("TAKE ", frame, " ", now)
			checkpoint = now
		# Make capture independent of macOS window occlusion and background drawing.
		expose.call_deferred()
		await RenderingServer.frame_post_draw
	print("END ", LENGTH)
	await app.shutdown()


func expose() -> void:
	# Flush Node3D transforms before an explicit draw, including on a cut.
	for node in app.sea.find_children("*", "Node3D", true, false):
		node.force_update_transform()
	RenderingServer.force_draw(false, 1. / 60.)


func reset(count: int) -> void:
	app.to_title()
	Fixture.pair(app, count)


func voyage(which: String, count := 1) -> void:
	reset(count)
	app.voyage = Fixture.at(which, count)
	app.show_step()
	app.hud.block = .0


func leg(which: String, count := 1) -> void:
	voyage(which, count)
	for i in count:
		app.seats.choose(i, 0)
	app.advance()
	app.begin_time = .0


func cut(frame: int) -> void:
	match frame:
		-PRE_ROLL:
			leg("breakers")
			var sea = app.channel
			while sea.index == 0 or sea.phase < .09:
				sea.steer(sea.waves[sea.index].lane)
				sea.advance(1. / 60.)
		300:
			reset(1)
			for key in range(1, 101):
				var trip := Survey.new(1, key)
				var index := trip.buoys.find(trip.goal)
				if index == 2 and trip.positions[index].y < -3.:
					app.survey = trip
					print("SURVEY seed ", key)
					break
			app.sea.expedition(app.survey)
			app.survey.start_sailing()
			app.field.step(app)
		600:
			voyage("boast")
		900:
			voyage("match")
			for i in 30:
				if app.voyage.matches(i):
					tiles.append(i)
		1125:
			leg("frost_net", 10)
		1350:
			voyage("s3_0", 5)
		1725:
			voyage("audit")
			app.animation = 5.65
		1950:
			app.to_title()
			app.visit_yard()
			app.choose_paint(1)
		2175:
			voyage("g4_1")
			print("FACING ", app.voyage.day())
		2550:
			voyage("finish")
		2775:
			# First launch on a clean profile.
			for slot in app.slots:
				app.slots[slot] = null
			app.discovery = false
			app.to_title()
		_:
			return
	app.sea._process(1.35)
	app._process(.0)
	app.hud.queue_redraw()


func play(frame: int) -> void:
	if app.channel:
		var c = app.channel
		if c.manual():
			if c.phase >= .21:
				c.steer(c.waves[c.index].lane)
			if c.jump_window() and c.phase >= .57 and c.raised_at < 0.:
				app.tap_seat(0)
		elif c.active() and c.waves[c.index].wanted:
			for i in c.crew:
				if c.phase >= .26 + .042 * i and not c.fired[i]:
					app.tap_seat(i)
	if frame >= 921 and frame <= 1065 and (frame - 921) % 16 == 0:
		app.action("tile" + str(tiles[(frame - 921) / 16]))
	match frame:
		338:
			app.field.select(app, 0, app.survey.buoys.find(app.survey.goal))
		383:
			app.field.tap(app, 0)
		691:
			app.select(0, 0)
		764:
			app.advance()
		1373, 1404:
			app.tap_seat(0)
		1384, 1419, 1462:
			app.tap_seat(1)
		1398:
			app.tap_seat(2)
		1412, 1454:
			app.tap_seat(3)
		1431, 1470, 1498:
			app.tap_seat(4)
		2001, 2085, 2128:
			app.action("spin_left")
		2022:
			app.choose_paint(3)
		2105:
			app.choose_paint(4)
		2255:
			app.select(0, app.voyage.options_for(0) - 1)
		2360:
			app.advance()
