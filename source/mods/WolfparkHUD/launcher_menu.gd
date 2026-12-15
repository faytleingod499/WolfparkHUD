extends Node

# The admin menu for a fireworks launcher. An admin standing next to a launcher sees "L: Firework launcher <id>"; L opens
# this menu: sliders for everything the launcher does, a color slider (white at the left end), and a preview window that
# keeps firing the launcher with the settings as they are. Save sends the hidden !fwset <id> <settings>; Save and fire
# sends that and then !fwfire <id>, so everyone sees it.

const FireworksScript = preload("res://mods/WolfparkHUD/fireworks.gd")
const MapThemesScript = preload("res://mods/WolfparkHUD/mapthemes.gd")
const LOCK_ID = "WOLFPARK_FW"
const PREVIEW_SIZE = Vector2(330, 300)
const RESTART_DELAY = 0.35 # after the last change, the preview starts over
const LOOP_PAUSE = 0.9

# label, settings field, how to show it (names / color / num / tenths), unit or names
const ROWS = [
	["Shape", 3, "names", "SHAPES"],
	["Color mode", 5, "names", "MODES"],
	["Color", 4, "color", ""],
	["Second color", 6, "color", ""],
	["Height", 1, "num", " m"],
	["Burst size", 2, "num", " m"],
	["Sparks", 13, "num", ""],
	["Burst time", 14, "tenths", " s"],
	["Rockets at once", 8, "num", ""],
	["Spread", 9, "num", "°"],
	["Volleys", 10, "num", ""],
	["Time between volleys", 11, "tenths", " s"],
	["Start delay in shows", 12, "tenths", " s"],
]

var hud = null # the main WolfparkHUD node

var prompt = null
var panel = null
var title = null
var status = null
var sliders = {} # field -> HSlider
var value_labels = {} # field -> Label
var rows = {} # field -> the row's box
var checks = {} # effect flag (or "inshows") -> CheckBox
var preview_container = null
var preview_viewport = null
var preview_world = null
var preview_camera = null
var engine = null

var open_id = -1
var settings = []
var saved = []
var restart_in = -1.0
var loop_in = -1.0
var fire_in = -1.0
var locked_hud = null
var check_timer = 0.0


func _exit_tree():
	_unlock()


# --- showing the prompt and opening ---

func _process(delta):
	check_timer += delta
	if check_timer >= 0.15:
		check_timer = 0.0
		_check()
	if open_id == -1:
		return
	if fire_in > 0.0:
		fire_in -= delta
		if fire_in <= 0.0:
			_send("!fwfire " + str(open_id))
	if restart_in > 0.0:
		restart_in -= delta
		if restart_in <= 0.0:
			_restart_preview()
	elif engine != null and not engine.busy():
		if loop_in < 0.0:
			loop_in = LOOP_PAUSE
		else:
			loop_in -= delta
			if loop_in <= 0.0:
				loop_in = -1.0
				_restart_preview()


var _noted = ""


# a note in the game log when the prompt's conditions change (admin, launchers known, the nearest one)
func _note_state():
	if hud == null or hud.map_themes == null:
		return
	var nearest = "none"
	var players = get_tree().get_nodes_in_group("controlled_player")
	if not players.empty():
		var pos = players[0].global_transform.origin
		var best = -1.0
		for item in hud.map_themes.items:
			if item[0] == MapThemesScript.KIND_LAUNCHER:
				var d = Vector2(item[1].x - pos.x, item[1].z - pos.z).length()
				if best < 0 or d < best:
					best = d
					nearest = "%d at %.0f m" % [item[4], d]
	var state = "active %s, admin %s, launchers %d, nearest %s" % [str(hud.active), str(hud.is_admin), hud.map_themes._count_launchers(), nearest]
	var short = state.left(state.find(", nearest")) + (", near" if _near() != null else ", not near")
	if short != _noted:
		_noted = short
		print("[WolfparkHUD] launcher prompt: " + state)


func _check():
	_note_state()
	var near = _near()
	if open_id != -1:
		# the launcher was removed, or the admin is no longer one: close
		if not _allowed() or hud.map_themes.launcher(open_id) == null:
			close()
		return
	var show = near != null and not _chatting()
	if show:
		_make_prompt()
		prompt.text = "L: Firework launcher " + str(near[4])
	if prompt != null:
		prompt.visible = show
		if show:
			prompt.rect_position = Vector2((prompt.get_viewport_rect().size.x - prompt.rect_size.x) / 2.0, prompt.get_viewport_rect().size.y * 0.72)


func _allowed():
	return hud != null and hud.active and hud.is_admin and hud.map_themes != null


func _near():
	if not _allowed():
		return null
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		return null
	return hud.map_themes.nearest_launcher(players[0].global_transform.origin)


func _chatting():
	var game_hud = hud._get_hud()
	return (game_hud != null and game_hud.get("using_chat") == true) or hud._typing_field() != null


func _input(event):
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if open_id != -1:
		if event.scancode == KEY_ESCAPE or event.scancode == KEY_L:
			close()
			get_tree().set_input_as_handled()
		return
	if event.scancode != KEY_L or _chatting():
		return
	var near = _near()
	if near == null:
		return
	get_tree().set_input_as_handled()
	open(near)


func open(item):
	_make_panel()
	open_id = item[4]
	saved = item[5].duplicate()
	settings = item[5].duplicate()
	title.text = "Firework launcher " + str(open_id)
	_show_settings()
	_set_status("")
	panel.visible = true
	if prompt != null:
		prompt.visible = false
	call_deferred("_center")
	_lock()
	_start_preview()


func _center():
	if panel != null and panel.visible:
		panel.rect_position = ((panel.get_viewport_rect().size - panel.rect_size) / 2.0).floor()


func close():
	open_id = -1
	fire_in = -1.0
	restart_in = -1.0
	if panel != null:
		panel.visible = false
	_stop_preview()
	_unlock()


# the game counts a "popup" as something that takes over the controls: the player stops and the mouse is free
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


# --- the controls ---

func _make_prompt():
	if prompt != null:
		return
	prompt = Label.new()
	prompt.add_stylebox_override("normal", hud._glass(Color(0.06, 0.12, 0.18, 0.7), Color(0.55, 1.0, 1.0, 0.5), 8, 4))
	prompt.add_color_override("font_color", Color(1, 1, 1))
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.visible = false
	hud.layer.add_child(prompt)


func _make_panel():
	if panel != null:
		return
	var font = hud._small_font()
	panel = PanelContainer.new()
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_stylebox_override("panel", hud._glass(Color(0.06, 0.12, 0.18, 0.82), Color(0.55, 1.0, 1.0, 0.5), 10, 6))
	hud.layer.add_child(panel)
	var column = VBoxContainer.new()
	column.add_constant_override("separation", 6)
	panel.add_child(column)

	var top = HBoxContainer.new()
	column.add_child(top)
	title = Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_color_override("font_color", Color(1, 1, 1))
	top.add_child(title)
	var close_button = _button("Close", "close")
	top.add_child(close_button)

	var body = HBoxContainer.new()
	body.add_constant_override("separation", 12)
	column.add_child(body)

	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_constant_override("hseparation", 12)
	grid.add_constant_override("vseparation", 4)
	body.add_child(grid)
	for row in ROWS:
		var field = row[1]
		var box = VBoxContainer.new()
		box.rect_min_size = Vector2(200, 0)
		box.add_constant_override("separation", 1)
		grid.add_child(box)
		rows[field] = box
		var label = Label.new()
		label.add_color_override("font_color", Color(0.85, 1.0, 1.0))
		if font != null:
			label.add_font_override("font", font)
		box.add_child(label)
		value_labels[field] = label
		var slider
		if row[2] == "color":
			slider = _color_slider(box)
		else:
			slider = _plain_slider(box)
		var f = FireworksScript.FIELDS[field]
		slider.min_value = f[1]
		slider.max_value = f[2]
		slider.step = 1
		slider.connect("value_changed", self, "_on_slider", [field])
		sliders[field] = slider

	var right = VBoxContainer.new()
	right.add_constant_override("separation", 6)
	body.add_child(right)
	_make_preview(right)
	var hint = Label.new()
	hint.text = "Preview: fires over and over as you change things"
	hint.add_color_override("font_color", Color(0.85, 1.0, 1.0, 0.7))
	if font != null:
		hint.add_font_override("font", font)
	right.add_child(hint)
	var fx_grid = GridContainer.new()
	fx_grid.columns = 2
	fx_grid.add_constant_override("hseparation", 10)
	right.add_child(fx_grid)
	for fx in FireworksScript.FX_NAMES:
		checks[fx[0]] = _check_box(fx_grid, fx[1], fx[0], font)
	checks["inshows"] = _check_box(fx_grid, "Joins shows", "inshows", font)
	hud._add_tooltip(checks["inshows"], "Joins shows", "Fires in !fireworks shows and the shows people buy with wolf coins. !fwfire and Save and fire still work when it is off.")

	var bottom = HBoxContainer.new()
	bottom.add_constant_override("separation", 6)
	column.add_child(bottom)
	status = Label.new()
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_color_override("font_color", Color(1.0, 0.95, 0.7))
	if font != null:
		status.add_font_override("font", font)
	bottom.add_child(status)
	bottom.add_child(_button("Defaults", "defaults"))
	bottom.add_child(_button("Undo changes", "revert"))
	bottom.add_child(_button("Save", "save"))
	bottom.add_child(_button("Save and fire", "fire"))


func _button(text, action):
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	hud._glass_button(b)
	b.connect("pressed", self, "_on_button", [action])
	return b


func _check_box(parent, text, key, font):
	var c = CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.add_color_override("font_color", Color(1, 1, 1))
	c.add_color_override("font_color_hover", Color(1, 1, 1))
	c.add_color_override("font_color_pressed", Color(1, 1, 1))
	if font != null:
		c.add_font_override("font", font)
	c.connect("toggled", self, "_on_check", [key])
	parent.add_child(c)
	return c


func _plain_slider(parent):
	var slider = HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	slider.rect_min_size = Vector2(200, 14)
	var track = hud._glass(Color(1, 1, 1, 0.12), Color(0.55, 1.0, 1.0, 0.45), 3, 0)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	slider.add_stylebox_override("slider", track)
	var fill = hud._glass(Color(0.3, 1.0, 1.0, 0.35), Color(0.55, 1.0, 1.0, 0.0), 3, 0)
	fill.content_margin_top = 2
	fill.content_margin_bottom = 2
	slider.add_stylebox_override("grabber_area", fill)
	slider.add_stylebox_override("grabber_area_highlight", fill)
	slider.add_icon_override("grabber", hud._knob(false))
	slider.add_icon_override("grabber_highlight", hud._knob(true))
	parent.add_child(slider)
	return slider


# a slider over a rainbow, white at the left end (like the chat color slider)
func _color_slider(parent):
	var track = Control.new()
	track.rect_min_size = Vector2(200, 14)
	parent.add_child(track)
	var rainbow = TextureRect.new()
	rainbow.texture = _rainbow()
	rainbow.expand = true
	rainbow.stretch_mode = TextureRect.STRETCH_SCALE
	rainbow.anchor_right = 1.0
	rainbow.anchor_bottom = 1.0
	rainbow.margin_top = 3
	rainbow.margin_bottom = -3
	rainbow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(rainbow)
	var slider = HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	slider.anchor_right = 1.0
	slider.anchor_bottom = 1.0
	slider.add_stylebox_override("slider", StyleBoxEmpty.new())
	slider.add_stylebox_override("grabber_area", StyleBoxEmpty.new())
	slider.add_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	slider.add_icon_override("grabber", hud._knob(false))
	slider.add_icon_override("grabber_highlight", hud._knob(true))
	track.add_child(slider)
	return slider


func _rainbow():
	var gradient = Gradient.new()
	var colors = PoolColorArray()
	var offsets = PoolRealArray()
	var white_end = FireworksScript.WHITE_END / 1000.0
	colors.append(Color(1, 1, 1))
	offsets.append(0.0)
	colors.append(Color(1, 1, 1))
	offsets.append(white_end - 0.002)
	for k in range(7):
		colors.append(Color.from_hsv(k / 6.0, 0.85, 1.0))
		offsets.append(white_end + (1.0 - white_end) * k / 6.0)
	gradient.offsets = offsets
	gradient.colors = colors
	var tex = GradientTexture.new()
	tex.gradient = gradient
	tex.width = 256
	return tex


# --- the values ---

func _show_settings():
	for field in sliders.keys():
		sliders[field].set_block_signals(true)
		sliders[field].value = settings[field]
		sliders[field].set_block_signals(false)
	for key in checks.keys():
		checks[key].set_block_signals(true)
		if str(key) == "inshows":
			checks[key].pressed = settings[FireworksScript.F_INSHOWS] == 1
		else:
			checks[key].pressed = (settings[FireworksScript.F_EFFECTS] & key) != 0
		checks[key].set_block_signals(false)
	_update_labels()


func _update_labels():
	for row in ROWS:
		var field = row[1]
		var v = settings[field]
		var text = row[0] + ": "
		match row[2]:
			"names":
				var names = FireworksScript.SHAPES if row[3] == "SHAPES" else FireworksScript.MODES
				text += names[clamp(v, 0, names.size() - 1)]
			"color":
				text = row[0] + (": white" if v < FireworksScript.WHITE_END else " (the label shows it)")
			"num":
				text += str(v) + row[3]
			"tenths":
				text += ("%.1f" % (v / 10.0)) + row[3]
		value_labels[field].text = text
		if row[2] == "color":
			value_labels[field].add_color_override("font_color", FireworksScript.slider_color(v).linear_interpolate(Color(1, 1, 1), 0.25))
	# the second color only counts in "Two colors"; the colors don't count in "Rainbow" and "Random"
	var mode = settings[FireworksScript.F_MODE]
	rows[FireworksScript.F_COLOR].modulate.a = 1.0 if mode <= 1 else 0.4
	rows[FireworksScript.F_COLOR2].modulate.a = 1.0 if mode == 1 else 0.4
	if settings != saved:
		_set_status("Not saved yet.")
	elif status != null and status.text == "Not saved yet.":
		_set_status("")


func _on_slider(value, field):
	settings[field] = int(value)
	_update_labels()
	restart_in = RESTART_DELAY


func _on_check(on, key):
	if str(key) == "inshows":
		settings[FireworksScript.F_INSHOWS] = 1 if on else 0
	elif on:
		settings[FireworksScript.F_EFFECTS] |= key
	else:
		settings[FireworksScript.F_EFFECTS] &= ~key
	_update_labels()
	restart_in = RESTART_DELAY


func _on_button(action):
	match action:
		"close":
			close()
		"defaults":
			settings = FireworksScript.default_settings()
			_show_settings()
			_restart_preview()
		"revert":
			settings = saved.duplicate()
			_show_settings()
			_restart_preview()
		"save":
			_save()
		"fire":
			if settings != saved and not _save():
				return
			fire_in = 0.5 # just after the save, so the server fires the new settings
			_set_status("Fired!")


func _save():
	if not _send("!fwset " + str(open_id) + " " + FireworksScript.settings_text(settings)):
		return false
	saved = settings.duplicate()
	var item = hud.map_themes.launcher(open_id)
	if item != null:
		item[5] = saved.duplicate() # the server's new list follows; until then this is what we know
	_set_status("Saved.")
	return true


func _send(text):
	if hud._send_hidden(text):
		return true
	_set_status("Couldn't send it: this only works on the server.")
	return false


func _set_status(text):
	if status != null:
		status.text = text


# --- the preview: its own little night world with a launcher in it ---

func _make_preview(parent):
	preview_container = ViewportContainer.new()
	preview_container.stretch = true
	preview_container.rect_min_size = PREVIEW_SIZE
	preview_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(preview_container)
	preview_viewport = Viewport.new()
	preview_viewport.size = PREVIEW_SIZE
	preview_viewport.own_world = true
	preview_viewport.hdr = true
	preview_viewport.msaa = Viewport.MSAA_2X
	preview_viewport.render_target_update_mode = Viewport.UPDATE_ALWAYS
	preview_container.add_child(preview_viewport)


func _start_preview():
	_stop_preview()
	preview_world = Spatial.new()
	preview_world.name = "PreviewWorld"
	preview_viewport.add_child(preview_world)
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.08)
	env.ambient_light_color = Color(0.35, 0.4, 0.55)
	env.ambient_light_energy = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.1
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 0.9
	var world_env = WorldEnvironment.new()
	world_env.environment = env
	preview_world.add_child(world_env)
	var sun = DirectionalLight.new()
	sun.light_energy = 0.4
	sun.rotation_degrees = Vector3(-50, 30, 0)
	preview_world.add_child(sun)
	var ground = MeshInstance.new()
	var plane = PlaneMesh.new()
	plane.size = Vector2(160, 160)
	ground.mesh = plane
	var ground_mat = SpatialMaterial.new()
	ground_mat.albedo_color = Color(0.08, 0.12, 0.1)
	ground.material_override = ground_mat
	preview_world.add_child(ground)
	var launcher = MeshInstance.new()
	launcher.mesh = hud.map_themes._mesh(MapThemesScript.KIND_LAUNCHER, 0)
	preview_world.add_child(launcher)
	preview_camera = Camera.new()
	preview_camera.fov = 55
	preview_camera.far = 600
	preview_world.add_child(preview_camera)
	preview_camera.current = true
	engine = FireworksScript.new()
	engine.name = "PreviewFireworks"
	engine.preview_root = preview_world
	add_child(engine)
	_restart_preview()


func _stop_preview():
	if engine != null and is_instance_valid(engine):
		engine.stop_all()
		engine.queue_free()
	engine = null
	if preview_world != null and is_instance_valid(preview_world):
		preview_world.queue_free()
	preview_world = null
	preview_camera = null


func _restart_preview():
	restart_in = -1.0
	loop_in = -1.0
	if engine == null:
		return
	engine.stop_all()
	_frame_camera()
	engine.schedule(Vector3(0, MapThemesScript.LAUNCHER_TOP, 0), settings.duplicate(), randi() & 0x7fffff, open_id, true)


# far enough back to see from the launcher to the top of the burst, and the lean
func _frame_camera():
	if preview_camera == null:
		return
	var h = settings[FireworksScript.F_HEIGHT]
	var r = settings[FireworksScript.F_SIZE]
	var lean = h * sin(deg2rad(settings[FireworksScript.F_SPREAD]))
	var tall = h + r + 3.0
	var wide = max(tall, (lean + r) * 2.0 + 4.0)
	var dist = wide / 2.0 / tan(deg2rad(preview_camera.fov / 2.0)) * 1.12
	var mid = Vector3(0, tall / 2.0, 0)
	preview_camera.look_at_from_position(mid + Vector3(0, tall * 0.08, dist), mid, Vector3.UP)
