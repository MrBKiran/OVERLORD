extends RefCounted
## The reference decision model from the design brief, kept unchanged.

# Vector2 holds the effective left and right counts.
# Vector3 holds probabilities for left, right and centre respectively.
static func finish_round(previous: Vector2, observed: Vector2) -> Vector2:
	return 0.5 * previous + observed

static func weights(counts: Vector2, adaptive: bool) -> Vector3:
	var total := counts.x + counts.y
	if not adaptive or total < 6.0:
		return Vector3(0.30, 0.30, 0.40)
	var p_left := (counts.x + 1.0) / (total + 2.0)
	var bias := clampf(0.8 * (p_left - 0.5), -0.20, 0.20)
	return Vector3(0.30 + bias, 0.30 - bias, 0.40)

static func select_lane(w: Vector3, roll: float, previous: int, streak: int) -> int:
	# Lanes are -1 for left, 0 for centre and +1 for right.
	var lane := 0
	if roll < w.x:
		lane = -1
	elif roll < w.x + w.y:
		lane = 1
	if lane != 0 and lane == previous and streak >= 2:
		return 0
	return lane
