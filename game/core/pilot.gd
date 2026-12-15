extends RefCounted
## Deterministic 2D navigation on the XZ water plane for both direct steering
## and point-and-sail. Inflate reefs by the boat's radius before route planning.
const REEFS := [Vector3(-4.81, .52, 1.62), Vector3(4.81, -.62, 1.59)]
const RADIUS := 1.12
const X_LIMIT := 12.69
const TOP := -6.12
const BOTTOM := 5.69
const SPEED := 4.53
const BOOST := 6.97
const EPS := .002
var pos := Vector2(0., 3.96)
var velocity := Vector2.ZERO
var heading := -.66
var waypoints := PackedVector2Array()
var vertices := PackedVector2Array()
var links := []
var grounded := .0
var moving := .0


func _init() -> void:
	# A visibility graph round the two rocky islands. Chords are guaranteed
	# outside the expanded collision circles. Recompute just start/end links.
	for r in REEFS:
		for j in 12:
			var vertex: Vector2 = Vector2(r.x, r.y) + Vector2.RIGHT.rotated(TAU * j / 12.) * (r.z + RADIUS + .22)
			vertices.append(vertex)
	for p in vertices:
		var row := PackedFloat32Array()
		for q in vertices:
			row.append(q.distance_to(p) if clear(p, q) else INF)
		links.append(row)


static func clear(p: Vector2, q: Vector2) -> bool:
	for r in REEFS:
		var center := Vector2(r.x, r.y)
		var delta := q - p
		var closest := p + delta * clampf((center - p).dot(delta) / maxf(.00001, delta.length_squared()), 0., 1.)
		if closest.distance_to(center) < r.z + RADIUS - EPS:
			return false
	return true


static func water(p: Vector2) -> bool:
	return p.y >= TOP - EPS and p.y <= BOTTOM + EPS and absf(p.x) <= X_LIMIT + EPS and clear(p, p)


func cancel() -> void:
	waypoints.clear()
	velocity = Vector2.ZERO


func course(goal: Vector2) -> bool:
	cancel()
	if not water(goal):
		return false
	if clear(pos, goal):
		waypoints.append(goal)
		return true
	var n := vertices.size()
	var cost := PackedFloat32Array()
	var previous := PackedInt32Array()
	var seen := PackedByteArray()
	cost.resize(n)
	previous.resize(n)
	seen.resize(n)
	previous.fill(-1)
	for i in n:
		cost[i] = vertices[i].distance_to(pos) if clear(pos, vertices[i]) else INF
	var winner := -1
	var min_cost := INF
	for turn in n:
		var current := -1
		var closest := min_cost
		for i in n:
			if not seen[i] and cost[i] < closest:
				closest = cost[i]
				current = i
		if current < 0:
			break
		seen[current] = 1
		var point := vertices[current]
		var total := cost[current] + point.distance_to(goal)
		if total < min_cost and clear(point, goal):
			winner = current
			min_cost = total
		for i in n:
			var weight: float = cost[current] + links[current][i]
			if not seen[i] and weight < cost[i]:
				cost[i] = weight
				previous[i] = current
	if winner < 0:
		return false
	var reverse := PackedVector2Array([goal])
	while winner >= 0:
		reverse.append(vertices[winner])
		winner = previous[winner]
	reverse.reverse()
	waypoints = reverse
	return true


func _bounds(p: Vector2) -> Vector2:
	p = p.clamp(Vector2(-X_LIMIT, TOP), Vector2(X_LIMIT, BOTTOM))
	for r in REEFS:
		var shore := Vector2(r.x, r.y)
		var offset := p - shore
		if offset.length() < r.z + RADIUS:
			var normal := offset.normalized()
			p = shore + normal * (r.z + RADIUS + EPS)
			velocity = velocity.slide(normal)
			grounded = .42
	return p


func frame(dt: float, stick: Vector2, boost: float) -> void:
	grounded = maxf(.0, grounded - dt)
	if stick.length_squared() > .032 and not waypoints.is_empty():
		cancel()
	var speed := lerpf(SPEED, BOOST, clampf(boost, .0, 1.))
	var origin := pos
	if not waypoints.is_empty():
		var p := waypoints[0]
		pos = pos.move_toward(p, dt * speed)
		velocity = (pos - origin) / maxf(.0001, dt)
		if pos.distance_to(p) < EPS:
			waypoints.remove_at(0)
			if waypoints.is_empty():
				velocity = Vector2.ZERO
	else:
		var aim := stick.limit_length(1.) * speed
		velocity = velocity.move_toward(aim, (17. if aim.length_squared() > .1 else 24.) * dt)
		pos = _bounds(pos + velocity * dt)
	if (pos - origin).length_squared() > .000001:
		heading = lerp_angle(heading, -(pos - origin).angle(), 1. - exp(-dt * 10.7))
	moving = lerpf(moving, clampf(velocity.length() / SPEED, 0., 1.26), 1. - exp(-dt * 8.))
