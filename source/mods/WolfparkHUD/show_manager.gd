extends Node
# Fireworks Show Manager (admins only): layouts on a grid, drawn in the world. See MapThemes.Grid.cs on the server.
# A layout has a center; its launchers sit on spots 0.94 m apart (a launcher's width), counted from the center.
# Nine spots (3 x 3) make one grid square. Click a free spot to place, press on a launcher and release on another spot to move it.

const FireworksScript = preload("res://mods/WolfparkHUD/fireworks.gd")
const LOCK_ID = "WOLFPARK_SHOW"
const SPOT = 0.94
const SQUARES = 5 # grid squares drawn each way around the cursor
const MODE_PLACE = 0
const MODE_GRAB = 1
const MODE_SELECT = 2

var hud = null
var panel = null
var title = null
var status = null
var layout_drop = null
var name_edit = null
var list = null
var info_label = null
var copy_check = null
var mode_buttons = []
var locked_hud = null

var layouts = {} # name -> {"center": Vector3, "ids": [launcher ids]}
var pending = {}
var pending_parts = 0
var layout = "" # the layout being worked on
var mode = MODE_PLACE
var selected = -1 # launcher id
var grab_id = -1
var is_open = false
var spot = Vector2(0, 0) # the spot under the cursor
var have_spot = false
var cursor_y = 0.0
var grid_mesh = null
var ghost = null
var drawn_for = Vector3(-1000, 0, 0)
var signature = ""
var poll = 0.0
var built_layout = ""


func _allowed():
	return hud != null and hud.active and hud.is_admin and hud.map_themes != null


# --- the list from the server: wpg:<part>:<parts>:name~cx~cy~cz~id.id;... (centers in centimeters) ---

func take_line(line):
	var f = line.split(":", true, 3)
	if f.size() < 4 or not f[1].is_valid_integer() or not f[2].is_valid_integer():
		return
	var part = int(f[1])
	var parts = int(f[2])
	if parts < 1 or parts > 40 or part < 1 or part > parts:
		return
	if parts != pending_parts:
		pending.clear()
		pending_parts = parts
	pending[part] = f[3]
	if pending.size() < parts:
		return
	var fresh = {}
	for p in range(1, parts + 1):
		for entry in str(pending[p]).split(";", false):
			var g = entry.split("~")
			if g.size() < 4 or not (g[1].is_valid_integer() and g[2].is_valid_integer() and g[3].is_valid_integer()):
				continue
			var name = g[0]
			if not fresh.has(name):
				fresh[name] = {"center": Vector3(int(g[1]), int(g[2]), int(g[3])) / 100.0, "ids": []}
			if g.size() > 4:
				for id in g[4].split(".", false):
					if id.is_valid_integer():
						fresh[name]["ids"].append(int(id))
	pending.clear()
	pending_parts = 0
	layouts = fresh
	if layout != "" and not layouts.has(layout):
		layout = ""
	if layout == "" and not layouts.empty():
		layout = layouts.keys()[0]
	_refresh_ui()


# --- opening and closing ---

func toggle():
	if is_open:
		close()
	else:
		open()


func open():
	if not _allowed():
		return
	_make_panel()
	is_open = true
	panel.visible = true
	hud._send_hidden("!fwgrid list")
	_set_status("")
	_refresh_ui()
	call_deferred("_place_panel")
	_lock()


func _place_panel():
	if panel != null and panel.visible:
		var size = panel.get_viewport_rect().size
		panel.rect_position = Vector2(size.x - panel.rect_size.x - 12, 70).floor()


func close():
	is_open = false
	grab_id = -1
	have_spot = false
	if panel != null:
		panel.visible = false
	_clear_world()
	_unlock()


func _lock():
	var game_hud = hud._get_hud()
	if game_hud == null:
		return
	var popups = game_hud.get("popups")
	if typeof(popups) == TYPE_ARRAY and not popups.has(LOCK_ID):
		popups.append(LOCK_ID)
	locked_hud = game_hud


func _unlock():
	if locked_hud != null and is_instance_valid(locked_hud):
		var popups = locked_hud.get("popups")
		if typeof(popups) == TYPE_ARRAY:
			popups.erase(LOCK_ID)
	locked_hud = null


func _set_status(text):
	if status != null:
		status.text = text


func _send(text):
	if hud._send_hidden(text):
		return true
	_set_status("Couldn't send it: this only works on the server.")
	return false


# --- the window ---

func _button(text, action):
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	hud._glass_button(b)
	b.connect("pressed", self, "_on_button", [action])
	return b


func _make_panel():
	if panel != null:
		return
	panel = PanelContainer.new()
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.rect_min_size = Vector2(330, 0)
	panel.add_stylebox_override("panel", hud._glass(Color(0.06, 0.12, 0.18, 0.85), Color(0.55, 1.0, 1.0, 0.5), 10, 6))
	hud.layer.add_child(panel)
	var column = VBoxContainer.new()
	column.add_constant_override("separation", 6)
	panel.add_child(column)

	var top = HBoxContainer.new()
	column.add_child(top)
	title = Label.new()
	title.text = "Fireworks show manager"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_color_override("font_color", Color(1, 1, 1))
	top.add_child(title)
	top.add_child(_button("Close", "close"))

	var row = HBoxContainer.new()
	column.add_child(row)
	var l = Label.new()
	l.text = "Layout"
	row.add_child(l)
	layout_drop = OptionButton.new()
	layout_drop.focus_mode = Control.FOCUS_NONE
	layout_drop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud._glass_button(layout_drop)
	layout_drop.connect("item_selected", self, "_on_layout_picked")
	row.add_child(layout_drop)
	row.add_child(_button("Delete", "delete"))

	var row2 = HBoxContainer.new()
	column.add_child(row2)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "New layout name"
	name_edit.max_length = 30
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(name_edit)
	row2.add_child(_button("New layout here", "new"))

	var modes = HBoxContainer.new()
	column.add_child(modes)
	var names = ["Place", "Grab and move", "Select"]
	for i in range(3):
		var b = _button(names[i], "mode" + str(i))
		b.toggle_mode = true
		b.pressed = i == mode
		modes.add_child(b)
		mode_buttons.append(b)
	copy_check = CheckBox.new()
	copy_check.text = "New launchers copy the selected one's settings"
	copy_check.focus_mode = Control.FOCUS_NONE
	column.add_child(copy_check)

	list = ItemList.new()
	list.rect_min_size = Vector2(300, 150)
	list.allow_reselect = true
	list.connect("item_selected", self, "_on_list_picked")
	column.add_child(list)

	info_label = Label.new()
	info_label.autowrap = true
	info_label.rect_min_size = Vector2(300, 90)
	column.add_child(info_label)

	var acts = HBoxContainer.new()
	column.add_child(acts)
	acts.add_child(_button("Edit settings", "edit"))
	acts.add_child(_button("Remove launcher", "remove"))

	status = Label.new()
	status.autowrap = true
	status.add_color_override("font_color", Color(1.0, 0.9, 0.5))
	column.add_child(status)


func _on_button(action):
	if action == "close":
		close()
	elif action.begins_with("mode"):
		mode = int(action.substr(4))
		grab_id = -1
		for i in range(mode_buttons.size()):
			mode_buttons[i].pressed = i == mode
	elif action == "new":
		_new_layout()
	elif action == "delete":
		if layout != "" and _send("!fwgrid delete " + _wire_name(layout)):
			_set_status("Deleting layout " + layout + "...")
	elif action == "remove":
		if selected != -1 and _send("!fwgrid remove " + str(selected)):
			selected = -1
	elif action == "edit":
		var item = _item(selected)
		if item != null and hud.launcher_menu != null:
			hud.launcher_menu.open(item)


func _clean_name(text):
	var out = ""
	for c in text.strip_edges():
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_":
			out += c
		elif c == " ":
			out += "_"
	return out.left(30)


func _wire_name(n):
	return n.replace(" ", "_")


func _new_layout():
	var name = _clean_name(name_edit.text)
	if name == "":
		_set_status("Type a name for the layout first (letters and numbers).")
		return
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		_set_status("I can't find where you stand.")
		return
	var p = players[0].global_transform.origin
	# the center sits on the ground under your feet
	var ground = _ground(p + Vector3(0, 1.5, 0))
	var y = ground.y if ground != null else p.y
	if _send("!fwgrid new %s %.2f %.2f %.2f" % [name, p.x, y, p.z]):
		layout = name
		name_edit.text = ""
		_set_status("Layout " + name + " made around where you stand.")


func _on_layout_picked(index):
	if index >= 0 and index < layout_drop.get_item_count():
		layout = layout_drop.get_item_text(index)
		selected = -1
		_refresh_ui()


func _on_list_picked(index):
	var ids = _layout_ids()
	if index >= 0 and index < ids.size():
		selected = ids[index]
		_refresh_ui()


func _layout_ids():
	if layouts.has(layout):
		var ids = layouts[layout]["ids"].duplicate()
		ids.sort()
		return ids
	return []


func _item(id):
	if hud.map_themes == null:
		return null
	for item in hud.map_themes.items:
		if item[0] == hud.map_themes.KIND_LAUNCHER and item[4] == id:
			return item
	return null


func _spot_of(item):
	if not layouts.has(layout):
		return Vector2(0, 0)
	var c = layouts[layout]["center"]
	return Vector2(round((item[1].x - c.x) / SPOT), round((item[1].z - c.z) / SPOT))


func _id_at(s):
	for id in _layout_ids():
		var item = _item(id)
		if item != null and _spot_of(item) == s:
			return id
	return -1


func _refresh_ui():
	if panel == null:
		return
	layout_drop.clear()
	var keys = layouts.keys()
	keys.sort()
	var at = -1
	for k in keys:
		layout_drop.add_item(k)
		if k == layout:
			at = layout_drop.get_item_count() - 1
	if at != -1:
		layout_drop.select(at)
	list.clear()
	for id in _layout_ids():
		var item = _item(id)
		var text = "Launcher " + str(id)
		if item != null:
			var s = _spot_of(item)
			text += "   spot " + str(int(s.x)) + ", " + str(int(s.y))
			text += "   (square " + str(_square(s.x)) + ", " + str(_square(s.y)) + ")"
		list.add_item(text)
		if id == selected:
			list.select(list.get_item_count() - 1)
	var item2 = _item(selected)
	if item2 == null:
		info_label.text = "Pick a launcher in the list, or select one in the world, to see how it is set up."
	else:
		info_label.text = _describe(item2)
	signature = _make_signature()


func _square(g):
	return int(floor((g + 1) / 3.0))


func _describe(item):
	var s = item[5]
	var F = FireworksScript
	var shape = F.SHAPES[int(clamp(s[F.F_SHAPE], 0, F.SHAPES.size() - 1))]
	var t = "Launcher %d: %s, height %d m, %d rocket(s), %d burst(s) every %.1f s\n" % [item[4], shape, s[F.F_HEIGHT], s[F.F_ROCKETS], s[F.F_REPEATS], s[F.F_INTERVAL] / 10.0]
	t += "Start delay %.1f s, takes about %.0f s in all. " % [s[F.F_DELAY] / 10.0, F.launcher_seconds(s)]
	t += "Joins shows: " + ("yes" if s[F.F_INSHOWS] == 1 else "no")
	return t


func _make_signature():
	var sig = layout
	for id in _layout_ids():
		var item = _item(id)
		sig += "|" + str(id)
		if item != null:
			sig += "@" + str(_spot_of(item)) + str(item[5])
	return sig + "#" + str(selected)


# --- the world: grid, ghost, clicks ---

func _process(delta):
	if not is_open:
		return
	if not _allowed():
		close()
		return
	poll += delta
	if poll >= 0.4:
		poll = 0.0
		if _make_signature() != signature:
			_refresh_ui()
	_update_cursor()


func _camera():
	if hud.map_themes != null and hud.map_themes.snow_node != null and is_instance_valid(hud.map_themes.snow_node):
		return hud.map_themes.snow_node.get_viewport().get_camera()
	var players = get_tree().get_nodes_in_group("controlled_player")
	if not players.empty():
		return players[0].get_viewport().get_camera()
	return null


func _ground(from):
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		return null
	var space = players[0].get_world().direct_space_state
	var hit = space.intersect_ray(from, from + Vector3(0, -40, 0), [], 1)
	if hit.empty():
		return null
	return hit["position"]


func _mouse_over_panel():
	return panel != null and panel.get_global_rect().has_point(panel.get_viewport().get_mouse_position())


func _cursor_hit():
	var cam = _camera()
	if cam == null or _mouse_over_panel():
		return null
	var vp = cam.get_viewport()
	var mp = hud.get_viewport().get_mouse_position()
	var main_size = hud.get_viewport().get_visible_rect().size
	if main_size.x > 0 and main_size.y > 0:
		mp = mp * vp.size / main_size
	var from = cam.project_ray_origin(mp)
	var to = from + cam.project_ray_normal(mp) * 120.0
	var space = cam.get_world().direct_space_state
	var hit = space.intersect_ray(from, to, [], 1)
	if hit.empty():
		return null
	return hit["position"]


func _update_cursor():
	if not layouts.has(layout):
		_clear_world()
		return
	var hit = _cursor_hit()
	if hit == null:
		have_spot = false
		if ghost != null:
			ghost.visible = false
		return
	var c = layouts[layout]["center"]
	spot = Vector2(round((hit.x - c.x) / SPOT), round((hit.z - c.z) / SPOT))
	have_spot = true
	cursor_y = hit.y
	var anchor = Vector3(_square(spot.x), _square(spot.y), round(cursor_y * 2.0))
	if anchor != drawn_for or built_layout != layout:
		drawn_for = anchor
		built_layout = layout
		_build_grid(c, cursor_y)
	var free = _id_at(spot) == -1
	var world = Vector3(c.x + spot.x * SPOT, cursor_y, c.z + spot.y * SPOT)
	if grab_id != -1 or mode == MODE_PLACE:
		_show_ghost(world, free)
	elif ghost != null:
		ghost.visible = false


func _zone():
	return hud.map_themes._zone() if hud.map_themes != null else null


func _build_grid(c, y):
	var zone = _zone()
	if zone == null:
		return
	if grid_mesh == null or not is_instance_valid(grid_mesh):
		grid_mesh = ImmediateGeometry.new()
		var mat = SpatialMaterial.new()
		mat.flags_unshaded = true
		mat.flags_transparent = true
		mat.vertex_color_use_as_albedo = true
		mat.flags_no_depth_test = false
		grid_mesh.material_override = mat
		grid_mesh.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		zone.add_child(grid_mesh)
	var sq = SQUARES
	var x0 = _square(spot.x) - sq
	var z0 = _square(spot.y) - sq
	var x1 = _square(spot.x) + sq
	var z1 = _square(spot.y) + sq
	# a square i covers spots 3i-1 .. 3i+1, so its edges lie at (3i-1.5) spots
	var ax = c.x + (3 * x0 - 1.5) * SPOT
	var bx = c.x + (3 * x1 + 1.5) * SPOT
	var az = c.z + (3 * z0 - 1.5) * SPOT
	var bz = c.z + (3 * z1 + 1.5) * SPOT
	var gy = y + 0.04
	grid_mesh.clear()
	grid_mesh.begin(Mesh.PRIMITIVE_LINES)
	for gx in range(3 * x0 - 1, 3 * x1 + 3):
		var edge = (gx + 1) % 3 == 0 # a grid square's own edge
		grid_mesh.set_color(Color(1, 1, 1, 0.75) if edge else Color(0.5, 0.9, 1, 0.25))
		var wx = c.x + (gx - 0.5) * SPOT
		grid_mesh.add_vertex(Vector3(wx, gy, az))
		grid_mesh.add_vertex(Vector3(wx, gy, bz))
	for gz in range(3 * z0 - 1, 3 * z1 + 3):
		var edge = (gz + 1) % 3 == 0
		grid_mesh.set_color(Color(1, 1, 1, 0.75) if edge else Color(0.5, 0.9, 1, 0.25))
		var wz = c.z + (gz - 0.5) * SPOT
		grid_mesh.add_vertex(Vector3(ax, gy, wz))
		grid_mesh.add_vertex(Vector3(bx, gy, wz))
	grid_mesh.end()
	# the center spot is marked
	grid_mesh.begin(Mesh.PRIMITIVE_LINES)
	grid_mesh.set_color(Color(1, 0.8, 0.2, 1))
	var h = SPOT * 0.5
	for pair in [[-h, -h, h, -h], [h, -h, h, h], [h, h, -h, h], [-h, h, -h, -h]]:
		grid_mesh.add_vertex(Vector3(c.x + pair[0], gy + 0.01, c.z + pair[1]))
		grid_mesh.add_vertex(Vector3(c.x + pair[2], gy + 0.01, c.z + pair[3]))
	grid_mesh.end()


func _show_ghost(world, free):
	var zone = _zone()
	if zone == null:
		return
	if ghost == null or not is_instance_valid(ghost):
		ghost = MeshInstance.new()
		var cube = CubeMesh.new()
		cube.size = Vector3(SPOT, 0.5, SPOT)
		ghost.mesh = cube
		var mat = SpatialMaterial.new()
		mat.flags_unshaded = true
		mat.flags_transparent = true
		ghost.material_override = mat
		ghost.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		zone.add_child(ghost)
	ghost.visible = true
	ghost.global_transform = Transform(Basis(), world + Vector3(0, 0.25, 0))
	var occupied_by_other = (not free) and _id_at(spot) != grab_id
	ghost.material_override.albedo_color = Color(1, 0.3, 0.3, 0.5) if occupied_by_other else Color(0.3, 1, 0.5, 0.5)


func _clear_world():
	for n in [grid_mesh, ghost]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	grid_mesh = null
	ghost = null
	drawn_for = Vector3(-1000, 0, 0)
	built_layout = ""


func _input(event):
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_ESCAPE:
		if not (panel.get_focus_owner() is LineEdit):
			close()
			get_tree().set_input_as_handled()
		return
	if not (event is InputEventMouseButton) or event.button_index != BUTTON_LEFT:
		return
	if _mouse_over_panel() or not have_spot or not layouts.has(layout):
		return
	var id_here = _id_at(spot)
	if event.pressed:
		if mode == MODE_GRAB and id_here != -1:
			grab_id = id_here
			selected = id_here
			_refresh_ui()
		elif mode == MODE_SELECT:
			if id_here != -1:
				selected = id_here
				_refresh_ui()
		elif mode == MODE_PLACE:
			if id_here != -1:
				selected = id_here
				_refresh_ui()
				_set_status("That spot already has launcher " + str(id_here) + " (selected). Use Grab and move to move it.")
			else:
				var cmd = "!fwgrid add %s %d %d 0" % [_wire_name(layout), int(spot.x), int(spot.y)]
				if copy_check.pressed and selected != -1:
					cmd += " " + str(selected)
				if _send(cmd):
					_set_status("Placed at spot " + str(int(spot.x)) + ", " + str(int(spot.y)) + ".")
	else:
		if grab_id != -1:
			var other = _id_at(spot)
			if other == -1:
				if _send("!fwgrid move %d %d %d" % [grab_id, int(spot.x), int(spot.y)]):
					_set_status("Moved launcher " + str(grab_id) + ".")
			elif other != grab_id:
				_set_status("That spot already has a launcher.")
			grab_id = -1
