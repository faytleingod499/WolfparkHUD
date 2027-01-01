extends Node

# Fireworks for the Map Themes launchers. The server sends one chat line per show:
#     wpk:<seed>:<entry>-<entry>...   entry = launcher id, or id_settings (the settings to use, just saved)
#     wpk:<seed>:stop
# and every HUD builds the same rockets from the seed and each launcher's settings (16 numbers joined by '.').
#
# A rocket and a burst are each one MeshInstance whose shader moves every spark from the time since it started, so
# nothing is moved from script each frame (moving particle emitters every frame drew nothing in this game). Sounds are
# made here in code, once, the first time they are needed. The admin launcher menu runs its own copy in a preview world.

# name, lowest, highest, default (the server's MapThemes.Fireworks.cs has the same table)
const FIELDS = [
	["version", 1, 1, 1],
	["height", 8, 90, 32],
	["size", 2, 30, 10],
	["shape", 0, 35, 0], # 0-6 the classic shapes, 7-32 letters A-Z, 33 wolf, 34 raccoon, 35 panda
	["color", 0, 1000, 560],
	["colormode", 0, 3, 0],
	["color2", 0, 1000, 120],
	["effects", 0, 65535, 8], # checkboxes, one bit each (see EFFECT_BITS)
	["rockets", 1, 8, 1],
	["spread", 0, 45, 10],
	["repeats", 1, 60, 5],
	["interval", 2, 100, 15],
	["delay", 0, 36000, 0], # tenths of a second; up to an hour
	["sparks", 20, 400, 140],
	["burst", 8, 60, 25],
	["inshows", 0, 1, 1],
	["shapemode", 0, 2, 0], # 0 one shape, 1 the ticked shapes in turn, 2 a random one of the ticked shapes (none ticked: any)
	["shapeset", 0, 68719476735, 0], # checkboxes, one bit per shape number (0 to 35)
]
const F_HEIGHT = 1
const F_SIZE = 2
const F_SHAPE = 3
const F_COLOR = 4
const F_MODE = 5
const F_COLOR2 = 6
const F_EFFECTS = 7
const F_ROCKETS = 8
const F_SPREAD = 9
const F_REPEATS = 10
const F_INTERVAL = 11
const F_DELAY = 12
const F_SPARKS = 13
const F_BURST = 14
const F_INSHOWS = 15
const F_SHAPEMODE = 16
const F_SHAPESET = 17

const GlyphScript = preload("res://mods/WolfparkHUD/glyphs.gd")

const SHAPES = ["Peony", "Ring", "Willow", "Palm", "Heart", "Star", "Crossette",
	"Letter A", "Letter B", "Letter C", "Letter D", "Letter E", "Letter F", "Letter G", "Letter H", "Letter I", "Letter J",
	"Letter K", "Letter L", "Letter M", "Letter N", "Letter O", "Letter P", "Letter Q", "Letter R", "Letter S", "Letter T",
	"Letter U", "Letter V", "Letter W", "Letter X", "Letter Y", "Letter Z", "Wolf face", "Raccoon face", "Panda face"]
const SHAPE_MODES = ["One shape", "Chosen shapes, in turn", "Chosen shapes, at random"]
const MODES = ["One color", "Two colors", "Rainbow", "Random"]
const FX_CRACKLE = 1
const FX_TRAIL = 2
const FX_STROBE = 4
const FX_FLASH = 8
const FX_WHISTLE = 16
const FX_GLITTER = 32
const FX_NAMES = [[FX_CRACKLE, "Crackle"], [FX_TRAIL, "Glitter trail"], [FX_STROBE, "Strobe"], [FX_FLASH, "Flash"],
	[FX_WHISTLE, "Whistle"], [FX_GLITTER, "Falling glitter"]]
# The effects number is read as checkboxes, never clamped: clamping a number with a newer effect's bit in it would turn
# every effect on. Bits this HUD doesn't know are kept (so saving from here doesn't wipe a newer effect) and ignored.
const EFFECT_BITS = 0xFFFF
const WHITE_END = 60 # color slider values below this are white

# The high quality water is see-through to the engine and gets sorted with the sparks by distance. With the Calico mod all of it
# is one huge object, so it was often drawn after (over) fireworks in front of it. This draws them after the water; what is
# really behind something solid stays hidden.
const OVER_WATER = 2
const CLIMB_SPEED = 24.0 # meters a second, on average
const MAX_BURSTS = 40
const MAX_ROCKETS = 100
const MAX_LIGHTS = 4
const MAX_EVENTS = 4000
const SOUND_RATE = 22050
const SOUND_PLAYERS = 12
const SPEED_OF_SOUND = 343.0

var map = null # the map themes node (items, launcher tops, the zone); null in the preview
var preview_root = null # the preview's Spatial: set for the admin menu's copy
var muted = false

var res = {}
var clock = 0.0
var show_from = null # the clock when the last whole show started (for the show manager's timeline)
var shows_taken = {} # "<seed>_<launcher id>" of shows already scheduled (a catch-up line must not play them twice)
# Every show that was started here: {seed, entry, at (the tick count it started), whole, settings}. It is also kept while the
# weather/theme is turned off for this player, so turning it on again picks the show up where it is by now (wake).
var running = []
var asleep = false
var pending_entries = [] # [seed, entry, elapsed, time received] waiting for their launcher to be known
var pending_timer = 0.0
var events = [] # [time, launch position, settings, seed]
var live = [] # {node, t, end, ...}
var lights = 0
var fw_root = null
var players = []
var sounds_due = [] # [time, sound name, position, unit db, pitch]
var warm_thread = null # makes the sounds in the background (see _warm_sounds)


func _exit_tree():
	stop_all()
	if warm_thread != null:
		warm_thread.wait_to_finish() # never leave a thread running when the game quits
		warm_thread = null
	res = {}


# --- settings ---

static func default_settings():
	var s = []
	for f in FIELDS:
		s.append(f[3])
	return s


# the settings text, every number kept in its range; anything unreadable is the default
static func parse_settings(text):
	var parts = str(text).split(".")
	var s = []
	for i in range(FIELDS.size()):
		var f = FIELDS[i]
		if i < parts.size() and parts[i].is_valid_integer():
			var v = int(parts[i])
			if i == F_EFFECTS:
				s.append(v & EFFECT_BITS if v >= 0 else f[3])
			else:
				s.append(int(clamp(v, f[1], f[2])))
		else:
			s.append(f[3])
	return s


static func settings_text(s):
	var parts = PoolStringArray()
	for v in s:
		parts.append(str(int(v)))
	return parts.join(".")


# the color slider's value -> the color: white at the left end, then the hues
static func slider_color(v):
	if v < WHITE_END:
		return Color(1, 1, 1)
	return Color.from_hsv(float(v - WHITE_END) / float(1000 - WHITE_END), 0.85, 1.0)


# seconds one launcher's part of a show takes (the server works this out the same way)
static func launcher_seconds(s):
	return s[F_DELAY] / 10.0 + (s[F_REPEATS] - 1) * s[F_INTERVAL] / 10.0 + s[F_HEIGHT] / CLIMB_SPEED + s[F_BURST] / 10.0 + 1.0


static func mix_seed(a, b, c, d):
	var h = int(a) & 0x7fffffff
	for v in [b, c, d]:
		h = (h ^ (int(v) & 0x7fffffff)) * 16777619
		h = (h ^ (h >> 15)) & 0x7fffffff
	return h


# --- the show lines ---

# wpk:<seed>:<entries>[:<tenths of a second the show has been going>[:1]]. With the :1 it takes the place of every show that is
# going (!fireworks <time>, to look at one part of a show).
# The last part is how the server catches up a
# player who joins (or rejoins after a crash) in the middle of a show: rockets that already flew are skipped and the
# rest fire on time with everybody else's. A launcher we don't know yet (the map list is still arriving) waits.
func take_show(body):
	var parts = body.split(":", true)
	if parts.size() < 3 or not parts[1].is_valid_integer():
		return
	if parts[2] == "stop":
		stop_all()
		pending_entries = []
		running = []
		show_from = null
		return
	if muted or map == null:
		return
	if parts.size() > 4 and parts[4] == "1":
		stop_all()
		pending_entries = []
		running = []
		show_from = null
	var elapsed = 0.0
	if parts.size() > 3 and parts[3].is_valid_integer():
		elapsed = max(0, int(parts[3])) / 10.0
	var seed_value = int(parts[1])
	var whole = parts[2].find("_") == -1 # !fwfire sends one launcher with its settings (after a "_"); a show sends only ids
	if whole and not asleep:
		show_from = clock - elapsed
	for entry in parts[2].split("-", false):
		_remember(seed_value, entry, elapsed, whole)
		if not asleep:
			_start_entry(seed_value, entry, elapsed, true)


func _remember(seed_value, entry, elapsed, whole):
	for r in running:
		if r["seed"] == seed_value and r["entry"] == entry:
			return
	running.append({"seed": seed_value, "entry": entry, "at": OS.get_ticks_msec() - int(elapsed * 1000.0), "whole": whole})
	if running.size() > 256:
		running.pop_front()


# the weather/theme was turned off: nothing is shown, but shows that are going on or start now are remembered
func sleep():
	asleep = true
	stop_all()
	pending_entries = []
	show_from = null


# turned on again: every remembered show goes on from where it is by now (what has flown already is skipped)
func wake():
	if not asleep:
		return
	asleep = false
	for r in running:
		var elapsed = (OS.get_ticks_msec() - r["at"]) / 1000.0
		shows_taken.erase(str(r["seed"]) + "_" + str(int(r["entry"].split("_", false)[0])))
		if r["whole"]:
			show_from = clock - elapsed
		_start_entry(r["seed"], r["entry"], elapsed, true)


# left the server: nothing is going on, and a show it catches us up on after coming back is not an old one
func forget():
	stop_all()
	pending_entries = []
	running = []
	shows_taken = {}
	show_from = null


func _start_entry(seed_value, entry, elapsed, may_wait):
	var bits = entry.split("_", false)
	if bits.empty() or not bits[0].is_valid_integer():
		return
	var id = int(bits[0])
	var key = str(seed_value) + "_" + str(id)
	if shows_taken.has(key):
		return # the same show again (a catch-up for something we already have)
	var launcher = map.launcher(id)
	if launcher == null:
		if may_wait and pending_entries.size() < 120:
			pending_entries.append([seed_value, entry, elapsed, OS.get_ticks_msec()])
		return
	shows_taken[key] = true
	if shows_taken.size() > 256:
		shows_taken.erase(shows_taken.keys()[0])
	var settings = parse_settings(bits[1]) if bits.size() > 1 else launcher[5]
	schedule(map.launcher_top(id), settings, seed_value, id, false, elapsed)


# entries that waited for their launcher to arrive
func _retry_pending():
	var i = pending_entries.size() - 1
	while i >= 0:
		var p = pending_entries[i]
		var waited = (OS.get_ticks_msec() - p[3]) / 1000.0
		if waited > 60.0 or map == null:
			pending_entries.remove(i)
		elif map.launcher(int(p[1].split("_", false)[0])) != null:
			pending_entries.remove(i)
			_start_entry(p[0], p[1], p[2] + waited, false)
		i -= 1


# every rocket of one launcher's part of a show, from the seed (so it is the same for everyone)
func schedule(launch_pos, s, seed_value, id, preview, elapsed = 0.0):
	var delay = 0.0 if preview else s[F_DELAY] / 10.0
	var repeats = min(s[F_REPEATS], 6) if preview else s[F_REPEATS]
	for v in range(repeats):
		for r in range(s[F_ROCKETS]):
			if events.size() >= MAX_EVENTS:
				return
			var seed_r = mix_seed(seed_value, id, v, r)
			var rng = RandomNumberGenerator.new()
			rng.seed = seed_r
			var t = delay + v * s[F_INTERVAL] / 10.0 + (rng.randf() * 0.18 if r > 0 else 0.0) - elapsed
			if t < 0.0:
				continue # already flew before we arrived
			events.append([clock + t, launch_pos, _with_shape(s, v * s[F_ROCKETS] + r, seed_r), seed_r, r])
	events.sort_custom(self, "_by_time")


# the settings with the shape this rocket uses: the set one, or one of the ticked shapes (the same for everyone)
static func _with_shape(s, turn, seed_r):
	var mode = s[F_SHAPEMODE]
	if mode == 0:
		return s
	var chosen = []
	for i in range(GlyphScript.SHAPE_COUNT):
		if (s[F_SHAPESET] >> i) & 1 == 1:
			chosen.append(i)
	var shape = s[F_SHAPE]
	if mode == 1:
		if not chosen.empty():
			shape = chosen[turn % chosen.size()]
	else:
		var rng = RandomNumberGenerator.new()
		rng.seed = seed_r ^ 0x2f6b1d
		shape = chosen[rng.randi() % chosen.size()] if not chosen.empty() else rng.randi() % GlyphScript.SHAPE_COUNT
	var out = s.duplicate()
	out[F_SHAPE] = shape
	return out


func _by_time(a, b):
	return a[0] < b[0]


func stop_all():
	events = []
	sounds_due = []
	for piece in live:
		if is_instance_valid(piece.node):
			piece.node.queue_free()
		if piece.has("light") and is_instance_valid(piece.light):
			piece.light.queue_free()
	live = []
	lights = 0
	if fw_root != null and is_instance_valid(fw_root):
		fw_root.queue_free()
	fw_root = null
	players = []


func busy():
	return not events.empty() or not live.empty()


# --- every frame ---

const SOUND_NAMES = ["boom0", "boom1", "boom2", "crackle0", "crackle1", "crackle2", "whistle0", "whistle1", "whistle2", "launch"]


func _process(delta):
	if not pending_entries.empty():
		pending_timer -= delta
		if pending_timer <= 0.0:
			pending_timer = 0.5
			_retry_pending()
	if warm_thread != null and not warm_thread.is_alive():
		var made = warm_thread.wait_to_finish()
		warm_thread = null
		for name in made.keys():
			if not res.has("sound_" + name):
				res["sound_" + name] = made[name]
	if events.empty() and live.empty() and sounds_due.empty():
		clock = 0.0 # keeps the numbers small between shows
		show_from = null
		_warm_sounds()
		return
	clock += delta
	var parent = _parent()
	if parent == null:
		# no island to show it on (another zone, loading): let the time pass so the show stays in step
		while not events.empty() and events[0][0] <= clock:
			events.pop_front()
		return
	if fw_root == null or not is_instance_valid(fw_root) or fw_root.get_parent() != parent:
		if fw_root != null and is_instance_valid(fw_root):
			fw_root.queue_free()
		live = []
		lights = 0
		players = []
		fw_root = Spatial.new()
		fw_root.name = "WolfparkFireworks"
		parent.add_child(fw_root)
	while not events.empty() and events[0][0] <= clock:
		var e = events.pop_front()
		_launch(e[1], e[2], e[3], e[4])
	var i = live.size() - 1
	while i >= 0:
		var piece = live[i]
		piece.t += delta
		if not is_instance_valid(piece.node) or piece.t >= piece.end:
			if is_instance_valid(piece.node):
				piece.node.queue_free()
			if piece.has("light") and is_instance_valid(piece.light):
				piece.light.queue_free()
				lights -= 1
			live.remove(i)
		else:
			piece.mat.set_shader_param("t", piece.t)
			if piece.kind == "rocket" and not piece.burst_done and piece.t >= piece.climb:
				piece.burst_done = true
				_burst(piece.apex, piece.settings, piece.seed)
			if piece.has("light") and is_instance_valid(piece.light):
				piece.light.light_energy = max(0.0, piece.light_energy * (1.0 - piece.t / 0.7))
		i -= 1
	_play_due()
	_update_sound_volumes()


# while nothing is firing and there are launchers here (or in the preview), the sounds are made on a background
# thread (a boom takes ~0.1 s to work out), so the first show neither stalls nor waits
func _warm_sounds():
	if warm_thread != null or muted or (preview_root == null and (map == null or not map.has_launchers())):
		return
	var missing = []
	for name in SOUND_NAMES:
		if not res.has("sound_" + name):
			missing.append(name)
	if missing.empty():
		return
	warm_thread = Thread.new()
	if warm_thread.start(self, "_warm_work", missing) != OK:
		warm_thread = null


func _warm_work(names):
	var made = {}
	for name in names:
		var samples = _samples(name)
		if samples != null:
			made[name] = to_stream(samples)
	return made


func _parent():
	if preview_root != null:
		return preview_root if is_instance_valid(preview_root) and preview_root.is_inside_tree() else null
	if map == null or muted:
		return null
	return map._zone()


# letters all burst at exactly their height and size, so the letters of a word stand on one line
static func is_letter(s):
	return s[F_SHAPE] >= GlyphScript.FIRST_LETTER and s[F_SHAPE] < GlyphScript.WOLF


func _launch(pos, s, seed_r, r):
	var rockets = 0
	for piece in live:
		if piece.kind == "rocket":
			rockets += 1
	if rockets >= MAX_ROCKETS:
		return
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_r
	rng.randf() # the stagger
	# the lean: rockets of one volley fan out around the launcher, a single rocket leans a random way
	var n = s[F_ROCKETS]
	var spread = deg2rad(s[F_SPREAD])
	var tilt = spread * (0.55 + 0.45 * rng.randf()) if n > 1 else spread * rng.randf()
	var around = (float(r) / n * TAU + rng.randf_range(-0.3, 0.3)) if n > 1 else rng.randf() * TAU
	var dir = Vector3(sin(tilt) * cos(around), cos(tilt), sin(tilt) * sin(around)).normalized()
	var vary = rng.randf_range(0.94, 1.06)
	var height = s[F_HEIGHT] * (1.0 if is_letter(s) else vary)
	var climb = height / CLIMB_SPEED
	var trail = (s[F_EFFECTS] & FX_TRAIL) != 0
	var node = MeshInstance.new()
	node.mesh = _rocket_mesh(trail)
	node.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	var mat = ShaderMaterial.new()
	mat.render_priority = OVER_WATER
	mat.shader = _shader("rocket")
	mat.set_shader_param("t", 0.0)
	mat.set_shader_param("climb", climb)
	mat.set_shader_param("height", height)
	mat.set_shader_param("dir", dir)
	mat.set_shader_param("trail_life", 1.3 if trail else 0.55)
	mat.set_shader_param("glitter", 1.0 if trail else 0.0)
	node.material_override = mat
	fw_root.add_child(node)
	node.global_transform = Transform(Basis(), pos)
	live.append({"node": node, "mat": mat, "t": 0.0, "end": climb + 1.4, "kind": "rocket", "climb": climb,
		"apex": pos + dir * height, "settings": s, "seed": seed_r, "burst_done": false})
	_sound("launch", pos, -9.0, rng.randf_range(0.9, 1.15), 0.0)
	if (s[F_EFFECTS] & FX_WHISTLE) != 0:
		# at its own pitch (speeding it up to fit the climb made high rockets shrill), a little different each time
		_sound("whistle%d" % (rng.randi() % WHISTLE_VARIANTS), pos + dir * height * 0.5, -6.0, rng.randf_range(0.96, 1.04), 0.05)


func _burst(apex, s, seed_r):
	var bursts = 0
	for piece in live:
		if piece.kind == "burst":
			bursts += 1
	if bursts >= MAX_BURSTS:
		return
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_r ^ 0x5bd1e995
	var fx = s[F_EFFECTS]
	var shape = s[F_SHAPE]
	var vary = rng.randf_range(0.92, 1.08)
	var radius = s[F_SIZE] * (1.0 if is_letter(s) else vary)
	var life = s[F_BURST] / 10.0
	if shape == 2:
		life *= 1.5 # willows hang
	var c1 = slider_color(s[F_COLOR])
	var c2 = slider_color(s[F_COLOR2])
	var two = 0.0
	var rainbow = 0.0
	match s[F_MODE]:
		0:
			c2 = c1
		1:
			two = 0.5
		2:
			rainbow = 1.0
		3:
			c1 = Color.from_hsv(rng.randf(), 0.85, 1.0)
			c2 = Color.from_hsv(fmod(c1.h + rng.randf_range(0.25, 0.6), 1.0), 0.85, 1.0)
			two = 0.4
	var node = MeshInstance.new()
	node.mesh = _burst_mesh(shape, s[F_SPARKS], (fx & FX_GLITTER) != 0)
	node.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	var mat = ShaderMaterial.new()
	mat.render_priority = OVER_WATER
	mat.shader = _shader("burst")
	mat.set_shader_param("t", 0.0)
	mat.set_shader_param("life", life)
	mat.set_shader_param("radius", radius)
	mat.set_shader_param("droop", 5.0 if shape == 2 else (2.6 if shape == 3 else 1.4))
	mat.set_shader_param("streak", 0.22 if shape in [2, 3] else 0.07)
	mat.set_shader_param("size", 0.14 + radius * 0.035)
	mat.set_shader_param("col1", c1)
	mat.set_shader_param("col2", c2)
	mat.set_shader_param("two", two)
	mat.set_shader_param("rainbow", rainbow)
	mat.set_shader_param("crackle", 1.0 if (fx & FX_CRACKLE) != 0 else 0.0)
	mat.set_shader_param("strobe", 1.0 if (fx & FX_STROBE) != 0 else 0.0)
	mat.set_shader_param("cross", 1.0 if shape == 6 else 0.0)
	mat.set_shader_param("orient", _orient(shape, apex, rng))
	node.material_override = mat
	fw_root.add_child(node)
	node.global_transform = Transform(Basis(), apex)
	var piece = {"node": node, "mat": mat, "t": 0.0, "end": life * (1.9 if (fx & FX_GLITTER) != 0 else 1.35) + 0.3, "kind": "burst"}
	if (fx & FX_FLASH) != 0 and lights < MAX_LIGHTS:
		var light = OmniLight.new()
		light.light_color = c1.linear_interpolate(Color(1, 1, 1), 0.35)
		light.omni_range = radius * 4.0 + 10.0
		light.omni_attenuation = 1.6
		light.shadow_enabled = false
		piece.light_energy = 4.0
		light.light_energy = 4.0
		fw_root.add_child(light)
		light.global_transform = Transform(Basis(), apex)
		piece.light = light
		lights += 1
	live.append(piece)
	var pitch = clamp(1.25 - radius / 45.0, 0.6, 1.25) * rng.randf_range(0.92, 1.08)
	_sound("boom%d" % (rng.randi() % BOOM_VARIANTS), apex, clamp(-4.0 + radius * 0.3, -4.0, 4.0), pitch, 0.0)
	if (fx & FX_CRACKLE) != 0:
		_sound("crackle%d" % (rng.randi() % CRACKLE_VARIANTS), apex, -3.0, rng.randf_range(0.9, 1.1), life * 0.5)


# which way the burst's shape faces: rings tilt any way, hearts and stars stand up facing this player's camera
func _orient(shape, apex, rng):
	if shape == 1:
		return Basis(Vector3(1, 0, 0), rng.randf_range(0.3, 1.3)).rotated(Vector3.UP, rng.randf() * TAU)
	if shape == 4 or shape == 5 or shape >= GlyphScript.FIRST_LETTER:
		var cam = _camera()
		var yaw = rng.randf() * TAU
		if cam != null:
			var to = cam.global_transform.origin - apex
			yaw = atan2(to.x, to.z)
		return Basis(Vector3.UP, yaw)
	return Basis(Vector3.UP, rng.randf() * TAU)


func _camera():
	if fw_root == null or not is_instance_valid(fw_root) or not fw_root.is_inside_tree():
		return null
	return fw_root.get_viewport().get_camera()


# --- the meshes: every spark is a quad; where it is at time t is worked out in the shader ---

func _quad(arrays, dir, other, kind, r1, r2, r3):
	var base = arrays.v.size()
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		arrays.v.append(dir)
		arrays.n.append(other)
		arrays.uv.append(corner)
		arrays.uv2.append(Vector2(r1, r2))
		arrays.c.append(Color(kind, r3, 0, 1))
	for k in [0, 1, 2, 0, 2, 3]:
		arrays.i.append(base + k)


func _commit(arrays, aabb):
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PoolVector3Array(arrays.v)
	a[Mesh.ARRAY_NORMAL] = PoolVector3Array(arrays.n)
	a[Mesh.ARRAY_TEX_UV] = PoolVector2Array(arrays.uv)
	a[Mesh.ARRAY_TEX_UV2] = PoolVector2Array(arrays.uv2)
	a[Mesh.ARRAY_COLOR] = PoolColorArray(arrays.c)
	a[Mesh.ARRAY_INDEX] = PoolIntArray(arrays.i)
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.custom_aabb = aabb # the shader moves everything far from where the vertices are
	return mesh


# plain Arrays while building (a Pool array read out of a Dictionary is a copy, so appending to it would be lost)
static func _new_arrays():
	return {"v": [], "n": [], "uv": [], "uv2": [], "c": [], "i": []}


func _rocket_mesh(glitter):
	var key = "rocket_" + str(glitter)
	if res.has(key):
		return res[key]
	var rng = RandomNumberGenerator.new()
	rng.seed = 77
	var arrays = _new_arrays()
	_quad(arrays, Vector3.ZERO, Vector3.ZERO, 0.0, 0.5, 0.5, 0.5) # the head
	for i in range(320 if glitter else 150):
		var drift = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		_quad(arrays, drift, Vector3.ZERO, 1.0, float(i) / (320 if glitter else 150), rng.randf(), rng.randf())
	var mesh = _commit(arrays, AABB(Vector3(-80, -10, -80), Vector3(160, 110, 160)))
	res[key] = mesh
	return mesh


# directions out from the middle, 1 = the burst's radius
func _burst_mesh(shape, sparks, glitter):
	var key = "burst_%d_%d_%s" % [shape, sparks, str(glitter)]
	if res.has(key):
		return res[key]
	var rng = RandomNumberGenerator.new()
	rng.seed = 1000 + shape * 31 + sparks
	var arrays = _new_arrays()
	match shape:
		1: # ring
			for i in range(sparks):
				var a = TAU * i / sparks + rng.randf_range(-0.02, 0.02)
				_quad(arrays, Vector3(cos(a), sin(a), 0) * rng.randf_range(0.97, 1.03), Vector3.ZERO, 0.0, rng.randf(), rng.randf(), rng.randf())
		3: # palm: a few thick arms, mostly upwards
			var arms = int(clamp(6 + sparks / 40, 6, 12))
			for i in range(sparks):
				var arm = i % arms
				var a = TAU * arm / arms
				var up = 0.35 + 0.25 * ((arm * 7) % 3) / 2.0
				var d = Vector3(cos(a) * (1.0 - up), up, sin(a) * (1.0 - up)).normalized()
				d += Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.04
				_quad(arrays, d * rng.randf_range(0.35, 1.2), Vector3.ZERO, 0.0, rng.randf(), rng.randf(), rng.randf())
		4: # heart, standing up
			for i in range(sparks):
				var a = TAU * i / sparks
				var x = 16.0 * pow(sin(a), 3)
				var y = 13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a)
				_quad(arrays, Vector3(x, y + 3.0, 0) / 17.0 * rng.randf_range(0.98, 1.02), Vector3.ZERO, 0.0, rng.randf(), rng.randf(), rng.randf())
		5: # five-point star outline
			var corners = []
			for k in range(10):
				var a = PI / 2.0 + TAU * k / 10.0
				var rr = 1.0 if k % 2 == 0 else 0.42
				corners.append(Vector2(cos(a), sin(a)) * rr)
			for i in range(sparks):
				var f = float(i) / sparks * 10.0
				var k = int(f)
				var p = corners[k].linear_interpolate(corners[(k + 1) % 10], f - k)
				_quad(arrays, Vector3(p.x, p.y, 0) * rng.randf_range(0.98, 1.02), Vector3.ZERO, 0.0, rng.randf(), rng.randf(), rng.randf())
		6: # crossette: stars that split in four
			var parents = int(max(8, sparks / 5))
			for i in range(parents):
				var d = _sphere(i, parents, rng)
				_quad(arrays, d, Vector3.ZERO, 0.0, rng.randf(), rng.randf(), rng.randf())
				var side = d.cross(Vector3.UP if abs(d.y) < 0.9 else Vector3.RIGHT).normalized()
				var side2 = d.cross(side).normalized()
				for child in [side, -side, side2, -side2]:
					_quad(arrays, d, child * 0.5, 0.25, rng.randf(), rng.randf(), rng.randf())
		7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35:
			# letters and faces: the sparks sit along the outline strokes, standing up
			var strokes = GlyphScript.strokes(shape)
			var total = 0.0
			for stroke in strokes:
				for k in range(stroke.size() - 1):
					total += stroke[k].distance_to(stroke[k + 1])
			var count = int(max(sparks, 120 if shape < GlyphScript.WOLF else 220))
			var step = total / max(1, count)
			for stroke in strokes:
				var carried = 0.0
				for k in range(stroke.size() - 1):
					var a = stroke[k]
					var b = stroke[k + 1]
					var len_ab = a.distance_to(b)
					var at = carried
					while at < len_ab:
						var p = a.linear_interpolate(b, at / max(len_ab, 0.0001))
						_quad(arrays, Vector3(p.x, p.y, 0) * rng.randf_range(0.98, 1.02), Vector3.ZERO, 0.0, rng.randf(), rng.randf(), rng.randf())
						at += step
					carried = at - len_ab
		_: # peony and willow: a full sphere
			for i in range(sparks):
				_quad(arrays, _sphere(i, sparks, rng) * rng.randf_range(0.9, 1.0), Vector3.ZERO, 0.0, rng.randf(), rng.randf(), rng.randf())
	if glitter:
		for i in range(sparks / 2):
			var d = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
			_quad(arrays, d * rng.randf_range(0.3, 1.0), Vector3.ZERO, 0.5, rng.randf(), rng.randf(), rng.randf())
	var mesh = _commit(arrays, AABB(Vector3(-45, -70, -45), Vector3(90, 115, 90)))
	res[key] = mesh
	return mesh


static func _sphere(i, n, rng):
	var y = 1.0 - 2.0 * (i + 0.5) / n
	var r = sqrt(max(0.0, 1.0 - y * y))
	var a = i * 2.39996323 + rng.randf_range(-0.05, 0.05)
	return Vector3(cos(a) * r, y, sin(a) * r)


func _shader(name):
	if res.has("shader_" + name):
		return res["shader_" + name]
	var shader = Shader.new()
	shader.code = ROCKET_SHADER if name == "rocket" else BURST_SHADER
	res["shader_" + name] = shader
	return shader


const SPARK_FRAGMENT = """
void fragment() {
	float d = length(UV);
	float a = clamp(1.0 - d, 0.0, 1.0);
	a *= a;
	vec3 core = vec3(1.0) * smoothstep(0.45, 0.0, d) * 0.6;
	ALBEDO = (vcol + core) * a * vb;
	ALPHA = 1.0;
}
"""

const ROCKET_SHADER = """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, skip_vertex_transform;
uniform float t;
uniform float climb = 1.3;
uniform float height = 30.0;
uniform vec3 dir = vec3(0.0, 1.0, 0.0);
uniform float trail_life = 0.55;
uniform float glitter = 0.0;
varying vec3 vcol;
varying float vb;

vec3 path(float tau) {
	float x = clamp(tau / climb, 0.0, 1.0);
	return dir * height * (1.0 - (1.0 - x) * (1.0 - x));
}

void vertex() {
	float kind = COLOR.r;
	float r2 = UV2.y;
	vec3 p;
	vec3 vel;
	float b = 0.0;
	float sz = 0.16;
	if (kind < 0.5) {
		float x = clamp(t / climb, 0.0, 1.0);
		p = path(t);
		vel = dir * height * 2.0 * (1.0 - x) / climb;
		b = t < climb ? 2.2 : 0.0;
		sz = 0.22;
		vcol = vec3(1.0, 0.85, 0.6);
	} else {
		float tau = UV2.x * climb;
		float age = t - tau;
		p = path(tau) + VERTEX * 0.35 * age - vec3(0.0, 1.6 * age * age, 0.0);
		vel = vec3(0.0, -3.2 * age, 0.0);
		if (age > 0.0 && age < trail_life) {
			b = pow(1.0 - age / trail_life, 1.5) * 1.1;
			if (glitter > 0.5) {
				float tw = step(0.55, fract(sin(floor(t * 22.0) + r2 * 91.0) * 43758.5453));
				b *= 0.35 + tw * 1.6;
			}
		}
		vcol = mix(vec3(1.0, 0.55, 0.15), vec3(1.0, 0.9, 0.7), glitter);
		sz = 0.09 * (0.6 + 0.8 * r2);
	}
	vec4 c = MODELVIEW_MATRIX * vec4(p, 1.0);
	vec2 v2 = (MODELVIEW_MATRIX * vec4(vel, 0.0)).xy;
	float sp = length(v2);
	vec2 along = sp > 0.001 ? v2 / sp : vec2(0.0, 1.0);
	vec2 side = vec2(-along.y, along.x);
	float len = sz + sp * 0.03;
	if (b <= 0.0) { sz = 0.0; len = 0.0; }
	c.xy += side * UV.x * sz + along * (UV.y * len - (len - sz));
	VERTEX = c.xyz;
	vb = b;
}
""" + SPARK_FRAGMENT

const BURST_SHADER = """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, skip_vertex_transform;
uniform float t;
uniform float life = 2.5;
uniform float radius = 10.0;
uniform float droop = 1.4;
uniform float streak = 0.07;
uniform float size = 0.5;
uniform vec4 col1 : hint_color = vec4(1.0, 0.3, 0.3, 1.0);
uniform vec4 col2 : hint_color = vec4(0.3, 0.5, 1.0, 1.0);
uniform float two = 0.0;
uniform float rainbow = 0.0;
uniform float crackle = 0.0;
uniform float strobe = 0.0;
uniform float cross = 0.0;
uniform mat3 orient = mat3(1.0);
varying vec3 vcol;
varying float vb;

vec3 hsv(float h) {
	vec3 k = clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	return mix(vec3(1.0), k, 0.85);
}

float noise1(float x) {
	return fract(sin(x) * 43758.5453);
}

void vertex() {
	float kind = COLOR.r;
	float r1 = UV2.x;
	float r2 = UV2.y;
	float r3 = COLOR.g;
	float k = 3.0 / (0.3 * life);
	vec3 dir = orient * VERTEX;
	vec3 p = dir * radius * (1.0 - exp(-k * t));
	vec3 vel = dir * radius * k * exp(-k * t);
	float li = life * (0.75 + 0.4 * r1);
	float b = t < li ? pow(1.0 - t / li, 0.6) : 0.0;
	float sz = size * (0.7 + 0.6 * r2);
	vec3 col = r3 < two ? col2.rgb : col1.rgb;
	if (rainbow > 0.5) {
		col = hsv(atan(VERTEX.z, VERTEX.x) / 6.2832 + 0.5 + VERTEX.y * 0.25);
	}
	float ts = 0.42 * life;
	if (kind > 0.1 && kind < 0.4) {
		// a crossette's child: hidden until its star splits, then flies off sideways
		vec3 at = dir * radius * (1.0 - exp(-k * ts));
		float u = max(t - ts, 0.0);
		vec3 off = orient * NORMAL * radius;
		p = at + off * (1.0 - exp(-k * 1.4 * u));
		vel = off * k * 1.4 * exp(-k * 1.4 * u);
		float lc = life * 0.55 * (0.8 + 0.4 * r1);
		b = (t > ts && u < lc) ? 1.3 * pow(1.0 - u / lc, 0.6) : 0.0;
		sz *= 0.8;
	} else if (cross > 0.5 && kind < 0.1) {
		b = t < ts ? 1.0 : 0.0; // the star itself is gone when it splits
	}
	if (kind > 0.4) {
		// falling glitter: shows up late, slow, twinkles gold-white
		float tg = life * (0.3 + 0.35 * r2);
		float lg = life * 0.9;
		p = dir * radius * 0.8 * (1.0 - exp(-k * 0.6 * t));
		vel = vec3(0.0);
		float u = t - tg;
		b = (u > 0.0 && u < lg) ? (1.0 - u / lg) : 0.0;
		b *= step(0.6, noise1(floor(t * 16.0) + r3 * 57.0)) * 1.6;
		col = vec3(1.0, 0.85, 0.55);
		sz *= 0.45;
		p.y -= 0.6 * droop * t * t;
	}
	p.y -= 0.5 * droop * t * t;
	vel.y -= droop * t;
	if (crackle > 0.5 && kind < 0.4) {
		float f = smoothstep(0.5, 0.65, t / li);
		float on = step(0.5, noise1(floor(t * 28.0) + r2 * 113.0));
		b *= mix(1.0, on * 2.4, f);
		col = mix(col, vec3(1.0, 0.95, 0.85), f * 0.7);
	}
	if (strobe > 0.5 && kind < 0.4) {
		b *= mix(1.0, step(0.5, fract(t * 10.0 + r2 * 7.0)), step(0.3, t / li));
	}
	// the first moment of the burst is a white flash
	col = mix(col, vec3(1.0), clamp(1.0 - t / 0.15, 0.0, 1.0) * 0.7);
	b *= 1.0 + 1.5 * clamp(1.0 - t / 0.1, 0.0, 1.0);
	vcol = col;
	vec4 c = MODELVIEW_MATRIX * vec4(p, 1.0);
	vec2 v2 = (MODELVIEW_MATRIX * vec4(vel, 0.0)).xy;
	float sp = length(v2);
	vec2 along = sp > 0.001 ? v2 / sp : vec2(0.0, 1.0);
	vec2 side = vec2(-along.y, along.x);
	float len = sz + sp * streak;
	if (b <= 0.0) { sz = 0.0; len = 0.0; }
	c.xy += side * UV.x * sz + along * (UV.y * len - (len - sz));
	VERTEX = c.xyz;
	vb = b * 2.2;
}
""" + SPARK_FRAGMENT


# --- sounds, made here ---

func _sound(name, pos, db, pitch, after):
	var at = clock + after
	if preview_root == null:
		var cam = _camera()
		if cam != null:
			at += min(cam.global_transform.origin.distance_to(pos) / SPEED_OF_SOUND, 1.2) # the boom comes after the light
	sounds_due.append([at, name, pos, db, pitch])


func _play_due():
	if sounds_due.empty() or fw_root == null:
		return
	var i = sounds_due.size() - 1
	while i >= 0:
		var due = sounds_due[i]
		if due[0] <= clock:
			sounds_due.remove(i)
			_play(due[1], due[2], due[3], due[4])
		i -= 1


func _play(name, pos, db, pitch):
	var stream = _stream(name)
	if stream == null:
		return
	var player = null
	for p in players:
		if is_instance_valid(p) and not p.playing:
			player = p
			break
	if player == null:
		if players.size() < SOUND_PLAYERS:
			# not positional (Fayt: louder or quieter with distance, but the same whichever way the camera faces), so
			# a plain player whose volume is worked out from the distance (see _distance_db)
			player = AudioStreamPlayer.new()
			player.bus = "SFX"
			fw_root.add_child(player)
			players.append(player)
		else:
			return # too many at once: this one is lost in the noise anyway
	player.stream = stream
	player.pitch_scale = pitch
	var unit = 30.0 if name.begins_with("boom") or name.begins_with("crackle") else 10.0
	player.set_meta("fw_sound", [pos, db, unit])
	player.volume_db = _distance_db(pos, db, unit)
	player.play()


# loudness from the distance between the sound and this player's camera only: full (db) within `unit` meters, then
# 6 dB quieter for every doubling of the distance (like real sound), at most +3 dB, fading out to silence at
# SOUND_MAX_DISTANCE. The preview plays its sounds a bit quieter and with no distance.
const SOUND_MAX_DISTANCE = 450.0


func _distance_db(pos, db, unit):
	if preview_root != null:
		return db - 8.0
	var cam = _camera()
	if cam == null:
		return db
	var dist = cam.global_transform.origin.distance_to(pos)
	var v = db + 20.0 * log(unit / max(dist, 0.1)) / log(10.0)
	v = min(v, db + 3.0)
	if dist > SOUND_MAX_DISTANCE * 0.8:
		v -= 60.0 * clamp((dist - SOUND_MAX_DISTANCE * 0.8) / (SOUND_MAX_DISTANCE * 0.2), 0.0, 1.0)
	return max(v, -80.0)


# the camera moves while a sound plays: keep each playing sound's loudness right for where it is now
func _update_sound_volumes():
	for p in players:
		if is_instance_valid(p) and p.playing and p.has_meta("fw_sound"):
			var m = p.get_meta("fw_sound")
			p.volume_db = _distance_db(m[0], m[1], m[2])


func _stream(name):
	if res.has("sound_" + name):
		return res["sound_" + name]
	var samples = _samples(name)
	if samples == null:
		return null
	var stream = to_stream(samples)
	res["sound_" + name] = stream
	return stream


# the samples of a sound by name (static: also runs on the warm-up thread)
static func _samples(name):
	match name:
		"boom0": return make_boom(0)
		"boom1": return make_boom(1)
		"boom2": return make_boom(2)
		"crackle0": return make_crackle(0)
		"crackle1": return make_crackle(1)
		"crackle2": return make_crackle(2)
		"whistle0": return make_whistle(0)
		"whistle1": return make_whistle(1)
		"whistle2": return make_whistle(2)
		"launch": return make_launch()
	return null


static func to_stream(samples):
	var peak = 0.0001
	for v in samples:
		peak = max(peak, abs(v))
	var scale = 0.9 / peak
	var buf = StreamPeerBuffer.new()
	for v in samples:
		buf.put_16(int(clamp(v * scale, -1.0, 1.0) * 32767.0))
	var stream = AudioStreamSample.new()
	stream.format = AudioStreamSample.FORMAT_16_BITS
	stream.mix_rate = SOUND_RATE
	stream.stereo = false
	stream.data = buf.data_array
	return stream


# The boom, built to match a real recording (4 bursts, measured 2026-12-15): most energy at 150-500 Hz, a snap and a
# 0.6-2.5 kHz crack in the first ~30 ms, near full level for 20 ms, a body held to ~0.1 s, -23 dB by 0.4 s, then a low
# rumble tail to ~1.5 s, and one soft dark echo 0.34-0.48 s in (Fayt: "those echoes are too hard ... only have one
# echo"; approved 2026-12-15). Prototype: tests/boom.py in the sandbox, same code line for line.
const BOOM_ENV = [[0.0, 0.0], [0.02, -1.0], [0.05, -8.0], [0.10, -8.0], [0.15, -10.5], [0.22, -12.0], [0.30, -17.5],
	[0.40, -23.0], [0.60, -28.0], [0.80, -31.5], [1.00, -31.0], [1.20, -33.5], [1.50, -37.0], [1.85, -60.0]]
const BOOM_VARIANTS = 3


static func _lp(hz):
	return 1.0 - exp(-TAU * hz / SOUND_RATE)


static func make_boom(variant = 0):
	var rng = RandomNumberGenerator.new()
	rng.seed = 4242 + variant * 7919
	var n = int(SOUND_RATE * 1.9)
	var out = []
	out.resize(n)
	var b_lo = 0.0
	var b_lo2 = 0.0
	var b_lo3 = 0.0
	var b_hi = 0.0
	var b_hi2 = 0.0
	var c_lp = 0.0
	var c_lp2 = 0.0
	var c_lp3 = 0.0
	var c_hp = 0.0
	var r1 = 0.0
	var r2 = 0.0
	var r_hp = 0.0
	var flut = 0.0
	var a_body_lo = _lp(470.0)
	var a_body_hi = _lp(125.0)
	var a_rum = _lp(150.0)
	var a_rum_hp = _lp(62.0)
	var a_flut = _lp(14.0)
	var a_crack_lp = _lp(2300.0)
	var a_crack_hp = _lp(600.0)
	var crack_tau = 0.009 * rng.randf_range(0.8, 1.2)
	var echo_t = rng.randf_range(0.34, 0.48)
	var echo_amp = db2linear(rng.randf_range(-21.0, -18.0))
	var echo_tau = rng.randf_range(0.07, 0.1)
	var snap_tau = 0.0016
	var k = 0
	var sat = tanh(1.6)
	var peak = 0.0001
	for i in range(n):
		var t = float(i) / SOUND_RATE
		var w = rng.randf_range(-1.0, 1.0)
		# body: a band around 130-450 Hz
		b_lo += (w - b_lo) * a_body_lo
		b_lo2 += (b_lo - b_lo2) * a_body_lo
		b_lo3 += (b_lo2 - b_lo3) * a_body_lo
		b_hi += (b_lo3 - b_hi) * a_body_hi
		b_hi2 += ((b_lo3 - b_hi) - b_hi2) * a_body_hi
		var body = ((b_lo3 - b_hi) - b_hi2) * 7.5
		# crack: a 600-2500 Hz band, gone in ~30 ms
		c_lp += (w - c_lp) * a_crack_lp
		c_lp2 += (c_lp - c_lp2) * a_crack_lp
		c_lp3 += (c_lp2 - c_lp3) * a_crack_lp
		c_hp += (c_lp3 - c_hp) * a_crack_hp
		var band = (c_lp3 - c_hp) * 1.3
		var crack = band * 0.9 * exp(-t / crack_tau)
		var air = band * 0.22 + (w - c_lp) * 0.012
		# rumble: 60-150 Hz, more of it as the tail goes on
		r1 += (w - r1) * a_rum
		r2 += (r1 - r2) * a_rum
		r_hp += (r2 - r_hp) * a_rum_hp
		var rumble = (r2 - r_hp) * 4.6 * min(1.0, 0.12 + t * 1.8)
		# the tail flutters (the sound rolling round the hills)
		flut += (rng.randf_range(-1.0, 1.0) - flut) * a_flut
		var flutter = 1.0 + flut * 2.2 * min(1.0, t * 3.0)
		while k < BOOM_ENV.size() - 2 and t > BOOM_ENV[k + 1][0]:
			k += 1
		var e = -80.0
		if t <= BOOM_ENV[BOOM_ENV.size() - 1][0]:
			var a = BOOM_ENV[k]
			var b = BOOM_ENV[k + 1]
			e = a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0])
		var amp = db2linear(e)
		var echo = 0.0
		if t >= echo_t and t < echo_t + 0.5:
			var u = t - echo_t
			echo = (band * 0.12 + body * 0.9) * echo_amp * min(1.0, u / 0.025) * exp(-u / echo_tau)
		var snap = (c_lp2 + w * 0.02) * exp(-t / snap_tau)
		var v = tanh(((body * flutter + rumble + air) * amp + crack + echo + snap) * 1.6) / sat
		out[i] = v
		peak = max(peak, abs(v))
	for i in range(n):
		out[i] = out[i] * 0.95 / peak
	return out


# The crackle (approved 2026-12-15, "version B is pretty good"): the original timing and click, every pop its own
# size (small = short and bright, big = deeper with a longer thump), a sharp snap at each start, no saturation, and a
# faint outdoor ring (4 damped echoes at 31/47/72/113 ms). Prototype: tools/firework_crackle_prototype.py.
const CRACKLE_VARIANTS = 3
const CRACKLE_ECHOES = [[0.031, 0.42, 0.35], [0.0473, 0.4, 0.3], [0.0719, 0.36, 0.25], [0.113, 0.3, 0.2]]
const CRACKLE_SPACE = 0.45


static func make_crackle(variant = 0):
	var rng = RandomNumberGenerator.new()
	rng.seed = 777 + variant
	var n = int(SOUND_RATE * 1.9)
	var out = []
	out.resize(n)
	for i in range(n):
		out[i] = 0.0
	var t = 0.0
	while t < 1.7:
		var start = int(t * SOUND_RATE)
		var amp = rng.randf_range(0.3, 1.0) * (1.0 - t / 1.8)
		var size = rng.randf()
		# the snap, then the original click (high-passed noise)
		if start + 1 < n:
			var sgn = 1.0 if rng.randf() < 0.5 else -1.0
			out[start] += sgn * amp * 0.9
			out[start + 1] -= sgn * amp * 0.45
		var length = int(rng.randf_range(0.0015, 0.005) * SOUND_RATE)
		var last = 0.0
		for k in range(length):
			if start + k >= n:
				break
			var v = rng.randf_range(-1.0, 1.0)
			out[start + k] += (v - last) * amp * 0.8 * pow(1.0 - float(k) / length, 1.3)
			last = v
		# the body and a low thump, their range and length set by the pop's size
		var a_lo = _lp(3600.0 - 2400.0 * size)
		var a_hi = _lp(260.0 - 170.0 * size)
		var tau = (0.003 + 0.009 * size) * SOUND_RATE * rng.randf_range(0.8, 1.25)
		var gain = 4.0 + 4.5 * size
		var b_lo = _lp((420.0 - 220.0 * size) * rng.randf_range(0.85, 1.15))
		var b_hi = _lp(110.0 - 50.0 * size)
		var t_tau = (0.005 + 0.011 * size) * SOUND_RATE * rng.randf_range(0.8, 1.25)
		var t_gain = (3.0 + 7.0 * size) * rng.randf_range(0.7, 1.2)
		var lo = 0.0
		var hi = 0.0
		var q1 = 0.0
		var q2 = 0.0
		var qh = 0.0
		for k in range(int(max(tau, t_tau) * 6)):
			var j = start + k
			if j >= n:
				break
			var w = rng.randf_range(-1.0, 1.0)
			lo += (w - lo) * a_lo
			hi += (lo - hi) * a_hi
			q1 += (w - q1) * b_lo
			q2 += (q1 - q2) * b_lo
			qh += (q2 - qh) * b_hi
			out[j] += amp * ((lo - hi) * gain * exp(-k / tau) + (q2 - qh) * t_gain * exp(-k / t_tau))
		t += rng.randf_range(0.004, 0.03) * (1.0 + t * 1.5)
	# the faint outdoor ring: damped echoes of the pops
	var wet = []
	wet.resize(n)
	for i in range(n):
		wet[i] = 0.0
	for echo in CRACKLE_ECHOES:
		var d = int(echo[0] * SOUND_RATE)
		var fb = echo[1]
		var dc = echo[2]
		var buf = []
		buf.resize(n)
		var damp = 0.0
		for i in range(n):
			var x = out[i]
			if i >= d:
				damp += (buf[i - d] - damp) * dc
				x += damp * fb
			buf[i] = x
			wet[i] += x - out[i]
	var peak = 0.0001
	for i in range(n):
		out[i] = out[i] + wet[i] * CRACKLE_SPACE
		peak = max(peak, abs(out[i]))
	for i in range(n):
		out[i] = out[i] * 0.95 / peak
	return out


# The whistle (approved 2026-12-15, "thats actually pretty good"), shaped after Fayt's second recording: falls from
# ~3.9 kHz to ~3.1 kHz in half a second then holds, no vibrato (only a tiny unsteadiness), a rich tone (2nd and 3rd
# overtones that shift as it plays), breathy at first and purer later, a light short room reverb, the same volume
# throughout, then it stops suddenly; two echoes of its last stretch within a second (the first right at the stop at
# half volume, a bounce ~0.33 s later ~11 dB quieter and darker, both fading, slightly blurred).
# Prototype: tools/firework_whistle_prototype.py.
const WHISTLE_VARIANTS = 3
const WHISTLE_ROOM = [[0.0113, 0.3, 0.5], [0.0179, 0.28, 0.45], [0.0261, 0.25, 0.4], [0.0377, 0.22, 0.35]]
const WHISTLE_BLUR = [[0.019, 0.4], [0.031, 0.35], [0.047, 0.3]]


# damped feedback echoes of `src` (a comb per delay), the echoes only
static func _combs(src, delays, with_damp):
	var n = src.size()
	var wet = []
	wet.resize(n)
	for i in range(n):
		wet[i] = 0.0
	for e in delays:
		var d = int(e[0] * SOUND_RATE)
		var fb = e[1]
		var dc = e[2] if with_damp else 1.0  # without damping: plain repeats
		var buf = []
		buf.resize(n)
		var damp = 0.0
		for i in range(n):
			var x = src[i]
			if i >= d:
				damp += (buf[i - d] - damp) * dc
				x += damp * fb
			buf[i] = x
			wet[i] += x - src[i]
	return wet


static func make_whistle(variant = 0):
	var rng = RandomNumberGenerator.new()
	rng.seed = 99 + variant
	var n = int(SOUND_RATE * 2.4)
	var out = []
	out.resize(n)
	for i in range(n):
		out[i] = 0.0
	var f_end = 3130.0 * rng.randf_range(0.95, 1.05)
	var f_start = f_end + 850.0 * rng.randf_range(0.9, 1.12)
	var hold = 1.15 * rng.randf_range(0.92, 1.08)
	var cut = int(hold * SOUND_RATE)
	var phase = 0.0
	var h2_mod = 0.0
	var h3_mod = 0.0
	var a_hmod = _lp(5.0)
	var drift = 0.0
	var a_drift = _lp(3.0)
	var y1 = 0.0
	var y2 = 0.0
	var h_lp = 0.0
	var a_hiss = _lp(7000.0)
	for i in range(cut):
		var t = float(i) / SOUND_RATE
		drift += (rng.randf_range(-1.0, 1.0) - drift) * a_drift
		var f = f_end + (f_start - f_end) * exp(-t / 0.21) + 18.0 * drift * min(1.0, t / 0.4)
		phase += TAU * f / SOUND_RATE
		h2_mod += (rng.randf_range(-1.0, 1.0) - h2_mod) * a_hmod
		h3_mod += (rng.randf_range(-1.0, 1.0) - h3_mod) * a_hmod
		var tone = sin(phase) + 0.3 * (1.0 + 2.2 * h2_mod) * sin(2.0 * phase + 0.7) + 0.12 * (1.0 + 2.2 * h3_mod) * sin(3.0 * phase + 1.9)
		# breath: noise through a resonator that follows the pitch, strong at first and fading
		var r = 0.985
		var c = 2.0 * r * cos(TAU * f / SOUND_RATE)
		var w = rng.randf_range(-1.0, 1.0)
		var y = w + c * y1 - r * r * y2
		y2 = y1
		y1 = y
		var airy = 0.15 + 0.85 * exp(-t / 0.35)
		var breath = y * 0.014 * (1.0 + 12.0 * airy)
		h_lp += (w - h_lp) * a_hiss
		var hiss = h_lp * 0.04 * (0.5 + 1.5 * airy)
		var env = min(1.0, t / 0.04) * clamp((hold - t) / 0.008, 0.0, 1.0)
		out[i] = env * (tone * 0.55 + breath + hiss)
	# the light, short room reverb over the whistle
	var room = _combs(out, WHISTLE_ROOM, true)
	for i in range(n):
		out[i] += room[i] * 0.3
	# two echoes of its last stretch: right at the stop (half volume, clear), then a darker bounce
	var seg_len = int(0.55 * SOUND_RATE)
	var tail = out.slice(cut - seg_len, cut - 1)
	var bounce_t = 0.0
	var gain_db = -6.0
	var cutoff = 9000.0
	for b in range(2):
		var start = cut + int(bounce_t * SOUND_RATE)
		var a_lp = _lp(cutoff)
		var lp = 0.0
		var g = db2linear(gain_db)
		var fade = (0.01 if b == 0 else 0.12) * SOUND_RATE
		for k in range(seg_len):
			var j = start + k
			if j >= n:
				break
			lp += (tail[k] - lp) * a_lp
			out[j] += lp * g * min(1.0, k / fade) * exp(-k / (0.2 * SOUND_RATE)) * min(1.0, (seg_len - k) / (0.06 * SOUND_RATE))
		bounce_t += rng.randf_range(0.3, 0.36)
		gain_db -= rng.randf_range(10.0, 12.0)
		cutoff = 2600.0 if b == 0 else cutoff * 0.7
	# blur the echoes a little (not the whistle)
	var echoes = []
	echoes.resize(n)
	for i in range(n):
		echoes[i] = out[i] if i > cut else 0.0
	var blur = _combs(echoes, WHISTLE_BLUR, false)
	var peak = 0.0001
	for i in range(n):
		if i >= cut:
			out[i] += blur[i] * 0.5
		peak = max(peak, abs(out[i]))
	for i in range(n):
		out[i] = out[i] * 0.95 / peak
	return out


# the thump and whoosh of the rocket leaving
static func make_launch():
	var rng = RandomNumberGenerator.new()
	rng.seed = 5
	var n = int(SOUND_RATE * 0.5)
	var out = []
	out.resize(n)
	var band = 0.0
	var phase = 0.0
	for i in range(n):
		var t = float(i) / SOUND_RATE
		var noise = rng.randf_range(-1.0, 1.0)
		band += (noise - band) * 0.25
		phase += TAU * (70.0 + 60.0 * exp(-t * 25.0)) / SOUND_RATE
		out[i] = sin(phase) * exp(-t * 18.0) + band * exp(-t * 7.0) * min(t * 40.0, 1.0) * 0.8
	return out
