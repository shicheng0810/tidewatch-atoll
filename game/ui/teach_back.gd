extends RefCounted
const Drawing := preload("res://ui/faces.gd")
const LEADS := {
	"twins": "Another day at sea",
	"wind": "The same sky",
	"ice": "Unfamiliar weather",
	"thin": "A very short log",
	"transfer": "The forecast at home"
}
const TAGS := {
	"ask": "Your idea",
	"hint": "Try a clue",
	"example": "An example",
	"shared": "Reason shared",
	"together": "Worked together"
}


func draw(u: Drawing, a) -> void:
	var q = a.radio.explain
	var good: bool = q.complete
	u.draw_rect(Rect2(0, 0, 1600, 900), Color("081d4264"))
	u.box(Rect2(47, 24, 536, 76), u.NAVY, u.INK, 26, 4)
	u.icon("radio", 98, 62, 46, u.MINT)
	u.label("Tell Pixel why", 149, 61, 39, u.IVORY, u.DISPLAY, 399, u.LEFT)
	u.medallion("radio_voice", 1220, 64, "audio" if a.radio.voice else "mute")
	u.medallion("radio_repeat", 1315, 64, "again")
	u.medallion("pause", 1504, 64, "pause")
	u.box(Rect2(128, 135, 1344, 510), u.PAPER, u.NAVY, 41, 6)
	u.panel(Rect2(134, 141, 1332, 174), u.INK, 36)
	u.draw_rect(Rect2(134, 253, 1332, 62), u.INK)
	u.face("pixel", 238, 231, 138., true)
	u.label(LEADS[q.theme], 336, 189, 39, u.GOLD, u.DISPLAY, 655, u.LEFT)
	u.label(TAGS[q.status], 1400, 188, 29, u.MINT, u.heavy, 398, u.RIGHT)
	u.text(a.radio.spoken_caption(), Rect2(336, 222, 1076, 78), 32, u.IVORY, u.heavy)
	match q.theme:
		"twins", "transfer", "thin":
			var parent: bool = q.theme == "transfer"
			var count := 2 if q.theme == "thin" else 10
			var storms := 2 if count == 2 else 8 if parent else 7
			var blank: bool = parent and q.status in ["ask", "hint"]
			var title := "80% chance of rain    /    10 similar days" if parent else "Days in our first log"
			u.label(title, 800, 366, 35, u.INK, u.DISPLAY)
			var pitch := 89.
			for i in count:
				var x := 800. + (i - (count - 1) * .5) * pitch
				if blank:
					u.panel(Rect2(x - 36, 420, 72, 76), Color("dfedf1"), 18, Color("97bbc8"), 3.)
					u.label("?", x, 458, 41, u.SLATE)
					continue
				var focus: bool = q.status != "ask" and i >= storms
				if focus:
					u.panel(Rect2(x - 44, 413, 88, 91), u.MINT, 24)
				var shade := u.HONEY if i >= storms else Color("6359cd")
				u.panel(Rect2(x - 36, 420, 72, 76), shade, 18)
				u.icon("sun" if i >= storms else "storm", x, 457, 55, u.INK if i >= storms else u.IVORY)
			var total := "%d storms      /      %d clear" % [storms, count - storms]
			if parent:
				total = (
					"What might ten days like this look like?"
					if blank
					else "One possible group, with about eight wet days."
				)
			u.label(total, 800, 559, 36, u.NAVY, u.heavy, 1130.)
		"wind":
			var model = a.survey.model
			for i in 2:
				var data: Dictionary = model.forecast(["gusty", "calm"][i], "dark")
				var x := 201. + 619. * i
				u.panel(Rect2(x, 351, 578, 240), Color("d6f0f1"), 23)
				u.weather_pair(data, x + 84., 399., true)
				u.odds(x + 32., 443., 514., data, 50.)
				u.label("%d storms in %d" % [data.storms, data.of], x + 286., 549., 32, u.NAVY, u.heavy)
		"ice":
			u.weather_pair({"wind": "ice", "sky": "dark"}, 593., 374., true)
			u.label("Matching days at the start", 473, 448, 31, u.NAVY, u.heavy, 573.)
			u.label("Added on our first two trips", 1115, 448, 31, u.NAVY, u.heavy, 560.)
			u.label("0", 475, 535, 79, u.SLATE)
			u.icon("next", 800, 499, 59, u.TEAL)
			for i in 2:
				var x := 1066. + i * 100.
				var storm: bool = a.survey.samples[i][2] == "storm"
				u.panel(Rect2(x - 39, 495, 78, 74), u.LILAC if storm else u.HONEY, 20)
				u.icon("storm" if storm else "sun", x, 532, 50, u.NAVY)
	a.hud.radio_deck.ring.draw(u, a)
