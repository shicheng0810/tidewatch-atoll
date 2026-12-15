extends RefCounted
## Player-facing text and mission order. No test outcomes belong in this file.
const AREAS := [
	"Beacon Cay",
	"Marrow's Wharf",
	"Trade Wind Strait",
	"Clockwork Reef",
	"Frost Sound",
	"The Fog Front",
	"The Last Light"
]


static func talk(id: String, area: int, who: String, task: String, line: String, go: String) -> Dictionary:
	return {"id": id, "kind": "talk", "area": area, "who": who, "task": task, "line": line, "go": go}


static func choice(
	id: String,
	area: int,
	who: String,
	task: String,
	line: String,
	options: Array,
	answer: int,
	reason: String,
	lock := false
) -> Dictionary:
	return {
		"id": id,
		"kind": "choice",
		"area": area,
		"who": who,
		"task": task,
		"line": line,
		"options": options,
		"answer": answer,
		"reason": reason,
		"lock": lock
	}


static func leg(id: String, area: int, task: String, line: String, count: int, style: String) -> Dictionary:
	return {
		"id": id,
		"kind": "leg",
		"area": area,
		"task": task,
		"line": line,
		"count": count,
		"style": style,
		"go": "Set sail"
	}


static func shipment(stream: String, day: int, area: int, number: int, total: int) -> Dictionary:
	return {
		"id": stream + "_" + str(day),
		"kind": "cargo",
		"area": area,
		"stream": stream,
		"day": day,
		"number": number,
		"total": total
	}


static func voyage() -> Array:
	var route := [
		choice(
			"boast",
			0,
			"gloss",
			"Can we trust GLOSS?",
			"“Clear skies. I’m 100% sure!” Should we leave the oil crates out on deck?",
			["Leave it out", "Cover it"],
			1,
			""
		),
		talk(
			"mission",
			0,
			"pixel",
			"Bring the lighthouse back",
			"The storm put out our light! I’m Pixel, a little AI. Help me learn to predict the weather and bring oil home.",
			"Find the log"
		),
		leg(
			"rescue",
			1,
			"Catch the missing pages",
			"Marrow’s weather log blew out to sea. Catch the golden pages and steer clear of the rocks.",
			7,
			"pages"
		),
		talk(
			"marrow",
			1,
			"marrow",
			"Teach Pixel to forecast",
			"I wrote down the wind, sky and weather for 30 days. Find past days with the same wind and sky as today.",
			"Open the log"
		),
		{"id": "match", "area": 1, "kind": "count", "stage": 0, "task": "How many days match?"},
		{"id": "storms", "area": 1, "kind": "count", "stage": 1, "task": "How many matches had storms?"},
		choice(
			"read",
			1,
			"pixel",
			"Make a forecast",
			"With gusty wind and a dark sky, which weather should I predict?",
			["Storm", "Clear"],
			0,
			"I use the more common result. There were 7 storms and 3 clear days with this wind and sky.",
			true
		),
		leg(
			"signal",
			2,
			"Send a storm signal",
			"Read each buoy. Send a signal only if storms outnumber clear days. A tie needs no signal.",
			8,
			"signal"
		),
		talk(
			"oil",
			2,
			"marrow",
			"Bring oil through the strait",
			"Each crate earns one drop if Pixel is right. Big loads can lose more. Bring home enough oil to light all three lamps!",
			"Load the boat"
		)
	]
	for i in 6:
		route.append(shipment("s3", i, 2, i + 1, 6))
		if i == 2:
			route.append(
				choice(
					"miss",
					2,
					"pixel",
					"Did one miss break my model?",
					"I said storm based on 7 of 10 days. Then we got clear skies. What does that tell us?",
					["The model broke", "It can miss"],
					1,
					"Three of those ten days were clear. One miss can happen even when a forecast is useful.",
					true
				)
			)
	route.append(
		choice(
			"bet100",
			3,
			"marrow",
			"Check a hundred new days",
			"On days when Pixel predicts storm with a 7 in 10 chance, how often do you expect a storm?",
			["About 3 in 10", "About 7 in 10", "Every time"],
			1,
			""
		)
	)
	route.append({"id": "audit", "kind": "audit", "area": 3, "task": "Check both forecasts"})
	route.append(
		choice(
			"sample",
			3,
			"marrow",
			"Two days out of two",
			"The log had two gusty, bright days. Both were stormy. Is that enough to be certain?",
			["Yes, both agree", "No, too few days"],
			1,
			"On ten new days like those, only six had storms. A perfect score on two days can fool you.",
			true
		)
	)
	route.append(
		talk(
			"frost",
			4,
			"pixel",
			"A wind I’ve never seen",
			"My log has no ice wind. I can only look at the sky. Should we trust that weaker clue with our cargo?",
			"Read the fog"
		)
	)
	for i in 2:
		route.append(shipment("s5", i, 4, i + 1, 2))
	(
		route
		. append(
			leg(
				"frost_net",
				4,
				"Collect ice-wind records",
				"Take the blue snowflakes. Leave the orange summer buoys. Marrow will send any missing records by radio.",
				8,
				"ice"
			)
		)
	)
	(
		route
		. append(
			choice(
				"refit",
				4,
				"pixel",
				"Read the new evidence",
				"We have four ice-wind records now. Two storms, two clear days. What can I say?",
				["Storm for sure", "Clear for sure", "Still unsure"],
				2,
				"Both outcomes happened twice. The fog flag is down because we have matches, but four tied records give no clear winner.",
				true
			)
		)
	)
	(
		route
		. append(
			talk(
				"front",
				5,
				"gloss",
				"Race GLOSS to the beacon",
				"“Three crates for clear skies every day!” Can you earn more oil than GLOSS? In fog, hold together to log that day.",
				"Face the front"
			)
		)
	)
	for i in 12:
		if i == 6:
			route.append(
				leg(
					"breakers",
					5,
					"Through the breakers",
					"Take the life rings between the rocks. Light the route for the last six deliveries.",
					7,
					"rings"
				)
			)
		route.append(shipment("g4", i, 5, i + 1, 12))
	route.append(
		talk(
			"home",
			6,
			"marrow",
			"Open the lighthouse",
			"Three locks and a final test. Use what the sea taught you to open the lamp room.",
			"Try the locks"
		)
	)
	route.append(
		choice(
			"lock1",
			6,
			"pixel",
			"Lock 1   •   A forecast",
			"What does my forecast of 7 storms in 10 mean?",
			["A promise", "A pattern I saw", "A made-up number"],
			1,
			"The log shows a pattern. Seven of ten matches had storms. Tomorrow could still be clear.",
			true
		)
	)
	(
		route
		. append(
			choice(
				"lock2",
				6,
				"gloss",
				"Lock 2   •   Confidence",
				"I still say 100% every day. How can you tell whether I’m reliable?",
				["Test new days", "Trust the dial", "Check one day"],
				0,
				"GLOSS said clear every day but was right on only 54 of 100 new days. Compare many forecasts with what happened.",
				true
			)
		)
	)
	route.append(
		choice(
			"lock3",
			6,
			"marrow",
			"Lock 3   •   Missing evidence",
			"A new wind blows. Pixel has no matching days. What should a helpful AI do?",
			["Promise sunshine", "Guess loudly", "Admit uncertainty"],
			2,
			"It should tell you what is missing. You can wait, collect more examples or use another source.",
			true
		)
	)
	(
		route
		. append(
			choice(
				"transfer",
				6,
				"pixel",
				"Take it ashore",
				"A weather app has been checked on many new days. It says an 80% chance of rain tomorrow. What does that mean?",
				["Rain all day", "Rain for sure", "About 8 in 10"],
				2,
				"On many similar forecasts from a well-checked app, about eight in ten bring rain. Tomorrow can still be dry.",
				true
			)
		)
	)
	route.append({"id": "finish", "kind": "finish", "area": 6, "task": "The light is home"})
	return route


static func challenge() -> Array:
	return [
		leg(
			"dash1",
			2,
			"Storm run   •   Signal",
			"Tap for a storm only when the storm count is higher. Let clear days and ties pass.",
			10,
			"signal"
		),
		leg(
			"dash2",
			4,
			"Storm run   •   Ice wind",
			"Catch the blue ice-wind records. Leave the orange buoys. Every correct call builds your streak.",
			10,
			"ice"
		),
		leg(
			"dash3",
			5,
			"Storm run   •   Home stretch",
			"Catch the life rings. Watch for the rocks and keep your streak alive.",
			10,
			"rings"
		),
		{"id": "end_run", "kind": "finish", "area": 6, "task": "Storm run complete"}
	]
