extends Node

# Map themes: seasonal decorations (Christmas trees, snowmen, presents, candy canes) and snowfall that the server's
# "Map Themes" plugin asks for. Only players with this mod see them; they are built in this game only, put on the main
# island's zone (so they hide with it, like the game's own props) and have no collision.
#
# The server says it has map themes with the lobby data wp_map = 1. Then we say hello with "!wpmap <revision>" (hidden,
# quiet on the server) and it answers with chat lines sent only to us, which are taken out of the chat before anyone sees
# them:  wpm:<revision>:<part>:<parts>:<theme>:<snow>:<items>   items = kind,x,y,z,rotation,size;...
# (x y z in tenths of a meter, rotation in degrees, size in percent). Nothing goes into the Steam lobby data per player.
# Fireworks launchers are kind 5 with two more fields, ,id,settings (settings = numbers joined by '.', which older HUDs
# can't read and so skip), and are shown whatever the theme. Fireworks shows come as wpk: lines (fireworks.gd); the hello
# says "!wpmap <revision> 2" so the server knows this HUD takes them.

const HELLO_DELAY_MS = 3000
const HELLO_EVERY_MS = 300000
const PART_TIMEOUT_MS = 25000
const MAX_ITEMS = 300
const KIND_TREE = 1
const KIND_SNOWMAN = 2
const KIND_PRESENT = 3
const KIND_CANDYCANE = 4
const KIND_LAUNCHER = 5
const LAUNCHER_TOP = 0.95 # where the rockets leave the launcher, at 100 %
const LAUNCHER_REACH = 2.6 # how near an admin must stand to open a launcher's menu
const MAP_PROTOCOL = 7 # 2: knows fireworks, 3: takes the catch-up part of a show line, 4: the wpn: line (all themes), 5: exact grid launchers, 6: exact spot on the ground, 7: a show line that replaces the show that is going
const PARTICLE_NAMES = ["none", "leaves", "petals", "confetti", "fireflies", "hearts", "embers"]
const FireworksScript = preload("res://mods/WolfparkHUD/fireworks.gd")
const GROUND_MASK = 1 # the map's own collision layer (players are on 8)

var hud = null # the main WolfparkHUD node: active, steam, _send_hidden

var map_on = false
var hello_at = 0
var revision = 0 # what we have
var pending_rev = -1
var pending_parts = {}
var pending_count = 0
var pending_since = 0
var theme = 0 # 0 off, then the server's list: winter, christmas, halloween, valentines, newyears, fourthofjuly, spring, summer, fall, easter
var snow = false # snowfall
var particles = 0 # 0 none, 1 leaves, 2 petals, 3 confetti, 4 fireflies, 5 hearts, 6 embers (PARTICLE_NAMES)
var sky_color = null # a Color to tint the sky and fog with, or null for the game's own
var cover = false # the snow blanket on every surface that faces up
var items = [] # [kind, Vector3, rotation degrees, size percent] and for launchers also [id, settings, exact place, its spot but on the ground]
var dirty = false
var local_off = false # this player turned the weather/theme off with the cloud button (saved by main.gd)

var root = null # Spatial under the main zone holding the decorations
var snow_node = null # close flakes around the camera
var snow_far = null # bigger flakes far around, so it snows across the whole map
var fw_presets = {} # the saved firework configurations (name -> settings text) the server sent (wpq: lines)
var fw_layouts = {} # the saved firework layouts (name -> number of launchers), wpl: lines
var _wpl_parts = {}
var _wpl_count = 0
var _wpq_parts = {}
var _wpq_count = 0
var particle_node = null # leaves, petals, confetti, fireflies, hearts or embers around the camera
var particle_moved_once = false
var snow_moved_once = false
var zone_node = null
var res = {} # meshes and materials made here, freed with this node
var poll_timer = 0.0
var fireworks = null # the fireworks engine (fireworks.gd)
var launcher_tops = {} # launcher id -> where its rockets leave, from the ground found when it was built


func _ready():
	fireworks = FireworksScript.new()
	fireworks.name = "Fireworks"
	fireworks.map = self
	add_child(fireworks)


func _exit_tree():
	_restore_steps()
	_clear()
	res = {}


func _process(delta):
	_process_crunch(delta)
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
		if hud._send_hidden("!wpmap " + str(revision) + " " + str(MAP_PROTOCOL)):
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
	cover = false
	particles = 0
	sky_color = null
	items = []
	dirty = true
	if fireworks != null:
		fireworks.forget()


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
			if body.begins_with("wpm:") or body.begins_with("wpn:"):
				lines.remove(i)
				took = true
				_take_line(body)
			elif body.begins_with("wpl:"):
				lines.remove(i)
				took = true
				_take_layouts(body)
			elif body.begins_with("wpg:"):
				lines.remove(i)
				took = true
				if hud != null and hud.show_manager != null:
					hud.show_manager.take_line(body)
			elif body.begins_with("wpq:"):
				lines.remove(i)
				took = true
				_take_presets(body)
			elif body.begins_with("wpk:"):
				lines.remove(i)
				took = true
				if fireworks != null:
					fireworks.take_show(body) # (only remembered while it is turned off)
		i -= 1
	return took


# wpl:<part>:<parts>:<name>=<launcher count>;...  (the saved firework layouts)
func _take_layouts(body):
	var parts = body.split(":", true)
	if parts.size() < 4 or not parts[1].is_valid_integer() or not parts[2].is_valid_integer():
		return
	var part = int(parts[1])
	var count = int(parts[2])
	if count < 1 or count > 10 or part < 1 or part > count:
		return
	if _wpl_count != count:
		_wpl_parts = {}
	_wpl_count = count
	_wpl_parts[part] = parts[3]
	if _wpl_parts.size() < count:
		return
	var found = {}
	for k in range(1, count + 1):
		if not _wpl_parts.has(k):
			return
		for entry in _wpl_parts[k].split(";", false):
			var kv = entry.split("=", true)
			if kv.size() == 2 and kv[0] != "" and kv[1].is_valid_integer() and found.size() < 40:
				found[kv[0]] = int(kv[1])
	fw_layouts = found
	_wpl_parts = {}
	_wpl_count = 0


# wpq:<part>:<parts>:<name>=<settings>;<name>=<settings>...  (the saved firework configurations, sent when the menu asks)
func _take_presets(body):
	var parts = body.split(":", true)
	if parts.size() < 4 or not parts[1].is_valid_integer() or not parts[2].is_valid_integer():
		return
	var part = int(parts[1])
	var count = int(parts[2])
	if count < 1 or count > 20 or part < 1 or part > count:
		return
	# a batch of lines is read last to first, so parts can arrive in any order: only a different count starts over
	if _wpq_count != count:
		_wpq_parts = {}
	_wpq_count = count
	_wpq_parts[part] = parts[3]
	if _wpq_parts.size() < count:
		return
	var found = {}
	for k in range(1, count + 1):
		if not _wpq_parts.has(k):
			return
		for entry in _wpq_parts[k].split(";", false):
			var kv = entry.split("=", true)
			if kv.size() == 2 and kv[0] != "" and found.size() < 40:
				found[kv[0]] = kv[1]
	fw_presets = found
	_wpq_parts = {}
	_wpq_count = 0


# wpm:<rev>:<part>:<parts>:<theme>:<snow>:<items> (HUDs before 1.31.0 only read this one; the server sends it to protocol 3)
# wpn:<rev>:<part>:<parts>:<theme>:<flags>:<sky>:<items>   flags = 1 snowfall + 2 snow blanket + 4 * particles; sky = hex or 0
func _take_line(body):
	var parts = body.split(":", true)
	var modern = parts[0] == "wpn"
	var items_at = 7 if modern else 6
	if parts.size() < items_at + 1:
		return
	for k in range(1, 6):
		if not parts[k].is_valid_integer():
			return
	if modern and not (parts[6] == "0" or (parts[6].length() == 6 and parts[6].is_valid_html_color())):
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
	pending_parts[part] = parts[items_at]
	if pending_parts.size() < pending_count:
		return
	var all = []
	for k in range(1, pending_count + 1):
		if pending_parts.has(k) and pending_parts[k] != "":
			all.append(pending_parts[k])
	revision = rev
	pending_rev = -1
	pending_parts = {}
	theme = int(clamp(int(parts[4]), 0, 40))
	if modern:
		var flags = int(parts[5])
		snow = flags & 1 != 0
		cover = flags & 2 != 0
		particles = int(clamp((flags >> 2) & 15, 0, PARTICLE_NAMES.size() - 1))
		sky_color = Color(parts[6]) if parts[6] != "0" else null
	else:
		# 0 nothing, 1 snowfall, 2 snowfall and the snow blanket
		snow = int(parts[5]) >= 1
		cover = int(parts[5]) >= 2
		particles = 0
		sky_color = Color("#e9eef2") if cover else null
	items = parse_items(PoolStringArray(all).join(";"))
	dirty = true


static func parse_items(text):
	var list = []
	for entry in text.split(";", false):
		var f = entry.split(",")
		if f.size() < 6:
			continue
		var launcher = f[0] == str(KIND_LAUNCHER)
		if launcher and f.size() < 8:
			continue
		var ok = true
		for k in range(7 if launcher else f.size()):
			if not f[k].is_valid_integer():
				ok = false
		if not ok:
			continue
		var kind = int(f[0])
		if kind < KIND_TREE or kind > KIND_LAUNCHER:
			continue
		# a launcher on a show grid: hundredths of a meter and ",1" at the end, it stands exactly there (",2": on the ground there)
		var exact = launcher and f.size() > 8 and (f[8] == "1" or f[8] == "2")
		var pos = Vector3(int(f[1]), int(f[2]), int(f[3])) / (100.0 if exact else 10.0)
		var item = [kind, pos, int(f[4]) % 360, int(clamp(int(f[5]), 25, 300))]
		if launcher:
			item.append(int(f[6]))
			item.append(FireworksScript.parse_settings(f[7]))
			item.append(exact)
			item.append(exact and f[8] == "2")
		list.append(item)
		if list.size() >= MAX_ITEMS:
			break
	return list


# --- in the world ---

func set_local_off(off):
	if local_off == off:
		return
	local_off = off
	dirty = true
	if fireworks == null:
		return
	if off:
		fireworks.sleep()
	else:
		# once the launchers are built again, so the rockets leave from the right place
		get_tree().create_timer(0.3).connect("timeout", self, "_wake_fireworks")


func _wake_fireworks():
	if not local_off and fireworks != null:
		fireworks.wake()


# --- fireworks launchers ---

func has_launchers():
	for item in items:
		if item[0] == KIND_LAUNCHER:
			return true
	return false


func launcher(id):
	for item in items:
		if item[0] == KIND_LAUNCHER and item[4] == id:
			return item
	return null


func launcher_top(id):
	if launcher_tops.has(id):
		return launcher_tops[id]
	var item = launcher(id)
	if item == null:
		return Vector3.ZERO
	return item[1] + Vector3(0, LAUNCHER_TOP * item[3] / 100.0, 0)


# the launcher an admin standing here can set up, or null
func nearest_launcher(pos):
	var best = null
	var best_d = LAUNCHER_REACH
	for item in items:
		if item[0] != KIND_LAUNCHER:
			continue
		var d = Vector2(item[1].x - pos.x, item[1].z - pos.z).length()
		if d <= best_d * max(1.0, item[3] / 100.0) and abs(item[1].y - pos.y) < 4.0:
			best = item
			best_d = d
	return best


func _physics_process(_delta):
	var want = map_on and ((theme != 0 and not local_off) or has_launchers())
	var zone = _zone() if want else null
	if zone == null:
		if root != null or snow_node != null:
			_clear()
		return
	if dirty or root == null or not is_instance_valid(root) or root.get_parent() != zone:
		dirty = false
		_build(zone)
	_follow_snow()
	_follow_particles()
	if sky_color != null and _theme_shown():
		_winter_sky(true)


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
	_restore_steps()
	_remove_cover()
	_winter_sky(false)
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	if snow_node != null and is_instance_valid(snow_node):
		snow_node.queue_free()
	snow_node = null
	if snow_far != null and is_instance_valid(snow_far):
		snow_far.queue_free()
	snow_far = null
	if particle_node != null and is_instance_valid(particle_node):
		particle_node.queue_free()
	particle_node = null


# the theme itself (decorations, snow) is shown; launchers are shown either way
func _theme_shown():
	return theme != 0 and not local_off


func _build(zone):
	_clear()
	root = Spatial.new()
	root.name = "WolfparkMapThemes"
	zone.add_child(root)
	var space = root.get_world().direct_space_state
	var shadow_scene = load("res://Scenes/Map/Props/prop_shadow.tscn")
	var shown = _theme_shown()
	launcher_tops = {}
	for item in items:
		var kind = item[0]
		if kind != KIND_LAUNCHER and not shown:
			continue
		var pos = item[1]
		var size = item[3] / 100.0
		var node = MeshInstance.new()
		node.mesh = _mesh(kind, _variant(pos))
		root.add_child(node)
		var ground = pos if kind == KIND_LAUNCHER and item[6] and not item[7] else _ground(space, pos)
		if kind == KIND_LAUNCHER:
			item[1] = ground # where it really stands, for the show manager
		node.global_transform = Transform(Basis(Vector3.UP, deg2rad(item[2])).scaled(Vector3.ONE * size), ground)
		if kind == KIND_LAUNCHER:
			launcher_tops[item[4]] = ground + Vector3(0, LAUNCHER_TOP * size, 0)
		if shadow_scene != null:
			var shadow = shadow_scene.instance()
			shadow.scale = Vector3.ONE * _shadow_size(kind)
			shadow.translation = Vector3(0, 0.05, 0)
			node.add_child(shadow)
	if snow and shown:
		snow_node = _make_snow()
		snow_far = _make_snow_far()
		snow_moved_once = false
		zone.add_child(snow_node)
		zone.add_child(snow_far)
	if particles != 0 and shown:
		particle_node = _make_particles(particles)
		particle_moved_once = false
		zone.add_child(particle_node)
	if cover and shown:
		_apply_cover(zone)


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
		KIND_LAUNCHER: return 1.2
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
	quad.size = Vector2(0.11, 0.11)
	var mat = SpatialMaterial.new()
	mat.flags_unshaded = true
	mat.flags_transparent = true
	mat.params_billboard_mode = SpatialMaterial.BILLBOARD_PARTICLES
	mat.albedo_color = Color(1, 1, 1, 0.85)
	mat.albedo_texture = _flake_texture()
	quad.material = mat
	p.mesh = quad
	res["snow_mesh"] = quad
	return p


# far flakes: GPU particles (the game runs on GLES3) in a 160 m square around the camera, bigger so they still show
# at a distance. They move with the camera in 20 m steps; the flakes themselves stay where they fall.
# a soft round flake (made once): white, alpha falling off from the middle
func _flake_texture():
	if res.has("flake_texture"):
		return res["flake_texture"]
	var size = 16
	var img = Image.new()
	img.create(size, size, false, Image.FORMAT_RGBA8)
	img.lock()
	for y in range(size):
		for x in range(size):
			var d = Vector2(x + 0.5 - size / 2.0, y + 0.5 - size / 2.0).length() / (size / 2.0)
			var a = clamp(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, min(1.0, a * 1.8)))
	img.unlock()
	var tex = ImageTexture.new()
	tex.create_from_image(img, Texture.FLAG_FILTER)
	res["flake_texture"] = tex
	return tex


func _make_snow_far():
	var p = Particles.new()
	p.name = "WolfparkSnowFar"
	p.amount = 6000
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-90, -40, -90), Vector3(180, 60, 180))
	var pm = ParticlesMaterial.new()
	pm.emission_shape = ParticlesMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(80, 4, 80)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 10.0
	pm.gravity = Vector3(0.25, -0.35, 0.1)
	pm.initial_velocity = 1.5
	pm.initial_velocity_random = 0.4
	pm.scale = 1.0
	pm.scale_random = 0.5
	p.process_material = pm
	var quad = QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	var mat = SpatialMaterial.new()
	mat.flags_unshaded = true
	mat.flags_transparent = true
	mat.params_billboard_mode = SpatialMaterial.BILLBOARD_PARTICLES
	mat.albedo_color = Color(1, 1, 1, 0.8)
	mat.albedo_texture = _flake_texture()
	# these big flakes are for the distance: fade them out when they drift close to the camera (they looked like
	# big white squares right in front of it)
	mat.distance_fade_mode = SpatialMaterial.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 5.0
	mat.distance_fade_max_distance = 14.0
	quad.material = mat
	p.draw_pass_1 = quad
	res["snow_far_mesh"] = quad
	res["snow_far_process"] = pm
	return p


# --- the other particles (leaves, petals, confetti, fireflies, hearts, embers), one emitter that follows the camera ---
# [amount, lifetime, box (x, y, z extents), height above the camera, gravity, speed, spread degrees, quad size, texture,
#  color ramp (first, second, third), fade in and out, spin]
const PARTICLE_LOOKS = {
	1: [260, 9.0, Vector3(14, 1, 14), 9.0, Vector3(0.5, -0.9, 0.3), 0.4, 25.0, Vector2(0.17, 0.1), "leaf",
		[Color("#b5541b"), Color("#d99a22"), Color("#8a2f14")], false, 3.0],
	2: [260, 9.0, Vector3(14, 1, 14), 9.0, Vector3(0.4, -0.55, 0.2), 0.3, 25.0, Vector2(0.11, 0.07), "leaf",
		[Color("#ffd0e0"), Color("#ffffff"), Color("#f7a8c4")], false, 2.5],
	3: [420, 6.0, Vector3(13, 1, 13), 9.0, Vector3(0.1, -1.1, 0.1), 1.0, 30.0, Vector2(0.08, 0.05), "square",
		[Color("#ff4060"), Color("#40a0ff"), Color("#ffd23a")], false, 6.0],
	4: [70, 7.0, Vector3(12, 1.5, 12), 0.5, Vector3(0, 0.02, 0), 0.35, 180.0, Vector2(0.12, 0.12), "soft",
		[Color("#fff27a"), Color("#d8ff6a"), Color("#fff9b0")], true, 0.0],
	5: [150, 9.0, Vector3(13, 1, 13), 9.0, Vector3(0.2, -0.45, 0.1), 0.25, 20.0, Vector2(0.17, 0.17), "heart",
		[Color("#ff5f8a"), Color("#ff9ab5"), Color("#e8326a")], false, 1.0],
	6: [200, 5.0, Vector3(12, 0.5, 12), -1.5, Vector3(0.15, 0.9, 0.1), 0.5, 20.0, Vector2(0.06, 0.06), "soft",
		[Color("#ff8a1e"), Color("#ffb347"), Color("#ff4a1a")], true, 0.0],
}


func _make_particles(kind):
	var look = PARTICLE_LOOKS[kind]
	var p = CPUParticles.new()
	p.name = "WolfparkParticles"
	p.amount = look[0]
	p.lifetime = look[1]
	p.preprocess = look[1]
	p.local_coords = false
	p.emission_shape = CPUParticles.EMISSION_SHAPE_BOX
	p.emission_box_extents = look[2]
	p.direction = Vector3(0, 1, 0) if look[4].y > 0.0 else Vector3(0, -1, 0)
	p.spread = look[6]
	p.gravity = look[4]
	p.initial_velocity = look[5]
	p.initial_velocity_random = 0.5
	p.scale_amount = 1.0
	p.scale_amount_random = 0.5
	if look[11] > 0.0:
		p.angle = 0.0
		p.angle_random = 1.0
		p.angular_velocity = look[11] * 60.0
		p.angular_velocity_random = 1.0
	var ramp = Gradient.new()
	ramp.set_color(0, look[9][0])
	ramp.set_color(1, look[9][1])
	ramp.add_point(0.5, look[9][2])
	p.color_initial_ramp = ramp
	if look[10]:
		# fade in and out over the life (fireflies blink, embers die away)
		var fade = Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0))
		fade.set_color(1, Color(1, 1, 1, 0))
		fade.add_point(0.25, Color(1, 1, 1, 1))
		fade.add_point(0.7, Color(1, 1, 1, 0.8))
		p.color_ramp = fade
	var quad = QuadMesh.new()
	quad.size = look[7]
	var mat = SpatialMaterial.new()
	mat.flags_unshaded = true
	mat.flags_transparent = true
	mat.vertex_color_use_as_albedo = true
	mat.params_billboard_mode = SpatialMaterial.BILLBOARD_PARTICLES
	mat.params_cull_mode = SpatialMaterial.CULL_DISABLED
	if look[8] != "square":
		mat.albedo_texture = _shape_texture(look[8])
	quad.material = mat
	p.mesh = quad
	res["particle_mesh"] = quad
	res["particle_kind"] = kind
	return p


# small textures made in code: a leaf (pointed ellipse), a heart, a soft dot
func _shape_texture(name):
	if name == "soft":
		return _flake_texture()
	var key = "shape_" + name
	if res.has(key):
		return res[key]
	var size = 32
	var img = Image.new()
	img.create(size, size, false, Image.FORMAT_RGBA8)
	img.lock()
	for y in range(size):
		for x in range(size):
			var u = (x + 0.5) / size * 2.0 - 1.0
			var v = 1.0 - (y + 0.5) / size * 2.0
			var inside = false
			if name == "heart":
				var a = u * 1.15
				var b = v * 1.15 + 0.15
				inside = pow(a * a + b * b - 1.0, 3.0) - a * a * b * b * b < 0.0
			else:
				# a leaf: an ellipse along x, pointed at both ends
				inside = abs(v) < 0.5 * (1.0 - abs(u)) * 1.1 + 0.08 * (1.0 - abs(u)) and abs(u) < 0.96
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if inside else 0.0))
	img.unlock()
	var tex = ImageTexture.new()
	tex.create_from_image(img, Texture.FLAG_FILTER)
	res[key] = tex
	return tex


func _follow_particles():
	if particle_node == null or not is_instance_valid(particle_node):
		return
	var camera = particle_node.get_viewport().get_camera()
	if camera == null:
		return
	var up = PARTICLE_LOOKS[res.get("particle_kind", 1)][3]
	var want = camera.global_transform.origin + Vector3(0, up, 0)
	var now = particle_node.global_transform.origin
	if particle_moved_once and Vector2(want.x - now.x, want.z - now.z).length() < 4.0 and abs(want.y - now.y) < 4.0:
		return
	var jump = not particle_moved_once or want.distance_to(now) > 15.0
	particle_moved_once = true
	particle_node.global_transform = Transform(Basis(), want)
	if jump:
		particle_node.restart()


func _follow_snow():
	if snow_node == null or not is_instance_valid(snow_node):
		return
	# the game draws the world in its own Viewport (world.tscn), so ask that one for the camera, not ours
	var camera = snow_node.get_viewport().get_camera()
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
	_follow_far(camera.global_transform.origin, jump)


func _follow_far(cam_pos, jump):
	if snow_far == null or not is_instance_valid(snow_far):
		return
	var want = cam_pos + Vector3(0, 22, 0)
	var now = snow_far.global_transform.origin
	if not jump and Vector2(want.x - now.x, want.z - now.z).length() < 20.0 and abs(want.y - now.y) < 8.0:
		return
	snow_far.global_transform = Transform(Basis(), want)
	if jump:
		snow_far.restart()


# --- the decorations, built from simple shapes into one mesh each (a few draw calls per decoration) ---

func _mat(key):
	if res.has("m_" + key):
		return res["m_" + key]
	var m = null
	if key == "cane":
		var shader = Shader.new()
		shader.code = CANE_SHADER
		res["cane_shader"] = shader
		m = ShaderMaterial.new()
		m.shader = shader
		res["m_cane"] = m
		return m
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
		KIND_LAUNCHER: _launcher(parts)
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


# a fireworks launcher about 0.95 m tall at 100 %: a wooden crate with four mortar tubes leaning a little outwards
func _launcher(parts):
	_add(parts, "trunk", _box(Vector3(0.9, 0.36, 0.9)), _at(0, 0.18, 0))
	_add(parts, "black", _box(Vector3(0.94, 0.06, 0.94)), _at(0, 0.36, 0))
	var tubes = ["red", "gold", "blue", "red"]
	for i in range(4):
		var a = TAU * (i + 0.5) / 4.0
		var lean = Basis(Vector3(sin(a), 0, -cos(a)), 0.12) # tips the top outwards
		var foot = Vector3(cos(a) * 0.2, 0.39, sin(a) * 0.2)
		_add(parts, tubes[i], _cyl(0.1, 0.11, 0.56, 12), Transform(lean, foot + lean.xform(Vector3(0, 0.28, 0))))
		_add(parts, "black", _cyl(0.075, 0.075, 0.02, 12), Transform(lean, foot + lean.xform(Vector3(0, 0.565, 0))))
		_add(parts, "white", _cyl(0.104, 0.104, 0.05, 12), Transform(lean, foot + lean.xform(Vector3(0, 0.42, 0))))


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


# a candy cane about 1.4 m at 100 %: one continuous tube up the shaft and round the hook (towards +X), with red and
# white stripes spiralling round it. (It used to be short separate cylinders: they overlapped at the joints of the
# hook and flickered there, so the curve looked broken.)
func _candycane(parts):
	var r = 0.055
	var shaft = 1.1
	var bend = 0.17
	var sides = 14
	var step = 0.035
	# the path: points and their direction, up the shaft then over the hook
	var points = []
	var dirs = []
	var y = 0.0
	while y < shaft:
		points.append(Vector3(0, y, 0))
		dirs.append(Vector3.UP)
		y += step
	var arc_steps = int(ceil(PI * bend / step))
	for k in range(arc_steps + 1):
		var a = PI * k / arc_steps
		points.append(Vector3(bend - cos(a) * bend, shaft + sin(a) * bend, 0))
		dirs.append(Vector3(sin(a), cos(a), 0))
	# a ring of the tube round each point; the path is flat in the XY plane, so Z is always across it
	var rings = []
	var along = [] # distance along the path, for the stripes
	var dist = 0.0
	for k in range(points.size()):
		if k > 0:
			dist += points[k].distance_to(points[k - 1])
		var t = dirs[k]
		var side = t.cross(Vector3(0, 0, 1)).normalized()
		var ring = []
		for j in range(sides):
			var ang = TAU * j / sides
			ring.append(points[k] + (side * cos(ang) + Vector3(0, 0, 1) * sin(ang)) * r)
		rings.append(ring)
		along.append(dist)
	# the stripes are painted by the "cane" shader from the UVs: u goes once round the tube, v is meters along it
	for k in range(rings.size() - 1):
		for j in range(sides):
			var j2 = (j + 1) % sides
			var u1 = float(j) / sides
			var u2 = float(j + 1) / sides
			_tri(parts, "cane", [rings[k][j], rings[k + 1][j], rings[k + 1][j2]],
				[Vector2(u1, along[k]), Vector2(u1, along[k + 1]), Vector2(u2, along[k + 1])])
			_tri(parts, "cane", [rings[k][j], rings[k + 1][j2], rings[k][j2]],
				[Vector2(u1, along[k]), Vector2(u2, along[k + 1]), Vector2(u2, along[k])])
	# close both ends (all red: the uv points at a red part of a stripe)
	var last = rings.size() - 1
	var red = Vector2(0.0, 0.02)
	for j in range(sides):
		var j2 = (j + 1) % sides
		_tri(parts, "cane", [points[0], rings[0][j], rings[0][j2]], [red, red, red])
		_tri(parts, "cane", [points[last], rings[last][j2], rings[last][j]], [red, red, red])


func _tri(parts, mat_key, verts, uvs):
	if not parts.has(mat_key):
		var st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		parts[mat_key] = st
	var st = parts[mat_key]
	# Godot's front faces are clockwise as seen from outside; the order below was the other way round in 1.24.1, which
	# showed the inside of the cane (a hollow, concave look). tests/c_cane.gd checks every face points outwards.
	for i in [0, 2, 1]:
		st.add_uv(uvs[i])
		st.add_vertex(verts[i])


# red and white stripes spiralling round the candy cane, smooth at any distance; both colors glow a little at night
const CANE_SHADER = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec4 red : hint_color = vec4(0.8, 0.07, 0.09, 1.0);
uniform vec4 white : hint_color = vec4(0.98, 0.97, 0.95, 1.0);
uniform float stripes = 5.5; // red-and-white pairs per meter
uniform float glow = 0.18;

void fragment() {
	float x = UV.y * stripes + UV.x;
	float f = fract(x);
	float w = max(fwidth(x), 0.001);
	float r = smoothstep(0.5 - w, 0.5 + w, f) * (1.0 - smoothstep(1.0 - w, 1.0, f));
	vec3 col = mix(white.rgb, red.rgb, r);
	ALBEDO = col;
	EMISSION = col * glow;
	ROUGHNESS = 1.0;
}
"""


# --- the snow blanket ---
# Every surface of the main island that faces up gets a second pass drawn on top of it (the material's next_pass): white
# where the surface faces up, nothing on steep sides, with soft patchy edges. The game's own materials are never changed:
# each one used on the island is copied once with the snow pass added, the copy is put on the node, and everything is
# put back as it was when the theme ends or the server is left. Water, chalk canvases, see-through and unshaded things
# are left alone. The tree canopies sway (the game's leaf shader), so their snow sways the same way.

const SNOW_SHADER = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, skip_vertex_transform;
uniform float coverage = 0.5;
uniform float lift = 0.015;
uniform float pull = 0.002;
uniform float wobble_speed = 0.0;
uniform float wobble_amt = 0.0;
// chalk canvases (center x, y, z, radius): no snow there, so the chalk on them shows and people can draw
uniform vec4 canvas0 = vec4(0.0);
uniform vec4 canvas1 = vec4(0.0);
uniform vec4 canvas2 = vec4(0.0);
uniform vec4 canvas3 = vec4(0.0);
uniform vec4 canvas4 = vec4(0.0);
uniform vec4 canvas5 = vec4(0.0);
varying float up;
varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	if (wobble_amt > 0.0) {
		VERTEX.x += sin(TIME * VERTEX.x * wobble_speed) * wobble_amt;
		VERTEX.y += sin(TIME * VERTEX.y * wobble_speed) * wobble_amt;
		VERTEX.z += sin(TIME * VERTEX.z * wobble_speed) * wobble_amt;
	}
	up = normalize((WORLD_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	// lift every vertex straight up by the same small amount (in world meters), so neighbouring faces stay joined:
	// object space up = transpose(R) * up / scale for a node with uniform scale
	mat3 w = mat3(WORLD_MATRIX);
	VERTEX += transpose(w) * vec3(0.0, lift, 0.0) / max(dot(w[0], w[0]), 0.0001);
	wpos = (WORLD_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// then pull it towards the camera by a small share of its distance. The game's camera (near 0.05, far 8192) has
	// little depth precision far away, so a fixed lift alone flickered in stripes when seen from high up; a share of
	// the distance is millimetres up close and enough far away. (skip_vertex_transform: we do the view transform.)
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	VERTEX = view.xyz * (1.0 - pull);
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

bool on_canvas(vec4 c) {
	// the game's canvases are round (chalk_canvas.gd: circular = true, drawing radius = canvas_size)
	return c.w > 0.0 && abs(wpos.y - c.y) < 3.0 && distance(wpos.xz, c.xz) < c.w;
}

void fragment() {
	if (on_canvas(canvas0) || on_canvas(canvas1) || on_canvas(canvas2) || on_canvas(canvas3) || on_canvas(canvas4) || on_canvas(canvas5)) {
		discard;
	}
	float edge = noise(wpos.xz * 0.6) * 0.22 + noise(wpos.xz * 2.7) * 0.1;
	if (up < coverage + edge) {
		discard;
	}
	float glint = noise(wpos.xz * 8.0);
	// cool white: the island's light is warm and golden, so the snow brings a little cold light of its own
	ALBEDO = mix(vec3(0.80, 0.86, 0.96), vec3(0.95, 0.97, 1.0), glint);
	EMISSION = vec3(0.2, 0.23, 0.3);
	ROUGHNESS = 1.0;
}
"""

var cover_copies = {} # the game's material -> its copy with the snow pass
var cover_copies_deco = {} # the same for our decorations (snow only on flat tops)
var cover_deco = false
var cover_undo = [] # [node, "surface" or "override", surface index, what was there before]


func _snow_pass(wobble_speed = 0.0, wobble_amt = 0.0, coverage = 0.5):
	var key = "snow_pass_" + str(wobble_speed) + "_" + str(wobble_amt) + "_" + str(coverage)
	if res.has(key):
		return res[key]
	if not res.has("snow_shader"):
		var shader = Shader.new()
		shader.code = SNOW_SHADER
		res["snow_shader"] = shader
	var m = ShaderMaterial.new()
	m.shader = res["snow_shader"]
	m.set_shader_param("wobble_speed", wobble_speed)
	m.set_shader_param("wobble_amt", wobble_amt)
	m.set_shader_param("coverage", coverage)
	_set_canvases(m)
	res[key] = m
	return m


# the copy of a material with the snow pass, or null for materials that get no snow
func _snowy(m):
	if m == null:
		return null
	var copies = cover_copies_deco if cover_deco else cover_copies
	if copies.has(m):
		return copies[m]
	var copy = null
	var path = m.resource_path.to_lower()
	if path.find("water") == -1 and m.next_pass == null:
		if m is SpatialMaterial:
			if not m.flags_transparent and not m.flags_unshaded and m.params_billboard_mode == SpatialMaterial.BILLBOARD_DISABLED:
				copy = m.duplicate()
				# the decorations only get snow on flat tops (present lids, the hat), so the trees stay green
				copy.next_pass = _snow_pass(0.0, 0.0, 0.85 if cover_deco else 0.5)
		elif m is ShaderMaterial and m.shader != null:
			# only the game's swaying leaf shader (tree canopies): opaque, and its sway can be copied into the snow pass.
			# Known by its settings; the code is checked too when the engine keeps it (a headless engine doesn't).
			var code = m.shader.code
			var leafy = m.get_shader_param("wobble_amt") != null and m.get_shader_param("albedo") != null
			if path.find("leaf_material") != -1 or path.get_file().begins_with("tree_"):
				leafy = true # the game's canopies (their own copies live in tree_2/tree_3)
			if leafy and code != "" and (code.find("ALPHA") != -1 or code.find("render_mode") != -1):
				leafy = false
			if leafy:
				copy = m.duplicate()
				var speed = m.get_shader_param("wobble_speed")
				var amt = m.get_shader_param("wobble_amt")
				# the game's leaf values when the engine doesn't say (0.07 and 0.25 in leaf_material.tres)
				copy.next_pass = _snow_pass(float(speed) if speed != null else 0.07, float(amt) if amt != null else 0.25)
	copies[m] = copy
	return copy


# the chalk canvases of the main island (zone/chalk_zones): where they are and how big (canvas_size, plus a margin)
var canvas_spots = []


func _find_canvas_spots(zone):
	canvas_spots = []
	var zones = zone.find_node("chalk_zones", true, false)
	if zones == null:
		return
	for c in zones.get_children():
		if c is Spatial and c.get("canvas_size") != null:
			var o = c.global_transform.origin
			canvas_spots.append(Vector3(o.x, o.y, o.z))
			canvas_spots.append(float(c.canvas_size) + 0.75)


func _set_canvases(m):
	for i in range(6):
		var v = Plane(0, 0, 0, 0)
		if i * 2 + 1 < canvas_spots.size():
			var o = canvas_spots[i * 2]
			v = Plane(o.x, o.y, o.z, canvas_spots[i * 2 + 1])
		m.set_shader_param("canvas" + str(i), v)


func _apply_cover(zone):
	_find_canvas_spots(zone)
	for key in res.keys():
		if str(key).begins_with("snow_pass_"):
			_set_canvases(res[key])
	_cover_walk(zone, false)
	if root != null and is_instance_valid(root):
		_cover_walk(root, true)


func _cover_walk(start, deco):
	cover_deco = deco
	var stack = [start]
	while not stack.empty():
		var node = stack.pop_back()
		var lower = node.name.to_lower()
		if lower.find("water") != -1 or lower.find("chalk") != -1 or node == snow_node or node == snow_far:
			continue
		if node == root and not deco:
			continue # our decorations get their own, gentler snow
		if node is MeshInstance and node.mesh != null:
			if node.material_override != null:
				_cover_override(node)
			else:
				for i in range(node.mesh.get_surface_count()):
					var own = node.get_surface_material(i)
					var copy = _snowy(own if own != null else node.mesh.surface_get_material(i))
					if copy != null:
						cover_undo.append([node, "surface", i, own])
						node.set_surface_material(i, copy)
		elif node is MultiMeshInstance:
			if node.material_override != null:
				_cover_override(node)
			elif node.multimesh != null and node.multimesh.mesh != null:
				# Calico's GPU instancing draws the trees, logs, rocks, benches... as MultiMeshInstances whose mesh is
				# a copy with the materials on its surfaces: give the MultiMesh a snowy copy of that mesh
				var mesh = node.multimesh.mesh
				var snowy_mesh = null
				for i in range(mesh.get_surface_count()):
					var copy = _snowy(mesh.surface_get_material(i))
					if copy == null:
						continue
					if snowy_mesh == null:
						snowy_mesh = mesh.duplicate()
					snowy_mesh.surface_set_material(i, copy)
				if snowy_mesh != null:
					cover_undo.append([node.multimesh, "mesh", 0, mesh])
					node.multimesh.mesh = snowy_mesh
		for child in node.get_children():
			stack.append(child)


func _cover_override(node):
	var copy = _snowy(node.material_override)
	if copy != null:
		cover_undo.append([node, "override", 0, node.material_override])
		node.material_override = copy


# the game's WorldEnvironment script (game_worldenv.gd) eases its colors towards des_color every frame; while the theme
# has a sky color (and it isn't raining) the sky and fog get that tint. _rain_env(rain, true) puts it back.
var sky_env = null


func _winter_sky(on):
	if on:
		if sky_env == null or not is_instance_valid(sky_env):
			sky_env = null
			var scene = get_tree().current_scene
			var env = scene.find_node("WorldEnvironment", true, false) if scene != null else null
			if env != null and env.get("des_color") != null and env.has_method("_rain_env"):
				sky_env = env
		if sky_env != null and not sky_env.rain and sky_color != null:
			sky_env.des_color = sky_color
	elif sky_env != null:
		if is_instance_valid(sky_env):
			sky_env._rain_env(sky_env.rain, true)
		sky_env = null


func _remove_cover():
	for entry in cover_undo:
		var node = entry[0]
		if not is_instance_valid(node):
			continue
		if entry[1] == "surface":
			node.set_surface_material(entry[2], entry[3])
		elif entry[1] == "mesh":
			node.mesh = entry[3]
		else:
			node.material_override = entry[3]
	cover_undo = []
	cover_copies = {}
	cover_copies_deco = {}


# --- snow crunch footsteps ---
# While the snow blanket is on, the footsteps of everyone walking on snow on the main island crunch. The game plays steps
# through each player's sound_manager nodes "step", "step_run" and "step_fastrun" (timed by the walk animation, 3D, SFX
# bus), so their sound is swapped for a crunch while that player stands on snow and put back otherwise. The crunches
# are made here in code (no sound files): a burst of tiny crackles, dense at first and fading, filtered.

const STEP_NODES = ["step", "step_run", "step_fastrun"]
const CRUNCH_RATE = 22050
const CRUNCH_PITCH = 0.8 # deep from the filters; only a little slower than made (0.55 sounded grainy in game)
const CRUNCH_VARIANTS = 6
var crunch_streams = [] # AudioStreamRandomPitch around each made crunch
var crunch_swapped = {} # step node -> its own stream, while it plays crunches
var crunch_timer = 0.0


static func make_crunch(seed_value, duration, fast = false):
	# A soft crunch: low, filtered noise pressed down smoothly, with gentle bumps of grain in it. Every bump fades in and
	# out (no instant starts and no single-sample clicks, which sounded like digital clicks in game).
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var n = int(duration * CRUNCH_RATE)
	# the grain pattern: overlapping smooth bumps (raised-cosine windows), denser in the heel part of the step
	var pattern = []
	pattern.resize(n)
	for i in range(n):
		pattern[i] = 0.25 # a little steady texture under the bumps
	var bumps = rng.randi_range(26, 38) if not fast else rng.randi_range(12, 18)
	for b in range(bumps):
		var t = duration * (0.03 + pow(rng.randf(), 1.25) * 0.85)
		var width = int(rng.randf_range(0.004, 0.012) * CRUNCH_RATE)
		var start = int(t * CRUNCH_RATE) - width / 2
		var amp = rng.randf_range(0.5, 1.0)
		for k in range(width):
			var i = start + k
			if i >= 0 and i < n:
				pattern[i] += amp * (0.5 - 0.5 * cos(TAU * float(k) / width))
	# the step's shape: eased in over ~20 ms (a press, not a hit), fading out
	var attack = 0.02 * CRUNCH_RATE
	# noise, band-limited to the soft low-mid range, shaped by the pattern and the step; plus a gentle low body
	var lp1 = 0.0
	var lp2 = 0.0
	var hp_in = 0.0
	var hp_out = 0.0
	var body = 0.0
	var buf = []
	buf.resize(n)
	var peak = 0.0001
	for i in range(n):
		var t = float(i) / n
		var shape = min(1.0, i / attack) * pow(max(0.0, 1.0 - t), 1.3)
		var x = rng.randf_range(-1.0, 1.0)
		lp1 += 0.22 * (x - lp1) # two gentle low-pass stages (~900 Hz): soft and deep, no hiss
		lp2 += 0.22 * (lp1 - lp2)
		var y = 0.975 * (hp_out + lp2 - hp_in) # high-pass ~90 Hz
		hp_in = lp2
		hp_out = y
		body += 0.03 * (rng.randf_range(-1.0, 1.0) - body)
		var v = y * pattern[i] * shape + body * shape * 1.2
		buf[i] = v
		peak = max(peak, abs(v))
	var fade = int(0.015 * CRUNCH_RATE)
	var gain = 0.22 / peak
	var data = PoolByteArray()
	data.resize(n * 2)
	for i in range(n):
		var v = buf[i] * gain
		if i > n - fade:
			v *= float(n - i) / fade
		var s16 = int(clamp(v, -1.0, 1.0) * 32767.0)
		if s16 < 0:
			s16 += 65536
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var sample = AudioStreamSample.new()
	sample.format = AudioStreamSample.FORMAT_16_BITS
	sample.mix_rate = int(CRUNCH_RATE * CRUNCH_PITCH) # played a bit slower than made: deeper
	sample.stereo = false
	sample.data = data
	return sample


func _make_crunches():
	if not crunch_streams.empty():
		return
	for v in range(CRUNCH_VARIANTS):
		var wrap = AudioStreamRandomPitch.new()
		wrap.audio_stream = make_crunch(9101 + v * 77, 0.2 + 0.01 * v) # about 0.25-0.31 s once slowed
		wrap.random_pitch = 1.1
		crunch_streams.append(wrap)
	# a shorter, lighter one for the sprint step
	var fast = AudioStreamRandomPitch.new()
	fast.audio_stream = make_crunch(5555, 0.1, true) # about 0.12 s once slowed
	fast.random_pitch = 1.2
	crunch_streams.append(fast)
	res["crunch_streams"] = crunch_streams


func _process_crunch(delta):
	crunch_timer += delta
	if crunch_timer < 0.1:
		return
	crunch_timer = 0.0
	var want = cover and map_on and theme != 0 and not local_off and zone_node != null and is_instance_valid(zone_node) and zone_node.is_inside_tree() and zone_node.visible
	if not want:
		_restore_steps()
		return
	_make_crunches()
	var space = zone_node.get_world().direct_space_state
	var seen = {}
	for p in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(p) or not p is Spatial or not p.get("in_zone"):
			continue
		var sm = p.get_node_or_null("sound_manager")
		if sm == null:
			continue
		var on_snow = _on_snow(space, p.global_transform.origin)
		for name in STEP_NODES:
			var node = _step_node(sm, name)
			if node == null or not node is AudioStreamPlayer3D:
				continue
			seen[node] = true
			if on_snow:
				var pick = crunch_streams[crunch_streams.size() - 1] if name == "step_fastrun" else crunch_streams[randi() % CRUNCH_VARIANTS]
				if not crunch_swapped.has(node):
					# just stepped onto snow: crunch right away. (Waiting for a quiet moment missed it while running:
					# the running step never reported itself as not playing until the player slowed down.)
					crunch_swapped[node] = node.stream
					node.stream = pick
				elif not node.playing:
					node.stream = pick # between steps, another crunch for the next one
			elif crunch_swapped.has(node):
				node.stream = crunch_swapped[node]
				crunch_swapped.erase(node)
	# players who left or went somewhere else: put their steps back
	for node in crunch_swapped.keys():
		if not seen.has(node):
			if is_instance_valid(node):
				node.stream = crunch_swapped[node]
			crunch_swapped.erase(node)


# A player's step sound node. Calico's sound patch takes the sound nodes out of the sound_manager when the player is made
# and keeps them in its own dictionary (calico_players), adding one back only while it plays, so look there too.
func _step_node(sm, name):
	var node = sm.get_node_or_null(name)
	if node != null:
		return node
	var calico = sm.get("calico_players")
	if calico is Dictionary and calico.has(name) and is_instance_valid(calico[name]):
		return calico[name]
	return null


# standing on an upward surface of the main island that has snow (not a chalk canvas)
func _on_snow(space, pos):
	for i in range(0, canvas_spots.size() - 1, 2):
		var c = canvas_spots[i]
		if Vector2(pos.x - c.x, pos.z - c.z).length() < canvas_spots[i + 1] and abs(pos.y - c.y) < 3.0:
			return false
	if space == null:
		return false
	var hit = space.intersect_ray(pos + Vector3(0, 0.4, 0), pos - Vector3(0, 0.9, 0), [], 1)
	if hit.empty() or hit.normal.y < 0.55:
		return false
	var lower = str(hit.collider.name).to_lower() if hit.collider != null else ""
	return lower.find("water") == -1


func _restore_steps():
	for node in crunch_swapped.keys():
		if is_instance_valid(node):
			node.stream = crunch_swapped[node]
	crunch_swapped = {}
