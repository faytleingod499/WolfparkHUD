extends Reference

# Outlines for the letter and face firework shapes. Each shape is a list of strokes (lists of Vector2); a burst puts its
# sparks along the strokes, so the shape appears in the sky facing the player. Letters are drawn on a 4 x 6 grid and
# scaled to about 1.2 wide and 2 tall (the burst radius is 1); the faces are already in unit coordinates.

const FIRST_LETTER = 7
const LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const WOLF = 33
const RACCOON = 34
const PANDA = 35
const SHAPE_COUNT = 36


# points on an ellipse, angles in degrees (a1 may be lower than a0 to go the other way round)
static func _arc(cx, cy, rx, ry, a0, a1, n = 14):
	var pts = []
	for i in range(n + 1):
		var a = deg2rad(lerp(a0, a1, float(i) / n))
		pts.append(Vector2(cx + rx * cos(a), cy + ry * sin(a)))
	return pts


static func _p(list):
	var pts = []
	for k in range(0, list.size(), 2):
		pts.append(Vector2(list[k], list[k + 1]))
	return pts


static func _join(a, b):
	var out = a.duplicate()
	out.append_array(b)
	return out


# an ellipse turned by `tilt` degrees
static func _ring(cx, cy, rx, ry, tilt = 0.0, n = 20):
	var pts = []
	var t = deg2rad(tilt)
	for i in range(n + 1):
		var a = TAU * i / n
		var x = rx * cos(a)
		var y = ry * sin(a)
		pts.append(Vector2(cx + x * cos(t) - y * sin(t), cy + x * sin(t) + y * cos(t)))
	return pts


static func _mirror(pts):
	var out = []
	for p in pts:
		out.append(Vector2(-p.x, p.y))
	return out


static func _scale_letter(strokes):
	var out = []
	for stroke in strokes:
		var pts = []
		for p in stroke:
			pts.append(Vector2((p.x - 2.0) * 0.3, (p.y - 3.0) * 0.333))
		out.append(pts)
	return out


# the strokes of a shape number (7 = A ... 32 = Z, 33 wolf, 34 raccoon, 35 panda); empty for the others
static func strokes(shape):
	if shape >= FIRST_LETTER and shape < FIRST_LETTER + 26:
		return _scale_letter(_letter(LETTERS[shape - FIRST_LETTER]))
	match shape:
		WOLF:
			return _wolf()
		RACCOON:
			return _raccoon()
		PANDA:
			return _panda()
	return []


static func _letter(c):
	match c:
		"A":
			return [_p([0, 0, 2, 6, 4, 0]), _p([0.7, 2, 3.3, 2])]
		"B":
			return [_join(_join(_p([0, 0, 0, 6, 2.6, 6]), _arc(2.6, 4.5, 1.4, 1.5, 90, -90, 8)), _p([0, 3])),
				_join(_join(_p([0, 3, 2.8, 3]), _arc(2.8, 1.5, 1.2, 1.5, 90, -90, 8)), _p([0, 0]))]
		"C":
			return [_arc(2.2, 3, 2.0, 3.0, 45, 315, 18)]
		"D":
			return [_join(_join(_p([0, 0, 0, 6, 1.5, 6]), _arc(1.5, 3, 2.5, 3.0, 90, -90, 12)), _p([0, 0]))]
		"E":
			return [_p([4, 6, 0, 6, 0, 0, 4, 0]), _p([0, 3, 3, 3])]
		"F":
			return [_p([4, 6, 0, 6, 0, 0]), _p([0, 3, 3, 3])]
		"G":
			return [_join(_arc(2.2, 3, 2.0, 3.0, 45, 360, 18), _p([2.4, 3]))]
		"H":
			return [_p([0, 0, 0, 6]), _p([4, 0, 4, 6]), _p([0, 3, 4, 3])]
		"I":
			return [_p([0.8, 6, 3.2, 6]), _p([2, 6, 2, 0]), _p([0.8, 0, 3.2, 0])]
		"J":
			return [_join(_p([3.5, 6, 3.5, 1.8]), _arc(2.1, 1.8, 1.4, 1.8, 0, -165, 8))]
		"K":
			return [_p([0, 0, 0, 6]), _p([3.8, 6, 0.3, 2.7]), _p([1.2, 3.6, 4, 0])]
		"L":
			return [_p([0, 6, 0, 0, 4, 0])]
		"M":
			return [_p([0, 0, 0, 6, 2, 2.5, 4, 6, 4, 0])]
		"N":
			return [_p([0, 0, 0, 6, 4, 0, 4, 6])]
		"O":
			return [_arc(2, 3, 2.0, 3.0, 0, 360, 22)]
		"P":
			return [_join(_join(_p([0, 0, 0, 6, 2.6, 6]), _arc(2.6, 4.4, 1.4, 1.6, 90, -90, 8)), _p([0, 2.8]))]
		"Q":
			return [_arc(2, 3, 2.0, 3.0, 0, 360, 22), _p([2.5, 1.8, 4.2, -0.3])]
		"R":
			return [_join(_join(_p([0, 0, 0, 6, 2.6, 6]), _arc(2.6, 4.4, 1.4, 1.6, 90, -90, 8)), _p([0, 2.8])),
				_p([1.8, 2.8, 4, 0])]
		"S":
			return [_join(_arc(2, 4.5, 1.8, 1.5, 20, 270, 10), _arc(2, 1.5, 1.9, 1.5, 90, -160, 10))]
		"T":
			return [_p([0, 6, 4, 6]), _p([2, 6, 2, 0])]
		"U":
			return [_join(_join(_p([0, 6, 0, 2.2]), _arc(2, 2.2, 2.0, 2.2, 180, 360, 12)), _p([4, 6]))]
		"V":
			return [_p([0, 6, 2, 0, 4, 6])]
		"W":
			return [_p([0, 6, 1, 0, 2, 3.5, 3, 0, 4, 6])]
		"X":
			return [_p([0, 6, 4, 0]), _p([4, 6, 0, 0])]
		"Y":
			return [_p([0, 6, 2, 3, 4, 6]), _p([2, 3, 2, 0])]
		"Z":
			return [_p([0, 6, 4, 6, 0, 0, 4, 0])]
	return []


# a wolf's face: pointed ears, fluffy cheeks, a narrow snout
static func _wolf():
	var half = _p([-0.35, 0.45, -0.72, 1.0, -0.8, 0.2, -0.95, -0.25, -0.5, -0.6, -0.17, -0.95])
	var outline = []
	outline.append_array(half)
	var right = _mirror(half)
	right.invert()
	outline.append_array(right)
	outline.append(half[0])
	return [outline,
		_p([-0.55, 0.12, -0.2, -0.02]), _p([0.55, 0.12, 0.2, -0.02]), # slanted eyes
		_p([-0.12, -0.55, 0.12, -0.55, 0, -0.72, -0.12, -0.55]), # nose
		_p([0, -0.72, 0, -0.85]),
		_p([-0.38, 0.5, -0.5, 0.78]), _p([0.38, 0.5, 0.5, 0.78])] # inside the ears


static func _raccoon():
	return [_ring(0, -0.05, 0.98, 0.72, 0, 28),
		_ring(-0.66, 0.78, 0.26, 0.26, 0, 12), _ring(0.66, 0.78, 0.26, 0.26, 0, 12), # ears
		_p([-0.88, 0.12, -0.5, 0.3, 0, 0.18, 0.5, 0.3, 0.88, 0.12, 0.72, -0.14, 0.42, -0.2, 0.2, -0.06,
			-0.2, -0.06, -0.42, -0.2, -0.72, -0.14, -0.88, 0.12]), # the mask band across the eyes
		_ring(-0.42, 0.06, 0.1, 0.08, 0, 8), _ring(0.42, 0.06, 0.1, 0.08, 0, 8), # eyes
		_p([0, 0.66, 0, 0.36]), _p([-0.14, 0.6, -0.1, 0.4]), _p([0.14, 0.6, 0.1, 0.4]), # forehead stripes
		_ring(0, -0.42, 0.3, 0.2, 0, 14), # muzzle
		_ring(0, -0.3, 0.11, 0.07, 0, 8), # nose
		_p([0, -0.37, 0, -0.48])]


static func _panda():
	return [_ring(0, -0.05, 0.92, 0.8, 0, 26),
		_ring(-0.68, 0.74, 0.33, 0.33, 0, 12), _ring(0.68, 0.74, 0.33, 0.33, 0, 12), # ears
		_ring(-0.4, 0.0, 0.24, 0.33, 25, 14), _ring(0.4, 0.0, 0.24, 0.33, -25, 14), # eye patches
		_ring(-0.4, 0.0, 0.14, 0.2, 25, 10), _ring(0.4, 0.0, 0.14, 0.2, -25, 10),
		_ring(-0.37, 0.02, 0.06, 0.06, 0, 6), _ring(0.37, 0.02, 0.06, 0.06, 0, 6), # eyes
		_ring(0, -0.3, 0.14, 0.09, 0, 8), # nose
		_p([0, -0.39, 0, -0.5]), _arc(-0.13, -0.5, 0.13, 0.1, 0, -150, 6), _arc(0.13, -0.5, 0.13, 0.1, 180, 330, 6)]
