extends RefCounted
const Drawing := preload("res://ui/faces.gd")
const Collection := preload("res://core/collection.gd")


func draw(u: Drawing, a) -> void:
	var picked: int = a.paint_choice
	var unlocked := Collection.owns(a.settings, picked)
	u.box(Rect2(48, 52, 633, 790), u.PAPER, u.NAVY, 38, 6)
	u.panel(Rect2(53, 57, 623, 105), u.NAVY, 30)
	u.draw_rect(Rect2(53, 109, 623, 53), u.NAVY)
	u.icon("anchor", 115, 107, 59, u.GOLD)
	u.label("Boatyard", 173, 106, 51, u.IVORY, u.DISPLAY, 328., u.LEFT)
	u.medallion("back", 617, 108, "close", 29, u.INK, u.CREAM)
	for i in Collection.TITLES.size():
		var r := Rect2(85. + 285. * (i % 2), 197. + 114. * (i / 2), 271., 97.)
		var over := u.target("paint" + str(i), r, i == a.settings.paint)
		var owns := Collection.owns(a.settings, i)
		var selected := i == picked
		var colors: Array = Collection.SWATCHES[i]
		var txt: String = Collection.TITLES[i]
		u.box(r, u.HONEY if selected else (u.CREAM if owns else Color("dbeae7")), u.TEAL if over else u.NAVY, 21, 4)
		var x := r.position.x
		var y := r.position.y
		u.panel(Rect2(x + 20., y + 17., 79, 23), u.NAVY, 9)
		for k in 3:
			u.panel(Rect2(x + 23. + k * 24., y + 20., 23., 17.), colors[k], 4)
		if i == a.settings.paint:
			u.label("On deck", x + 183., y + 28., 24, u.NAVY, u.heavy, 123.)
		elif not owns:
			lock(u, x + 235., y + 27.)
		u.label(txt, x + 135., y + 66., 32, u.NAVY, u.DISPLAY, 245.)
	var detail: String = Collection.DETAILS[picked] if unlocked else Collection.NOTES[picked]
	u.label("Ready to sail" if unlocked else "To unlock this look", 365, 581, 33, u.TEAL)
	u.text(detail, Rect2(100, 608, 527, 92), 29, u.INK, u.heavy, u.MID)
	if unlocked:
		u.button("equip", Rect2(127, 721, 475, 75), "Use this boat", "gold", "check", 36)
	else:
		u.button("yard_done", Rect2(127, 721, 475, 75), "Back to port", "white", "back", 35)
	u.box(Rect2(812, 743, 665, 100), u.NAVY, u.INK, 31, 4)
	u.medallion("spin_left", 880, 792, "back", 35, u.INK, u.CREAM)
	u.medallion("spin_right", 1408, 792, "next", 35, u.INK, u.CREAM)
	var line := "LB  •  Turn the boat  •  RB" if u.controller else "Drag or press Q and E"
	u.label(line, 1144, 793, 31, u.CREAM, u.heavy, 427.)


func lock(u: Drawing, x: float, y: float) -> void:
	u.arc(x, y - 3, 9, PI, TAU, u.SLATE, 4.)
	u.panel(Rect2(x - 13, y - 4, 26, 19), u.SLATE, 5)
	u.dot(x, y + 4, 3.4, u.CREAM)
