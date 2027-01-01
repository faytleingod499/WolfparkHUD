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
const DROPDOWN_HEIGHT = 260
const SET_COLUMNS = 6
const PRESET_DROP = -2 # the drop-down code for the presets list (the others are setting fields)
const LAYOUT_DROP = -3 # the saved layouts list
const PRESET_MAX = 30 # the server's limit

# label, settings field, how to show it (names / color / num / tenths), unit or names
const ROWS = [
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
var delay_label = null
var delay_hours = null # the start delay as three number boxes
var delay_minutes = null
var delay_seconds = null
var drop_buttons = {} # field -> the drop-down's button (shape, shape mode)
var drop_list = null # the open drop-down's list panel
var drop_field = -1
var drop_scroll = null
var drop_items = null
var set_box = null # the "which shapes" pick-list
var set_buttons = {} # shape number -> its toggle button

var preset_edit = null # the name box
var layout_edit = null # the layout name box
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


func _check():
	var near = _near()
	if open_id != -1:
		# the launcher was removed, or the admin is no longer one: close
		if not _allowed() or hud.map_themes.launcher(open_id) == null:
			close()
		return
	var show = near != null and not _chatting() and not _managing()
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


# the show manager is open (it has its own button for this menu)
func _managing():
	return hud.show_manager != null and hud.show_manager.is_open and not hud.show_manager.watching


func _typing_in_menu():
	if panel == null or not is_instance_valid(panel):
		return false
	var focus = panel.get_focus_owner()
	return focus != null and (focus is LineEdit or focus is TextEdit)


func _input(event):
	if event is InputEventMouseButton and event.pressed and drop_list != null and is_instance_valid(drop_list):
		var inside = drop_list.get_global_rect().has_point(event.position)
		var on_button = drop_field in drop_buttons and drop_buttons[drop_field].get_global_rect().has_point(event.position)
		if not inside and not on_button:
			_close_drop()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if open_id != -1:
		if drop_list != null and event.scancode == KEY_ESCAPE:
			_close_drop()
			get_tree().set_input_as_handled()
			return
		if event.scancode == KEY_L and _typing_in_menu():
			return # L is a letter in a name or number box, not the close key
		if event.scancode == KEY_ESCAPE or event.scancode == KEY_L:
			close()
			get_tree().set_input_as_handled()
		return
	if event.scancode != KEY_L or _chatting() or _managing():
		return
	var near = _near()
	if near == null:
		return
	get_tree().set_input_as_handled()
	open(near)


func open(item):
	_make_panel()
	_close_drop()
	if item[4] != open_id:
		fire_in = -1.0 # a Save and fire that waits is for the launcher that was open before
	open_id = item[4]
	saved = item[5].duplicate()
	settings = item[5].duplicate()
	title.text = "Firework launcher " + str(open_id)
	hud._send_hidden("!fwpreset list")
	hud._send_hidden("!fwlayout list")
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
	_close_drop()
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
	_make_drop_row(grid, "Shape mode", FireworksScript.F_SHAPEMODE, font)
	_make_drop_row(grid, "Shape", FireworksScript.F_SHAPE, font)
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

	_make_delay_row(grid, font)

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

	_make_set_box(column, font)
	_make_preset_row(column, font)
	_make_layout_row(column, font)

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


# --- the drop-downs (shape and shape mode) and the list of chosen shapes ---

func _make_drop_row(grid, label_text, field, font):
	var box = VBoxContainer.new()
	box.rect_min_size = Vector2(200, 0)
	box.add_constant_override("separation", 1)
	grid.add_child(box)
	rows[field] = box
	var label = Label.new()
	label.text = label_text
	label.add_color_override("font_color", Color(0.85, 1.0, 1.0))
	if font != null:
		label.add_font_override("font", font)
	box.add_child(label)
	var b = Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.align = Button.ALIGN_LEFT
	b.clip_text = true
	hud._glass_button(b)
	b.connect("pressed", self, "_on_drop_pressed", [field])
	box.add_child(b)
	drop_buttons[field] = b


func _drop_names(field):
	if field == LAYOUT_DROP:
		var layout_names = _layouts().keys()
		layout_names.sort()
		return layout_names
	if field == PRESET_DROP:
		var names = _presets().keys()
		names.sort()
		return names
	return FireworksScript.SHAPE_MODES if field == FireworksScript.F_SHAPEMODE else FireworksScript.SHAPES


func _on_drop_pressed(field):
	if drop_list != null and drop_list.visible and drop_field == field:
		_close_drop()
		return
	_open_drop(field)


func _open_drop(field):
	_close_drop()
	drop_field = field
	var names = _drop_names(field)
	drop_list = PanelContainer.new()
	drop_list.add_stylebox_override("panel", hud._glass(Color(0.05, 0.1, 0.15, 0.97), Color(0.55, 1.0, 1.0, 0.6), 6, 3))
	drop_scroll = ScrollContainer.new()
	drop_scroll.scroll_horizontal_enabled = false
	drop_list.add_child(drop_scroll)
	drop_items = VBoxContainer.new()
	drop_items.add_constant_override("separation", 1)
	drop_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drop_scroll.add_child(drop_items)
	var current = settings[field] if field >= 0 else -1
	for i in range(names.size()):
		var item = Button.new()
		item.text = ("> " if i == current else "") + names[i]
		item.focus_mode = Control.FOCUS_NONE
		item.align = Button.ALIGN_LEFT
		hud._glass_button(item)
		item.connect("pressed", self, "_on_drop_pick", [field, i])
		drop_items.add_child(item)
	var button = drop_buttons[field]
	var want = min(names.size() * 26.0 + 8.0, DROPDOWN_HEIGHT)
	drop_scroll.rect_min_size = Vector2(max(button.rect_size.x, 200), want)
	hud.layer.add_child(drop_list)
	var below = button.get_global_rect().position + Vector2(0, button.rect_size.y + 2)
	var screen = panel.get_viewport_rect().size
	if below.y + want + 12 > screen.y:
		below.y = max(4.0, button.get_global_rect().position.y - want - 12)
	drop_list.rect_global_position = below
	if current > 5 and names.size() > 8:
		call_deferred("_scroll_drop", current)


func _scroll_drop(index):
	if drop_scroll != null and is_instance_valid(drop_scroll):
		drop_scroll.scroll_vertical = int(max(0, index * 27 - 80))


func _close_drop():
	if drop_list != null and is_instance_valid(drop_list):
		drop_list.queue_free()
	drop_list = null
	drop_scroll = null
	drop_items = null
	drop_field = -1


func _on_drop_pick(field, index):
	if field == LAYOUT_DROP:
		var layout_names = _drop_names(field)
		_close_drop()
		if index < layout_names.size():
			layout_edit.text = layout_names[index]
			_set_status("'%s' has %s launcher(s). Press Apply to replace all launchers with it." % [layout_names[index], str(_layouts()[layout_names[index]])])
		return
	if field == PRESET_DROP:
		var names = _drop_names(field)
		_close_drop()
		if index < names.size():
			_load_preset(names[index])
		return
	settings[field] = index
	_close_drop()
	_update_labels()
	restart_in = RESTART_DELAY


func _make_set_box(column, font):
	set_box = VBoxContainer.new()
	set_box.add_constant_override("separation", 3)
	column.add_child(set_box)
	var head = HBoxContainer.new()
	head.add_constant_override("separation", 6)
	set_box.add_child(head)
	var label = Label.new()
	label.text = "Shapes to use (none ticked: all of them in Random)"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_color_override("font_color", Color(0.85, 1.0, 1.0))
	if font != null:
		label.add_font_override("font", font)
	head.add_child(label)
	head.add_child(_button("All", "set_all"))
	head.add_child(_button("None", "set_none"))
	var scroll = ScrollContainer.new()
	scroll.scroll_horizontal_enabled = false
	scroll.rect_min_size = Vector2(560, 104)
	set_box.add_child(scroll)
	var grid = GridContainer.new()
	grid.columns = SET_COLUMNS
	grid.add_constant_override("hseparation", 4)
	grid.add_constant_override("vseparation", 3)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for i in range(FireworksScript.SHAPES.size()):
		var b = Button.new()
		b.text = FireworksScript.SHAPES[i].replace("Letter ", "").replace(" face", "")
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hud._glass_button(b)
		b.connect("toggled", self, "_on_set_toggled", [i])
		grid.add_child(b)
		set_buttons[i] = b


func _on_set_toggled(on, shape):
	var bit = 1 << shape
	if on:
		settings[FireworksScript.F_SHAPESET] |= bit
	else:
		settings[FireworksScript.F_SHAPESET] &= ~bit
	_update_labels()
	restart_in = RESTART_DELAY


# --- saved configurations (kept on this computer; they work for any launcher) ---

func _make_preset_row(column, font):
	var line = HBoxContainer.new()
	line.add_constant_override("separation", 6)
	column.add_child(line)
	var label = Label.new()
	label.text = "Saved launcher settings:"
	label.add_color_override("font_color", Color(0.85, 1.0, 1.0))
	if font != null:
		label.add_font_override("font", font)
	line.add_child(label)
	var pick = Button.new()
	pick.text = "Load..."
	pick.focus_mode = Control.FOCUS_NONE
	pick.rect_min_size = Vector2(110, 0)
	hud._glass_button(pick)
	pick.connect("pressed", self, "_on_drop_pressed", [PRESET_DROP])
	line.add_child(pick)
	drop_buttons[PRESET_DROP] = pick
	preset_edit = LineEdit.new()
	preset_edit.placeholder_text = "name"
	preset_edit.max_length = 24
	preset_edit.rect_min_size = Vector2(160, 0)
	line.add_child(preset_edit)
	line.add_child(_button("Save as", "preset_save"))
	line.add_child(_button("Delete", "preset_delete"))
	hud._add_tooltip(pick, "Saved launcher settings", "Type a name and press Save as to keep this launcher's settings. Load... brings them back (press Save to use them on this launcher). For a whole set of launchers use Saved layouts below.")


# saved layouts: every launcher (where it stands and its settings), kept by the server in fireworklayouts.txt;
# the list (name -> launcher count) comes as wpl: lines
func _make_layout_row(column, font):
	var line = HBoxContainer.new()
	line.add_constant_override("separation", 6)
	column.add_child(line)
	var label = Label.new()
	label.text = "Saved layouts (all launchers):"
	label.add_color_override("font_color", Color(0.85, 1.0, 1.0))
	if font != null:
		label.add_font_override("font", font)
	line.add_child(label)
	var pick = Button.new()
	pick.text = "Choose..."
	pick.focus_mode = Control.FOCUS_NONE
	pick.rect_min_size = Vector2(110, 0)
	hud._glass_button(pick)
	pick.connect("pressed", self, "_on_drop_pressed", [LAYOUT_DROP])
	line.add_child(pick)
	drop_buttons[LAYOUT_DROP] = pick
	layout_edit = LineEdit.new()
	layout_edit.placeholder_text = "name"
	layout_edit.max_length = 24
	layout_edit.rect_min_size = Vector2(160, 0)
	line.add_child(layout_edit)
	line.add_child(_button("Save layout", "layout_save"))
	line.add_child(_button("Apply", "layout_apply"))
	line.add_child(_button("Delete", "layout_delete"))
	hud._add_tooltip(pick, "Saved layouts", "Save layout keeps EVERY launcher on the map (up to 100): where each stands and all its settings, under the name. Apply replaces all launchers on the map with a saved layout. Kept on the server (fireworklayouts.txt).")


func _layouts():
	return hud.map_themes.fw_layouts if hud != null and hud.map_themes != null else {}


func _layout_name():
	return _clean_name(layout_edit.text)


func _layout_found(name):
	for key in _layouts().keys():
		if str(key).to_lower() == name.to_lower():
			return str(key)
	return ""


func _on_layout(action):
	var name = _layout_name()
	if name == "":
		_set_status("Type a layout name first.")
		return
	if action == "save":
		if _layout_found(name) == "" and _layouts().size() >= 20:
			_set_status("Too many saved layouts (20): delete one first.")
			return
		if _send("!fwlayout save " + name):
			_set_status("Saving layout '" + name + "'...")
	else:
		var found = _layout_found(name)
		if found == "":
			_set_status("No saved layout called '" + name + "'.")
			return
		if action == "apply":
			if _send("!fwlayout apply " + found):
				_set_status("Applied '" + found + "': all launchers replaced. Close this menu and look around.")
				close()
		elif _send("!fwlayout delete " + found):
			layout_edit.text = ""
			_set_status("Deleted layout '" + found + "'.")


# the server's rule: letters, digits, _ and -, at most 24; spaces become _
func _clean_name(text):
	var name = ""
	for c in text.strip_edges():
		if c == " ":
			name += "_"
		elif (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_":
			name += c
	return name.left(24)


# the server keeps them (fireworkpresets.txt) and sends the list as wpq: lines, which map_themes collects
func _presets():
	return hud.map_themes.fw_presets if hud != null and hud.map_themes != null else {}


func _preset_name():
	return _clean_name(preset_edit.text)


func _save_preset():
	var name = _preset_name()
	if name == "":
		_set_status("Type a name first.")
		return
	var have = _presets()
	var replaced = false
	for key in have.keys():
		if str(key).to_lower() == name.to_lower():
			replaced = true
	if not replaced and have.size() >= PRESET_MAX:
		_set_status("Too many saved configurations (%d): delete one first." % PRESET_MAX)
		return
	if _send("!fwpreset save " + name + " " + FireworksScript.settings_text(settings)):
		_set_status(("Replaced " if replaced else "Saved ") + "'" + name + "'.")


func _load_preset(name):
	var have = _presets()
	if not have.has(name):
		return
	var loaded = FireworksScript.parse_settings(have[name])
	loaded[0] = settings[0] # the version stays what this launcher has
	settings = loaded
	preset_edit.text = name
	_show_settings()
	_restart_preview()
	_set_status("Loaded '" + name + "'. Press Save to use it on this launcher.")


func _delete_preset():
	var name = _preset_name()
	var found = ""
	for key in _presets().keys():
		if str(key).to_lower() == name.to_lower():
			found = str(key)
	if found == "":
		_set_status("No saved configuration called '" + name + "'.")
		return
	if _send("!fwpreset delete " + found):
		preset_edit.text = ""
		_set_status("Deleted '" + found + "'.")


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
	_drop_delay_focus()
	for field in sliders.keys():
		sliders[field].set_block_signals(true)
		sliders[field].value = settings[field]
		sliders[field].set_block_signals(false)
	for shape in set_buttons.keys():
		set_buttons[shape].set_block_signals(true)
		set_buttons[shape].pressed = (settings[FireworksScript.F_SHAPESET] >> shape) & 1 == 1
		set_buttons[shape].set_block_signals(false)
	for key in checks.keys():
		checks[key].set_block_signals(true)
		if str(key) == "inshows":
			checks[key].pressed = settings[FireworksScript.F_INSHOWS] == 1
		else:
			checks[key].pressed = (settings[FireworksScript.F_EFFECTS] & key) != 0
		checks[key].set_block_signals(false)
	_update_labels()


# A delay box that is still being typed in keeps its text (see _update_labels). When other settings come in (another launcher,
# a saved set, Defaults, Undo) that text belongs to the old ones: it would be saved over the new launcher's delay.
func _drop_delay_focus():
	if delay_hours == null:
		return
	_fill_delay_boxes() # first, because leaving a box takes over what is in it
	for edit in [delay_hours, delay_minutes, delay_seconds]:
		if edit.has_focus():
			edit.release_focus()


func _update_labels():
	if delay_hours != null and not (delay_hours.has_focus() or delay_minutes.has_focus() or delay_seconds.has_focus()):
		_fill_delay_boxes()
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
	if delay_label != null:
		delay_label.text = "Start delay in shows: " + _time_text(settings[FireworksScript.F_DELAY])
	var mode_shape = settings[FireworksScript.F_SHAPEMODE]
	for field in drop_buttons.keys():
		if field < 0:
			continue # the saved-configurations button keeps its own text
		var names = _drop_names(field)
		drop_buttons[field].text = names[clamp(settings[field], 0, names.size() - 1)] + "   v"
	rows[FireworksScript.F_SHAPE].get_child(0).text = "Shape" if mode_shape == 0 else "Shape (when none are ticked)"
	rows[FireworksScript.F_SHAPE].modulate.a = 1.0 if mode_shape != 2 else 0.4
	if set_box != null:
		var was = set_box.visible
		set_box.visible = mode_shape != 0
		if was != set_box.visible and panel != null:
			panel.rect_size = Vector2()
			call_deferred("_center")
	# the second color only counts in "Two colors"; the colors don't count in "Rainbow" and "Random"
	var mode = settings[FireworksScript.F_MODE]
	rows[FireworksScript.F_COLOR].modulate.a = 1.0 if mode <= 1 else 0.4
	rows[FireworksScript.F_COLOR2].modulate.a = 1.0 if mode == 1 else 0.4
	if settings != saved:
		_set_status("Not saved yet.")
	elif status != null and status.text == "Not saved yet.":
		_set_status("")




static func _delay_tenths(seconds):
	return int(clamp(round(seconds * 10.0), 0, FireworksScript.FIELDS[FireworksScript.F_DELAY][2]))


static func _time_text(tenths):
	if tenths < 600:
		return "%.1f s" % (tenths / 10.0)
	var total = int(round(tenths / 10.0))
	var hours = total / 3600
	var minutes = (total % 3600) / 60
	var seconds = total % 60
	var text = ""
	if hours > 0:
		text += str(hours) + " h "
	if minutes > 0:
		text += str(minutes) + " min "
	if seconds > 0:
		text += str(seconds) + " s"
	return text.strip_edges()


func _make_delay_row(grid, font):
	var box = VBoxContainer.new()
	box.rect_min_size = Vector2(200, 0)
	box.add_constant_override("separation", 1)
	grid.add_child(box)
	rows[FireworksScript.F_DELAY] = box
	delay_label = Label.new()
	delay_label.add_color_override("font_color", Color(0.85, 1.0, 1.0))
	if font != null:
		delay_label.add_font_override("font", font)
	box.add_child(delay_label)
	var line = HBoxContainer.new()
	line.add_constant_override("separation", 4)
	box.add_child(line)
	delay_hours = _delay_box(line, "h", font, 1, false)
	delay_minutes = _delay_box(line, "min", font, 59, false)
	delay_seconds = _delay_box(line, "s", font, 59, true)


# one number box with its unit after it
func _delay_box(line, unit, font, highest, with_dot):
	var edit = LineEdit.new()
	edit.max_length = 4
	edit.connect("text_changed", self, "_on_delay_typing", [edit, highest, with_dot])
	edit.align = LineEdit.ALIGN_RIGHT
	edit.rect_min_size = Vector2(46, 0)
	edit.connect("text_entered", self, "_on_delay_entered", [edit])
	edit.connect("focus_exited", self, "_apply_delay_boxes")
	edit.connect("focus_entered", self, "_on_delay_focus", [edit])
	line.add_child(edit)
	var label = Label.new()
	label.text = unit
	label.add_color_override("font_color", Color(0.85, 1.0, 1.0, 0.8))
	if font != null:
		label.add_font_override("font", font)
	line.add_child(label)
	return edit


# keeps the box to digits (and one decimal point in the seconds) and never above its highest value (59 for min and s)
func _on_delay_typing(text, edit, highest, with_dot):
	var clean = ""
	var dot = false
	for c in text:
		if c in "0123456789":
			clean += c
		elif c == "." and with_dot and not dot:
			clean += c
			dot = true
	if clean != "" and clean != "." and float(clean) > highest:
		clean = str(highest)
	if clean != text:
		edit.text = clean
		edit.caret_position = clean.length()
	_apply_delay_boxes(false) # take the number while it is typed: the buttons don't take focus, so leaving the box never fires


# clicking into a box clears it, whatever number is in it, so there is nothing to delete first
# (leaving it empty counts as 0, and it shows the saved value again when you click out)
func _on_delay_focus(edit):
	edit.text = ""


func _on_delay_entered(_text, edit):
	edit.release_focus()
	_apply_delay_boxes()


# hours, minutes and seconds added together (a box left empty counts as 0; seconds may have a decimal)
func _apply_delay_boxes(refill = true):
	if delay_hours == null:
		return
	var h = _box_number(delay_hours.text)
	var m = _box_number(delay_minutes.text)
	var sec = _box_number(delay_seconds.text)
	if h >= 0 and m >= 0 and sec >= 0:
		var tenths = _delay_tenths(h * 3600.0 + m * 60.0 + sec)
		if tenths != settings[FireworksScript.F_DELAY]:
			settings[FireworksScript.F_DELAY] = tenths
			restart_in = RESTART_DELAY
	_update_labels()
	if refill:
		_fill_delay_boxes()


# -1 when the text isn't a number
static func _box_number(text):
	var t = text.strip_edges()
	if t == "":
		return 0.0
	if not t.is_valid_float():
		return -1.0
	return max(0.0, float(t))


# puts the saved delay into the three boxes, spread out (90 s shows as 1 min 30 s)
func _fill_delay_boxes():
	if delay_hours == null:
		return
	var tenths = settings[FireworksScript.F_DELAY]
	var total = tenths / 10
	delay_hours.text = str(total / 3600)
	delay_minutes.text = str((total % 3600) / 60)
	delay_seconds.text = str(total % 60) if tenths % 10 == 0 else "%.1f" % ((tenths % 600) / 10.0)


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
	if action in ["save", "fire"]:
		_apply_delay_boxes() # whatever is still in a delay box counts
	match action:
		"close":
			close()
		"set_all":
			settings[FireworksScript.F_SHAPESET] = (1 << FireworksScript.SHAPES.size()) - 1
			_show_settings()
			restart_in = RESTART_DELAY
		"set_none":
			settings[FireworksScript.F_SHAPESET] = 0
			_show_settings()
			restart_in = RESTART_DELAY
		"layout_save":
			_on_layout("save")
		"layout_apply":
			_on_layout("apply")
		"layout_delete":
			_on_layout("delete")
		"preset_save":
			_save_preset()
		"preset_delete":
			_delete_preset()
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
