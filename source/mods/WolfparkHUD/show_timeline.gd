extends Control
# The Show Manager's timeline: every launcher that joins shows, as a bar from its first rocket to its last spark, all on one
# time line from the start of the show to its end. A show starts every one of them at 0:00 and each waits its own start delay.
# The chosen launcher is gold, with its part of the show lit up from top to bottom. Click a bar to choose it. The mouse wheel
# zooms in on a part, dragging moves along, Show all goes back. A click on the times (or on an empty place) puts the green mark
# there: the moment "Play from" starts the show at.

const FireworksScript = preload("res://mods/WolfparkHUD/fireworks.gd")
const AXIS = 20.0 # height of the strip with the times
const ROW_MAX = 18.0
const ROW_MIN = 12.0 # with more launchers than fit at this height, bars that don't overlap share a row
const AREA = 180.0 # the most height the rows get
const MIN_BAR = 4.0 # pixels, so a short firework in an hour-long show can still be seen and clicked
const STEPS = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800]
const MARK = Color(0.45, 1.0, 0.5)
const GOLD = Color(1.0, 0.8, 0.2)

var manager = null # show_manager.gd
var font = null
var bars = [] # {id, start, end, every, volleys, color, mine, row, name}
var length = 0.0 # seconds, the whole show
var rows = 0
var row_h = ROW_MAX
var from = 0.0 # the part that is shown: first second and how many
var span = 0.0
var hover = -1
var drag_x = null
var press_x = null # where the mouse went down on an empty place: a click if it goes up there too
var marking = false # the green mark is being dragged along the times
var mark = 0.0 # seconds


func _ready():
	mouse_filter = Control.MOUSE_FILTER_STOP
	rect_clip_content = true
	connect("mouse_exited", self, "_on_exit")
	connect("resized", self, "_layout_rows")


# items: the launchers of the map; mine: the ids of the layout that is open
func set_items(items, mine):
	var all = span <= 0.0 or is_all()
	bars = []
	length = 0.0
	for item in items:
		var s = item[5]
		if s[FireworksScript.F_INSHOWS] != 1:
			continue
		var start = s[FireworksScript.F_DELAY] / 10.0
		var end = FireworksScript.launcher_seconds(s)
		length = max(length, end)
		bars.append({"id": item[4], "start": start, "end": end, "every": s[FireworksScript.F_INTERVAL] / 10.0,
			"volleys": int(s[FireworksScript.F_REPEATS]), "color": _bar_color(s), "mine": mine.has(item[4]), "row": 0,
			"name": manager.shape_text(s)})
	bars.sort_custom(self, "_earlier")
	mark = clamp(mark, 0.0, max(0.0, length - 0.1))
	if all:
		show_all()
	else:
		_set_view(from, span)
	_layout_rows()


func _earlier(a, b):
	return a["id"] < b["id"] if a["start"] == b["start"] else a["start"] < b["start"]


static func _bar_color(s):
	var mode = s[FireworksScript.F_MODE]
	if mode >= 2: # rainbow and random have no color of their own
		return Color(0.8, 0.7, 1.0)
	return FireworksScript.slider_color(s[FireworksScript.F_COLOR])


func is_all():
	return span >= length - 0.001


func set_mark(seconds):
	mark = clamp(stepify(seconds, 0.1), 0.0, max(0.0, stepify(length - 0.1, 0.1)))
	manager.timeline_text()
	update()


func _mark_at(x):
	set_mark(from + clamp(x / rect_size.x, 0.0, 1.0) * span)


func show_all():
	from = 0.0
	span = max(length, 1.0)
	update()


func _set_view(start, seconds):
	span = clamp(seconds, min(2.0, max(length, 1.0)), max(length, 1.0))
	from = clamp(start, 0.0, max(0.0, max(length, 1.0) - span))
	update()


# a row for each launcher while they fit; otherwise each bar goes to the first row that is free by then
func _layout_rows():
	rows = bars.size()
	if rows * ROW_MIN <= AREA:
		for i in range(rows):
			bars[i]["row"] = i
		row_h = clamp(AREA / max(rows, 1), ROW_MIN, ROW_MAX)
	else:
		var least = max(length, 1.0) * (MIN_BAR + 1.0) / max(rect_size.x, 100.0)
		var free_at = []
		for b in bars:
			var at = -1
			for r in range(free_at.size()):
				if free_at[r] <= b["start"]:
					at = r
					break
			if at == -1:
				at = free_at.size()
				free_at.append(0.0)
			free_at[at] = max(b["end"], b["start"] + least)
			b["row"] = at
		rows = free_at.size()
		row_h = min(ROW_MIN, AREA / rows)
	var want = AXIS + max(rows, 2) * row_h + 4.0
	if abs(rect_min_size.y - want) > 0.5:
		rect_min_size.y = want
	update()


func x_of(seconds):
	return (seconds - from) / span * rect_size.x


func bar_rect(b):
	var x0 = x_of(b["start"])
	var wide = max(MIN_BAR, x_of(b["end"]) - x0)
	if b["end"] <= from + span + 0.001:
		x0 = min(x0, rect_size.x - wide) # a tiny bar at the very end stays inside
	return Rect2(x0, AXIS + 2.0 + b["row"] * row_h, wide, max(1.0, row_h - (2.0 if row_h >= 8.0 else 0.6)))


func bar_at(pos):
	for k in range(bars.size() - 1, -1, -1):
		if bar_rect(bars[k]).grow_individual(1, 0, 1, 0).has_point(pos):
			return bars[k]["id"]
	return -1


func bar_of(id):
	for b in bars:
		if b["id"] == id:
			return b
	return null


# 83.5 -> "1:23.5", 3605 -> "1:00:05"
static func time_text(seconds, tenths = false):
	var t = int(round(seconds * 10.0)) if tenths else int(round(seconds)) * 10
	var whole = t / 10
	var out = "%d:%02d" % [whole / 60, whole % 60]
	if whole >= 3600:
		out = "%d:%02d:%02d" % [whole / 3600, (whole / 60) % 60, whole % 60]
	if tenths and t % 10 != 0:
		out += "." + str(t % 10)
	return out


func _draw():
	var size = rect_size
	draw_rect(Rect2(Vector2(), size), Color(0.02, 0.05, 0.08, 0.55))
	if span <= 0.0:
		return
	if font == null:
		font = get_font("font", "Label") # what the labels use
	var ascent = font.get_ascent()
	# the times
	var step = STEPS[STEPS.size() - 1]
	for s in STEPS:
		if s / span * size.x >= 70.0:
			step = s
			break
	var t = ceil(from / step) * step
	while t <= from + span + 0.001:
		var x = x_of(t)
		draw_line(Vector2(x, AXIS - 4), Vector2(x, size.y), Color(0.6, 0.9, 1.0, 0.16))
		var text = time_text(t, true)
		var w = font.get_string_size(text).x
		draw_string(font, Vector2(clamp(x - w / 2.0, 1.0, size.x - w - 1.0), ascent), text, Color(0.75, 0.9, 1.0))
		t += step
	draw_line(Vector2(0, AXIS), Vector2(size.x, AXIS), Color(0.6, 0.9, 1.0, 0.4))
	if bars.empty():
		draw_string(font, Vector2(10, AXIS + 6 + ascent), "No launcher joins the show yet.", Color(0.8, 0.9, 1.0))
		return
	# the chosen launcher's part of the show, from top to bottom
	var chosen = bar_of(manager.selected)
	if chosen != null:
		var r = bar_rect(chosen)
		draw_rect(Rect2(r.position.x, 0, r.size.x, size.y), Color(GOLD.r, GOLD.g, GOLD.b, 0.17))
		for x in [r.position.x, r.end.x]:
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(GOLD.r, GOLD.g, GOLD.b, 0.7))
	for b in bars:
		if b != chosen:
			_draw_bar(b, false, chosen != null, ascent)
	if chosen != null:
		_draw_bar(chosen, true, false, ascent)
	# where Play starts
	var mx = x_of(mark)
	if mx >= -1.0 and mx <= size.x + 1.0:
		mx = clamp(mx, 1.0, size.x - 1.0)
		draw_line(Vector2(mx, 0), Vector2(mx, size.y), MARK, 2.0)
		draw_colored_polygon(PoolVector2Array([Vector2(mx - 7, AXIS - 9), Vector2(mx + 7, AXIS - 9), Vector2(mx, AXIS + 3)]), MARK)
	# where a show that is going on is now
	var now = manager.show_time()
	if now >= 0.0 and now <= length:
		draw_line(Vector2(x_of(now), 0), Vector2(x_of(now), size.y), Color(1, 0.35, 0.3), 2.0)


func _draw_bar(b, chosen, dim, ascent):
	var r = bar_rect(b)
	if r.end.x < 0 or r.position.x > rect_size.x:
		return
	var c = b["color"]
	if not b["mine"]:
		c = c.linear_interpolate(Color(0.55, 0.6, 0.65), 0.7)
	if chosen:
		c = GOLD
	var lit = b["id"] == hover
	draw_rect(r, Color(c.r, c.g, c.b, 0.85 if chosen else (0.6 if lit else (0.28 if dim else 0.42))))
	# a mark for every volley
	var gap = b["every"] / span * rect_size.x
	if gap >= 7.0 and row_h >= 5.0:
		for v in range(b["volleys"]):
			var x = x_of(b["start"] + v * b["every"])
			if x >= 0 and x <= rect_size.x:
				draw_line(Vector2(x + 1, r.position.y), Vector2(x + 1, r.end.y), Color(1, 1, 1, 0.75 if chosen or not dim else 0.45))
	if row_h >= 5.0:
		draw_rect(r, Color(1, 1, 1, 0.9) if chosen or lit else Color(c.r, c.g, c.b, 0.9), false)
	if row_h < ROW_MIN:
		return
	var text = str(b["id"]) + " " + b["name"]
	var w = font.get_string_size(text).x
	var left = max(r.position.x, 0.0)
	var room = min(r.end.x, rect_size.x) - left
	var at = left + 5.0
	if w + 8.0 > room:
		at = r.end.x + 4.0 # next to a short bar (each has its own row here)
		if at + w > rect_size.x:
			at = r.position.x - w - 4.0
			if at < 0:
				return
	if rows != bars.size() and at != left + 5.0:
		return # rows are shared: there may be another bar there
	var base = r.position.y + (r.size.y - font.get_height()) / 2.0 + ascent
	draw_string(font, Vector2(at + 1, base + 1), text, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(at, base), text, Color(1, 1, 1, 1.0 if chosen or not dim else 0.75))


func _gui_input(event):
	if event is InputEventMouseMotion:
		if marking:
			_mark_at(event.position.x)
			return
		if drag_x != null:
			_set_view(from - (event.position.x - drag_x) / rect_size.x * span, span)
			drag_x = event.position.x
		var id = bar_at(event.position)
		if id != hover:
			hover = id
			manager.timeline_text()
			update()
	elif event is InputEventMouseButton:
		if event.button_index == BUTTON_LEFT:
			drag_x = null
			if not event.pressed:
				if press_x != null and abs(event.position.x - press_x) < 4.0:
					_mark_at(event.position.x)
				press_x = null
				marking = false
			elif event.position.y <= AXIS:
				marking = true
				_mark_at(event.position.x)
			else:
				var id = bar_at(event.position)
				if id != -1:
					manager.select(id)
				else:
					drag_x = event.position.x
					press_x = drag_x
		elif event.pressed and event.button_index in [BUTTON_WHEEL_UP, BUTTON_WHEEL_DOWN]:
			# the time under the mouse stays where it is
			var part = event.position.x / rect_size.x
			var under = from + part * span
			var wide = span * (0.8 if event.button_index == BUTTON_WHEEL_UP else 1.25)
			_set_view(under - part * wide, wide)
		accept_event()


func _on_exit():
	hover = -1
	drag_x = null
	manager.timeline_text()
	update()
