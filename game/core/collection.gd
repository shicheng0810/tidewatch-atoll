extends RefCounted
## Local boat designs. Progress is shared by this device and never depends on
## oil, accuracy, speed, a personal account or a network service.
const FIRST := 3
const SURVEY := 2
const RUN := 3
const VOYAGE := 4
const LAB := 5
const TITLES := ["Tidewatch", "Sunfish", "Frostfin", "Thunderwing", "Lamplighter", "Stargazer"]
const NOTES := [
	"Pixel’s first boat, with sea-green paint and a brass rail.",
	"A little coral fish rides the bow wave.",
	"Collect four days and test Pixel in Free sail.",
	"Finish all three legs of a Storm run.",
	"Bring the light home in a solo or crew voyage.",
	"Finish a 60-day test in the cargo lab after a voyage."
]
const DETAILS := [
	"A green hull and a brass rail. Just as Marrow built it.",
	"A little coral fish rides the bow wave.",
	"An ice crystal from the coldest corner of the Sound.",
	"Golden wings to chase the storm clouds home.",
	"A miniature lighthouse to guide the way at night.",
	"A brass star compass for exploring uncharted water."
]
const SWATCHES := [
	[Color("14989d"), Color("ef4b33"), Color("ffc34c")],
	[Color("f35d43"), Color("1767a8"), Color("ffcd4d")],
	[Color("65dcff"), Color("384fa8"), Color("c9fbff")],
	[Color("7d48c8"), Color("e35088"), Color("ffca3c")],
	[Color("ff9826"), Color("983448"), Color("ffe998")],
	[Color("163565"), Color("52d5bc"), Color("ffcd62")]
]


static func mask() -> int:
	return (1 << TITLES.size()) - 1


static func owns(settings: Dictionary, id: int) -> bool:
	return id >= 0 and id < TITLES.size() and (settings.medals & (1 << id)) != 0


static func add(settings: Dictionary, id: int) -> bool:
	if id < 0 or id >= TITLES.size() or owns(settings, id):
		return false
	settings.medals |= 1 << id
	return true


static func normalize(settings: Dictionary) -> void:
	settings.medals = (settings.medals & mask()) | FIRST
	if not owns(settings, settings.paint):
		settings.paint = 0
