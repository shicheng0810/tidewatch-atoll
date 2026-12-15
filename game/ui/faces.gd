extends "res://ui/helm.gd"

var voice_energy := .0
var blink := false
var listening := false


func expression(a) -> void:
	voice_energy = 0.
	blink = false
	listening = false
	if a.sea.reduced or a.panel:
		return
	var bridge = a.radio.bridge
	if bridge and a.mixer.streamed_voice:
		voice_energy = clampf(float(bridge.vocal), 0., 1.)
	else:
		voice_energy = a.mixer.voice_level()
	if (
		not a.radio.helm.enabled
		and not a.radio.mentor.campaign(a)
		and a.field != a.radio
		and not a.radio.invitation
	):
		return
	var time: float = a.sea.motion_time
	blink = fmod(time + sin(time * .87) * .38, 4.8) > 4.64
	listening = bridge != null and a.radio.helm.enabled and int(bridge.light) == 1


## Character emblems and forecast graphics. Shapes are redrawn at display
## resolution so the same portraits work on a laptop and on a projector.
func face(who: String, x: float, y: float, diameter := 114., happy := true) -> void:
	local(x, y, diameter / 128.)
	dot(0, 4, 65, Color("07273b60"))
	dot(0, 0, 63, NAVY)
	dot(0, 0, 58, Color("3e8293") if who == "marrow" else Color("09566e"))
	loop(0, 0, 55, Color("b3ece0"), 2)
	match who:
		"gloss":
			star(0, 0, 55, HONEY, .83, 12)
			dot(0, 0, 43, ORANGE)
			dot(0, 0, 38, CREAM)
			for i in 9:
				var u := Vector2.UP.rotated((i - 4) * .32)
				draw_line(u * 27, u * 34, CHERRY, 3.2, true)
			line(0, -3, 25, -20, CHERRY, 5.7)
			dot(0, -3, 6, INK)
			for s in [-1, 1]:
				dot(16 * s, 11, 4.7, NAVY)
				line(9 * s, 5, 23 * s, .0, NAVY, 4.)
			if happy:
				arc(0, 14, 12, .4, PI - .4, NAVY, 4.3)
			else:
				line(-10, 25, 10, 25, NAVY, 4)
		"marrow":
			panel(Rect2(-31, 12, 62, 40), Color("bf6b34"), 18, NAVY, 3)
			dot(0, 4, 35, NAVY)
			dot(0, 4, 32, Color("eb9d63"))
			for s in [-1, 1]:
				dot(27 * s, 12, 8, Color("c7724b"))
				dot(26 * s, 17, 11, PAPER)
				dot(18 * s, 23, 13, PAPER)
				dot(10 * s, 29, 12, PAPER)
				dot(13 * s, -1, 4.5, NAVY)
				line(9 * s, -8, 19 * s, -9, CREAM, 4)
			dot(0, 35, 11, PAPER)
			dot(0, 22, 14, IVORY)
			arc(0, 12, 8, .46, PI - .46, NAVY, 3.)
			dot(-6, 10, 7, IVORY)
			dot(6, 10, 7, IVORY)
			dot(0, 6, 6, Color("d46c48"))
			panel(Rect2(-33, -42, 66, 30), HONEY, 13, NAVY, 3.)
			panel(Rect2(-47, -26, 94, 14), GOLD, 6, NAVY, 3.)
			line(-21, -31, 20, -31, ORANGE, 4.)
			panel(Rect2(16, 26, 25, 21), TEAL, 2, NAVY, 2.)
			line(19, 31, 38, 31, CREAM, 2.)
		_:
			loop(0, -38, 11, NAVY, 7.)
			loop(0, -38, 11, HONEY, 3.6)
			if voice_energy > .05 or listening:
				var hue := MINT if listening else GOLD
				dot(0, -40, 16. + 7. * voice_energy, Color(hue, .15))
				dot(0, -40, 5. + 3. * voice_energy, hue)
			panel(Rect2(-37, -24, 74, 65), NAVY, 13.)
			panel(Rect2(-31, -20, 62, 54), MINT if happy else Color("a0ccf9"), 9.)
			panel(Rect2(-29, -19, 58, 12), Color("c6fff1"), 6.)
			poly([-43, -17, -28, -35, 28, -35, 43, -17], HONEY, NAVY, 4.)
			panel(Rect2(-43, -20, 86, 10), GOLD, 3., NAVY, 2.5)
			panel(Rect2(-37, 26, 74, 10), HONEY, 4., NAVY, 3.)
			for s in [-1, 1]:
				dot(40 * s, 11, 9, NAVY)
				dot(40 * s, 11, 6, HONEY)
				if blink:
					line(15 * s - 4, 5, 15 * s + 4, 5, NAVY, 3.5)
				else:
					panel(Rect2(15 * s - 4, -2, 9, 14), NAVY, 4.)
					dot(15 * s, .0, 1.5, IVORY)
			if voice_energy > .10:
				var width := 13. - 4. * voice_energy
				var height := 3. + 10. * voice_energy
				panel(Rect2(-width * .5, 14. - height * .5, width, height), NAVY, minf(width, height) * .46)
				if voice_energy > .6:
					line(-1.5, 17, 1.5, 17, Color("ff9e84"), 1.6)
			elif happy:
				arc(0, 8, 7, .43, PI - .43, NAVY, 3.4)
			else:
				dot(0, 16, 4, NAVY)
	origin()


func weather_pair(f: Dictionary, x: float, y: float, dark_ink := false) -> void:
	var col := INK if dark_ink else CREAM
	var c := TEAL if dark_ink else MINT
	icon(f.wind, x + 21, y, 43, c)
	label(f.wind.capitalize() + " wind", x + 55, y, 26, col, heavy, 157, LEFT)
	icon(f.sky, x + 261, y, 47, ORANGE if dark_ink and f.sky == "bright" else (GOLD if f.sky == "bright" else col))
	label(f.sky.capitalize() + " sky", x + 295, y, 26, col, heavy, 164, LEFT)


func odds(x: float, y: float, width: float, f: Dictionary, h := 42.) -> void:
	var n: int = f.of
	if n > 20:
		panel(Rect2(x, y, width, h), HONEY, 10)
		if f.storms:
			panel(Rect2(x, y, maxf(4., width * f.storms / n), h), Color("6358be"), 10)
		return
	for i in n:
		var pitch := width / n
		var wet: bool = i < f.storms
		var r := Rect2(x + i * pitch, y, pitch - 4, h)
		var c := Color("6358be") if wet else HONEY
		panel(r, c, 8)
		var size := minf(h * .81, pitch - 11)
		if size >= 14:
			icon("storm" if wet else "sun", r.get_center().x, r.get_center().y, size, IVORY if wet else NAVY)


func portrait_tag(who: String, x: float, y: float, happy := true) -> void:
	var name_tag: String = "GLOSS" if who == "gloss" else who.capitalize()
	panel(Rect2(x + 25, y - 29, 186, 58), INK, 22, NAVY, 4)
	label(name_tag, x + 126, y, 32, CREAM, DISPLAY, 152)
	face(who, x, y, 111., happy)


func chip(
	i: int, x: float, y: float, cap: String, value: String, active: bool, pulse: float = 0., width := 132.
) -> void:
	var shade: Color = SEATS[i]
	var tile := Rect2(x - width * .5, y - 42., width, 84.)
	if active:
		panel(tile.grow(3.), shade, 20.)
	panel(tile, NAVY if not active else shade, 18, NAVY, 4)
	var fg := NAVY if active else IVORY
	dot(x - width * .5 + 21, y - 20, 16, NAVY if active else shade)
	label(str(i + 1), x - width * .5 + 21, y - 20, 22, shade if active else NAVY)
	label(cap, x + 10, y - 20, 23, fg, heavy, width - 46)
	if value == "!ready":
		icon("check", x, y + 15., 34, fg)
	elif value:
		label(value, x, y + 14., 28, fg, DISPLAY, width - 12)
	else:
		line(x - 10, y + 14, x + 10, y + 14, SLATE, 4.)
	if pulse > .01 and not reduced:
		panel(tile.grow(6. * pulse), Color.TRANSPARENT, 22, Color(1, 1, .7, pulse), 3.)
