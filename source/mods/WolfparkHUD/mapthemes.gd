extends Node

# Map themes: seasonal decorations (Christmas trees, snowmen, presents, candy canes) and snowfall that the server's
# "Map Themes" plugin asks for. Only players with this mod see them; they are built in this game only, put on the main
# island's zone (so they hide with it, like the game's own props) and have no collision.
#
# The server says it has map themes with the lobby data wp_map = 1. Then we say hello with "!wpmap <revision>" (hidden,
# quiet on the server) and it answers with chat lines sent only to us, which are taken out of the chat before anyone sees
# them:  wpm:<revision>:<part>:<parts>:<theme>:<snow>:<items>   items = kind,x,y,z,rotation,size;...
# (x y z in tenths of a meter, rotation in degrees, size in percent). Nothing goes into the Steam lobby data per player.

const HELLO_DELAY_MS = 3000
const HELLO_EVERY_MS = 300000
const PART_TIMEOUT_MS = 25000
const MAX_ITEMS = 300
const KIND_TREE = 1
const KIND_SNOWMAN = 2
const KIND_PRESENT = 3
const KIND_CANDYCANE = 4
const GROUND_MASK = 1 # the map's own collision layer (players are on 8)

var hud = null # the main WolfparkHUD node: active, steam, _send_hidden

var map_on = false
var hello_at = 0
var revision = 0 # what we have
var pending_rev = -1
var pending_parts = {}
var pending_count = 0
var pending_since = 0
var theme = 0 # 0 off, 1 winter, 2 christmas
var snow = false
var items = [] # [kind, Vector3, rotation degrees, size percent]
var dirty = false

var root = null # Spatial under the main zone holding the decorations
var snow_node = null
var snow_moved_once = false
var zone_node = null
var res = {} # meshes and materials made here, freed with this node
var poll_timer = 0.0


func _exit_tree():
	_clear()
	res = {}


func _process(delta):
	poll_timer += delta
	if poll_timer < 0.5:
		return
	poll_timer = 0.0
	_poll()


func _poll():
	var lobby = _lobby()
	var on = lobby > 0 and hud != null and hud.active and str(hud.steam.getLobbyData(lobby, "wp_map")) == "1"
	var now = OS.get_ticks_msec()
	if not on:
		if map_on:
			map_on = false
			_forget()
		return
	if not map_on:
		map_on = true
		revision = 0
		hello_at = now + HELLO_DELAY_MS
	# a list that did not arrive complete: ask for all of it again
	if pending_rev != -1 and now - pending_since > PART_TIMEOUT_MS:
		pending_rev = -1
		pending_parts = {}
		revision = 0
		hello_at = now
	if now >= hello_at:
		if hud._send_hidden("!wpmap " + str(revision)):
			hello_at = now + HELLO_EVERY_MS
		else:
			hello_at = now + 3000


func _lobby():
	var net = get_node_or_null("/root/Network")
	if net == null or hud == null or hud.steam == null or net.PLAYING_OFFLINE:
		return 0
	return int(net.STEAM_LOBBY_ID)


func _forget():
	revision = 0
	pending_rev = -1
	pending_parts = {}
	theme = 0
	snow = false
	items = []
	dirty = true


# --- the chat lines ---

# takes every map line out of the chat; true when it took one
func capture(lines):
	var took = false
	var i = lines.size() - 1
	while i >= 0:
		var line = str(lines[i])
		# a player's line always carries their coloured name, so a player can't fake one of these
		if line.find("[color=") == -1:
			var body = line.strip_edges()
			if body.begins_with("wpm:"):
				lines.remove(i)
				took = true
				_take_line(body)
		i -= 1
	return took


func _take_line(body):
	var parts = body.split(":", true)
	if parts.size() < 7:
		return
	for k in range(1, 6):
		if not parts[k].is_valid_integer():
			return
	var rev = int(parts[1])
	var part = int(parts[2])
	var count = int(parts[3])
	if count < 1 or count > 40 or part < 1 or part > count:
		return
	if rev == revision and pending_rev == -1:
		return # already have it
	if rev != pending_rev:
		pending_rev = rev
		pending_parts = {}
		pending_count = count
		pending_since = OS.get_ticks_msec()
	pending_parts[part] = parts[6]
	if pending_parts.size() < pending_count:
		return
	var all = []
	for k in range(1, pending_count + 1):
		if pending_parts.has(k) and pending_parts[k] != "":
			all.append(pending_parts[k])
	revision = rev
	pending_rev = -1
	pending_parts = {}
	theme = int(clamp(int(parts[4]), 0, 2))
	snow = parts[5] == "1"
	items = parse_items(PoolStringArray(all).join(";"))
	dirty = true


static func parse_items(text):
	var list = []
	for entry in text.split(";", false):
		var f = entry.split(",")
		if f.size() < 6:
			continue
		var ok = true
		for v in f:
			if not v.is_valid_integer():
				ok = false
		if not ok:
			continue
		var kind = int(f[0])
		if kind < KIND_TREE or kind > KIND_CANDYCANE:
			continue
		var pos = Vector3(int(f[1]), int(f[2]), int(f[3])) / 10.0
		list.append([kind, pos, int(f[4]) % 360, int(clamp(int(f[5]), 25, 300))])
		if list.size() >= MAX_ITEMS:
			break
	return list


# --- in the world ---

func _physics_process(_delta):
	var want = map_on and theme != 0
	var zone = _zone() if want else null
	if zone == null:
		if root != null or snow_node != null:
			_clear()
		return
	if dirty or root == null or not is_instance_valid(root) or root.get_parent() != zone:
		dirty = false
		_build(zone)
	_follow_snow()


func _zone():
	if zone_node != null and is_instance_valid(zone_node) and zone_node.is_inside_tree():
		return zone_node
	zone_node = null
	var scene = get_tree().current_scene
	if scene == null:
		return null
	var zones = scene.find_node("zones", true, false)
	if zones == null:
		return null
	zone_node = zones.get_node_or_null("main_zone")
	return zone_node


func _clear():
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	if snow_node != null and is_instance_valid(snow_node):
		snow_node.queue_free()
	snow_node = null


func _build(zone):
	_clear()
	root = Spatial.new()
	root.name = "WolfparkMapThemes"
	zone.add_child(root)
	var space = root.get_world().direct_space_state
	var shadow_scene = load("res://Scenes/Map/Props/prop_shadow.tscn")
	for item in items:
		var kind = item[0]
		var pos = item[1]
		var size = item[3] / 100.0
		var node = MeshInstance.new()
		node.mesh = _mesh(kind, _variant(pos))
		root.add_child(node)
		var ground = _ground(space, pos)
		node.global_transform = Transform(Basis(Vector3.UP, deg2rad(item[2])).scaled(Vector3.ONE * size), ground)
		if shadow_scene != null:
			var shadow = shadow_scene.instance()
			shadow.scale = Vector3.ONE * _shadow_size(kind)
			shadow.translation = Vector3(0, 0.05, 0)
			node.add_child(shadow)
	if snow:
		snow_node = _make_snow()
		snow_moved_once = false
		zone.add_child(snow_node)


# the decoration stands on the ground under (or just above) where the admin stood
func _ground(space, pos):
	if space == null:
		return pos
	var hit = space.intersect_ray(pos + Vector3(0, 1.5, 0), pos - Vector3(0, 3.0, 0), [], GROUND_MASK)
	if hit.empty():
		return pos
	return hit.position


func _variant(pos):
	return int(abs(floor(pos.x * 7.0 + pos.z * 13.0))) % 4


func _shadow_size(kind):
	match kind:
		KIND_TREE: return 3.2
		KIND_SNOWMAN: return 1.3
		KIND_PRESENT: return 1.0
	return 0.5


# --- snow ---

func _make_snow():
	var p = CPUParticles.new()
	p.name = "WolfparkSnow"
	p.amount = 1100
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.local_coords = false
	p.emission_shape = CPUParticles.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(15, 1, 15)
	p.direction = Vector3(0, -1, 0)
	p.spread = 12.0
	p.gravity = Vector3(0.25, -0.6, 0.1)
	p.initial_velocity = 1.6
	p.initial_velocity_random = 0.4
	p.scale_amount = 1.0
	p.scale_amount_random = 0.6
	var quad = QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var mat = SpatialMaterial.new()
	mat.flags_unshaded = true
	mat.flags_transparent = true
	mat.params_billboard_mode = SpatialMaterial.BILLBOARD_PARTICLES
	mat.albedo_color = Color(1, 1, 1, 0.85)
	quad.material = mat
	p.mesh = quad
	res["snow_mesh"] = quad
	return p


func _follow_snow():
	if snow_node == null or not is_instance_valid(snow_node):
		return
	var camera = get_viewport().get_camera()
	if camera == null:
		return
	# moved only when the camera has gone a few meters: the flakes live in the world, and an emitter whose transform is
	# set every frame drew nothing at all (seen in Godot 3.5 renders)
	var want = camera.global_transform.origin + Vector3(0, 12, 0)
	var now = snow_node.global_transform.origin
	if snow_moved_once and Vector2(want.x - now.x, want.z - now.z).length() < 4.0 and abs(want.y - now.y) < 4.0:
		return
	var jump = not snow_moved_once or want.distance_to(now) > 15.0
	snow_moved_once = true
	snow_node.global_transform = Transform(Basis(), want)
	if jump:
		snow_node.restart() # a teleport (arriving, leaving a building): fill the air at once instead of waiting for it to fall


# --- the decorations, built from simple shapes into one mesh each (a few draw calls per decoration) ---

func _mat(key):
	if res.has("m_" + key):
		return res["m_" + key]
	var m = null
	match key:
		"green": m = load("res://Assets/Materials/dark_green.tres")
		"trunk": m = load("res://Assets/Materials/dark_brown_alt.tres")
		"black": m = load("res://Assets/Materials/dark_darker.tres")
		"orange": m = load("res://Assets/Materials/orange.tres")
	if m == null:
		m = SpatialMaterial.new()
		m.roughness = 1.0
		var colors = {
			"green": Color(0.12, 0.36, 0.18), "trunk": Color(0.27, 0.11, 0.04), "black": Color(0.06, 0.06, 0.07),
			"orange": Color(0.95, 0.45, 0.08), "snow": Color(0.95, 0.97, 1.0), "red": Color(0.8, 0.07, 0.09),
			"gold": Color(1.0, 0.78, 0.2), "blue": Color(0.2, 0.45, 0.95), "white": Color(1, 1, 1),
			"purple": Color(0.55, 0.25, 0.8), "pgreen": Color(0.15, 0.6, 0.3), "cane_white": Color(0.98, 0.97, 0.95),
		}
		m.albedo_color = colors.get(key, Color(1, 0, 1))
		# ornaments, the star and the bow glow a little at night
		if key in ["red", "gold", "blue", "white"]:
			m.emission_enabled = true
			m.emission = m.albedo_color
			m.emission_energy = 0.55
	res["m_" + key] = m
	return m


func _mesh(kind, variant):
	var key = "mesh_" + str(kind) + "_" + str(variant if kind == KIND_PRESENT else 0)
	if res.has(key):
		return res[key]
	var parts = {} # material key -> SurfaceTool
	match kind:
		KIND_TREE: _tree(parts)
		KIND_SNOWMAN: _snowman(parts)
		KIND_PRESENT: _present(parts, variant)
		KIND_CANDYCANE: _candycane(parts)
	var mesh = ArrayMesh.new()
	for mat_key in parts.keys():
		var st = parts[mat_key]
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mat(mat_key))
	res[key] = mesh
	return mesh


func _add(parts, mat_key, prim, xform):
	if not parts.has(mat_key):
		var st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		parts[mat_key] = st
	var arrays = prim.get_mesh_arrays()
	var verts = arrays[Mesh.ARRAY_VERTEX]
	var index = arrays[Mesh.ARRAY_INDEX]
	var st = parts[mat_key]
	if index != null and index.size() > 0:
		for i in index:
			st.add_vertex(xform.xform(verts[i]))
	else:
		for v in verts:
			st.add_vertex(xform.xform(v))


func _cone(bottom, height, segments = 12):
	var c = CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return c


func _cyl(top, bottom, height, segments = 10):
	var c = CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return c


func _ball(radius, segments = 10, rings = 6):
	var s = SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segments
	s.rings = rings
	return s


func _box(size):
	var b = CubeMesh.new()
	b.size = size
	return b


func _at(x, y, z):
	return Transform(Basis(), Vector3(x, y, z))


# a Christmas tree about 3.4 m tall at 100 %: trunk, three cones, ornaments, a star
func _tree(parts):
	_add(parts, "trunk", _cyl(0.17, 0.22, 0.6), _at(0, 0.3, 0))
	var layers = [[1.35, 1.5, 0.45], [1.05, 1.3, 1.25], [0.72, 1.1, 1.95]] # bottom radius, height, base height
	var colors = ["red", "gold", "blue", "white"]
	var n = 0
	for layer in layers:
		var r = layer[0]
		var h = layer[1]
		var y0 = layer[2]
		_add(parts, "green", _cone(r, h, 14), _at(0, y0 + h / 2.0, 0))
		# ornaments around the lower part of each cone, just outside its surface
		var count = int(round(r * 7))
		for i in range(count):
			var a = TAU * (float(i) + 0.5 * (n % 2)) / count
			var t = 0.18
			var rr = r * (1.0 - t) + 0.04
			_add(parts, colors[(i + n) % colors.size()], _ball(0.085, 8, 4), _at(cos(a) * rr, y0 + h * t, sin(a) * rr))
		n += 1
	# the star: five points around a small ball, facing +Z and -Z alike
	var top = 1.95 + 1.1 + 0.12
	_add(parts, "gold", _ball(0.1, 8, 4), _at(0, top, 0))
	for i in range(5):
		var a = TAU * i / 5.0
		var basis = Basis(Vector3(0, 0, 1), a)
		var tip = basis.xform(Vector3(0, 0.14, 0))
		_add(parts, "gold", _cone(0.07, 0.24, 4), Transform(basis, Vector3(0, top, 0) + tip))


# a snowman about 2.2 m tall at 100 %, looking along +Z (towards the admin who placed it)
func _snowman(parts):
	_add(parts, "snow", _ball(0.5, 14, 8), _at(0, 0.46, 0))
	_add(parts, "snow", _ball(0.37, 12, 7), _at(0, 1.12, 0))
	_add(parts, "snow", _ball(0.27, 12, 7), _at(0, 1.6, 0))
	_add(parts, "black", _ball(0.04, 6, 3), _at(-0.09, 1.67, 0.235))
	_add(parts, "black", _ball(0.04, 6, 3), _at(0.09, 1.67, 0.235))
	_add(parts, "orange", _cone(0.045, 0.26, 6), Transform(Basis(Vector3(1, 0, 0), PI / 2), Vector3(0, 1.6, 0.37)))
	for y in [0.98, 1.13, 1.28]:
		var dz = sqrt(max(0.0, 0.37 * 0.37 - pow(y - 1.12, 2))) + 0.01
		_add(parts, "black", _ball(0.045, 6, 3), _at(0, y, dz))
	_add(parts, "red", _cyl(0.27, 0.3, 0.09, 14), _at(0, 1.37, 0))
	_add(parts, "black", _cyl(0.3, 0.3, 0.04, 14), _at(0, 1.84, 0))
	_add(parts, "black", _cyl(0.19, 0.2, 0.32, 14), _at(0, 2.02, 0))


# a present about 0.65 m at 100 %; the box color depends on where it stands
func _present(parts, variant):
	var color = ["red", "blue", "pgreen", "purple"][variant % 4]
	var ribbon = "gold" if variant % 2 == 0 else "white"
	_add(parts, color, _box(Vector3(0.6, 0.55, 0.6)), _at(0, 0.275, 0))
	_add(parts, ribbon, _box(Vector3(0.62, 0.57, 0.1)), _at(0, 0.275, 0))
	_add(parts, ribbon, _box(Vector3(0.1, 0.57, 0.62)), _at(0, 0.275, 0))
	for side in [-1, 1]:
		var basis = Basis(Vector3(0, 0, 1), side * 0.6)
		_add(parts, ribbon, _box(Vector3(0.2, 0.09, 0.09)), Transform(basis, Vector3(side * 0.09, 0.6, 0)))


# a candy cane about 1.4 m at 100 %: red and white bands, the hook bending towards +X
func _candycane(parts):
	var band = 0.13
	var r = 0.055
	var y = 0.0
	var i = 0
	while y < 1.1:
		_add(parts, "red" if i % 2 == 0 else "cane_white", _cyl(r, r, band, 10), _at(0, y + band / 2.0, 0))
		y += band
		i += 1
	var bend = 0.17
	for k in range(7):
		var a = PI * (k + 0.5) / 7.0
		var basis = Basis(Vector3(0, 0, 1), -a)
		var center = Vector3(bend - cos(a) * bend, y + sin(a) * bend, 0)
		_add(parts, "red" if (i + k) % 2 == 0 else "cane_white", _cyl(r, r, band * 0.95, 10), Transform(basis, center))
