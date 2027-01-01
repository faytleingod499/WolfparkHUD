extends Node
# Fireworks Show Manager (admins only): layouts on a grid, drawn in the world. See MapThemes.Grid.cs on the server.
# A layout has a center; its launchers sit on spots 0.94 m apart (a launcher's width), counted from the center.
# Nine spots (3 x 3) make one grid square. Click a free spot to place, press on a launcher and release on another spot to move it.
# The grid lights up around the mouse but always lies flat at one height: it starts at the feet of the admin who opens this,
# and only Q and E raise and lower it. While a layout is open you look straight down from above and move
# with WASD (Shift is faster, the mouse wheel zooms).

const FireworksScript = preload("res://mods/WolfparkHUD/fireworks.gd")
const TimelineScript = preload("res://mods/WolfparkHUD/show_timeline.gd")
const GlyphScript = preload("res://mods/WolfparkHUD/glyphs.gd")
const NAME_LENGTH = 24 # the server cuts longer names
const LOCK_ID = "WOLFPARK_SHOW"
const SPOT = 0.94
const SQUARES = 5 # grid squares drawn each way around the cursor
const LEVEL = 0.25 # meters one press of Q or E moves the grid
const MAX_LEVEL = 200
const MAX_SPOT = 1000 # the server's limit, spots either way from the center (940 m: the whole map with its ocean)
const LAUNCHER_BOX = Vector3(0.94, 0.7, 0.94)
const PENDING_TIME = 6.0 # a launcher you just placed shows as an outline until the server's list has it
const CAM_MIN = 4.0
const CAM_MAX = 150.0
const CAM_START = 16.0
const CAM_CUT = 3.0 # from above, everything higher than this over the grid is cut away (treetops, roofs)
const MODE_PLACE = 0
const MODE_GRAB = 1
const MODE_SELECT = 2

var hud = null
var panel = null
var title = null
var status = null
var layout_drop = null
var pull_drop = null # what to pull onto the grid: the loose launchers, or a saved layout
var pull_names = []
var name_edit = null
var list = null
var listed = [] # the launcher ids in the list, in its order
var by_id = {} # launcher id -> its item, see _item
var by_id_for = null
var time_panel = null # the timeline along the bottom (show_timeline.gd)
var timeline = null
var time_label = null
var time_check = null
var info_label = null
var copy_check = null
var mode_buttons = []
var locked_hud = null

var making = "" # the new layout the server was asked for: nothing is placed until it is there, and then it is the open one
var making_left = 0.0
var watching = false # a show plays: the window is folded down to the timeline and you can walk around
var play_wait = 0.0 # seconds until Play can be pressed again (every press is a few chat lines for everyone)
var test_show = false # the last show that was played is only on this screen
var play_button = null
var play_sel_button = null
var stop_button = null
var edit_button = null
var only_me = null
var clear_sure = 0.0 # seconds left for the second click on Remove all
var away_button = null
var back_button = null
var clear_button = null
var was_playing = false
var layouts = {} # name -> {"center": Vector3, "ids": [launcher ids], "away": how many are put away}
var pending = {}
var pending_parts = 0
var layout = "" # the layout being worked on
var mode = MODE_PLACE
var selected = -1 # launcher id
var grab_id = -1
var is_open = false
var spot = Vector2(0, 0) # the spot under the cursor
var have_spot = false
var level = 0 # the grid's height, in steps from base_y
var base_y = 0.0 # level 0: the ground at your feet when you opened this, or the height of the launcher you grabbed
var base_name = ""
var at_feet = false # the view and the grid are to start where you stand (on opening, and for a new layout)
var key_wait = 0.0 # until a held Q or E steps again
var level_label = null
var birds_check = null
var size_check = null
var sizes = null # how big every burst gets, drawn on the ground (see _update_sizes)
var sizes_for = ""
var ghost_sizes = null # the same for the launcher on the mouse
var ghost_sizes_for = ""
var refreshed = 0 # counts _refresh_ui, which runs whenever a launcher changed
var cam = null # the camera above the grid, while it is used
var cam_at = Vector3() # the point it looks down on
var cam_height = CAM_START
var cam_yaw = 0.0
var cam_layout = "" # the layout it was last moved to
var calm_water = [] # water materials whose shore foam is off while the camera is up there
var marks = null # outlines of the layout's launchers
var marks_for = ""
var waiting_y = {} # spot -> its height
var hover_id = -1 # the launcher under the mouse
var waiting = {} # spot -> seconds left: placed or moved, not in the server's list yet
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
				fresh[name] = {"center": Vector3(int(g[1]), int(g[2]), int(g[3])) / 100.0, "ids": [], "away": 0}
			if g.size() > 4:
				for id in g[4].split(".", false):
					if id.is_valid_integer():
						fresh[name]["ids"].append(int(id))
			if g.size() > 5 and g[5].is_valid_integer():
				fresh[name]["away"] = int(g[5])
	pending.clear()
	pending_parts = 0
	layouts = fresh
	if making != "":
		var made = _same_name(making)
		if made == "":
			_refresh_ui() # an older list: the one with the new layout is still on its way
			return
		making = ""
		layout = made
		at_feet = true
		cam_layout = ""
		selected = -1
		_set_status("Layout " + made + " is ready and open. Launchers you place now go into it.")
	if layout != "" and not layouts.has(layout):
		layout = _same_name(layout)
	if layout == "" and not layouts.empty():
		layout = _nearest_layout()
	_refresh_ui()


# the layout with that name as the server writes it ("" when there is none): it doesn't tell capitals apart
func _same_name(name):
	for n in layouts.keys():
		if n.to_lower() == name.to_lower():
			return n
	return ""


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
	watching = false
	panel.visible = true
	hud._send_hidden("!fwgrid list")
	hud._send_hidden("!fwlayout list")
	_set_status("")
	_refresh_ui()
	cam_layout = ""
	at_feet = true
	call_deferred("_place_panel")
	_lock()


func _place_panel():
	if panel != null and panel.visible:
		var size = panel.get_viewport_rect().size
		panel.rect_position = Vector2(size.x - panel.rect_size.x - 12, 70).floor()
		_place_timeline()


# along the bottom, right of the chat
func _place_timeline():
	if time_panel == null:
		return
	edit_button.visible = watching
	var size = panel.get_viewport_rect().size
	time_panel.visible = is_open and (time_check.pressed or watching)
	time_panel.rect_size = Vector2(size.x * 0.7 - 12, 0)
	time_panel.rect_position = Vector2(size.x * 0.3, size.y - time_panel.rect_size.y - 12).floor()


func close():
	is_open = false
	watching = false
	grab_id = -1
	have_spot = false
	if panel != null:
		panel.visible = false
		time_panel.visible = false
	waiting.clear()
	making = ""
	_not_sure()
	_release_typing()
	_clear_world()
	_stop_camera()
	# a moment later, or the game would take the same press of Escape and open its own menu
	get_tree().create_timer(0.12).connect("timeout", self, "_unlock_late")


func _unlock_late():
	if not is_open or watching:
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
	name_edit.max_length = NAME_LENGTH
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.connect("text_entered", self, "_on_name_entered")
	row2.add_child(name_edit)
	row2.add_child(_button("New layout at my feet", "new"))

	# the whole layout at once: off the map and back, or gone for good
	var row4 = HBoxContainer.new()
	column.add_child(row4)
	away_button = _button("Put away", "away")
	back_button = _button("Bring back", "back")
	clear_button = _button("Remove all", "clear")
	for b in [away_button, back_button, clear_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row4.add_child(b)

	var row3 = HBoxContainer.new()
	column.add_child(row3)
	pull_drop = OptionButton.new()
	pull_drop.focus_mode = Control.FOCUS_NONE
	pull_drop.clip_text = true
	pull_drop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud._glass_button(pull_drop)
	row3.add_child(pull_drop)
	row3.add_child(_button("Pull onto grid", "pull"))

	var modes = HBoxContainer.new()
	column.add_child(modes)
	var names = ["Place", "Grab and move", "Select"]
	for i in range(3):
		var b = _button(names[i], "mode" + str(i))
		b.toggle_mode = true
		b.pressed = i == mode
		modes.add_child(b)
		mode_buttons.append(b)
	birds_check = CheckBox.new()
	birds_check.text = "Look from above"
	birds_check.pressed = true
	birds_check.focus_mode = Control.FOCUS_NONE
	time_check = CheckBox.new()
	time_check.text = "Timeline"
	time_check.pressed = true
	time_check.focus_mode = Control.FOCUS_NONE
	time_check.connect("toggled", self, "_on_time_toggled")
	var checks = HBoxContainer.new()
	checks.add_constant_override("separation", 14)
	checks.add_child(birds_check)
	checks.add_child(time_check)
	size_check = CheckBox.new()
	size_check.text = "Burst sizes"
	size_check.pressed = true
	size_check.focus_mode = Control.FOCUS_NONE
	checks.add_child(size_check)
	column.add_child(checks)
	level_label = Label.new()
	column.add_child(level_label)
	var keys = Label.new()
	keys.text = "WASD move, Shift faster, wheel zooms\nQ up a level, E down a level"
	keys.add_color_override("font_color", Color(0.7, 0.9, 1.0))
	column.add_child(keys)
	copy_check = CheckBox.new()
	copy_check.text = "New launchers copy the selected one's settings"
	copy_check.focus_mode = Control.FOCUS_NONE
	column.add_child(copy_check)

	list = ItemList.new()
	list.rect_min_size = Vector2(300, 150)
	list.allow_reselect = true
	list.focus_mode = Control.FOCUS_NONE
	list.add_color_override("font_color", Color(0.9, 0.95, 1.0))
	list.add_color_override("font_color_selected", Color(1.0, 0.85, 0.35))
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
	_make_timeline()


func _make_timeline():
	time_panel = PanelContainer.new()
	time_panel.visible = false
	time_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	time_panel.add_stylebox_override("panel", hud._glass(Color(0.06, 0.12, 0.18, 0.85), Color(0.55, 1.0, 1.0, 0.5), 10, 6))
	hud.layer.add_child(time_panel)
	var column = VBoxContainer.new()
	column.add_constant_override("separation", 4)
	time_panel.add_child(column)
	var top = HBoxContainer.new()
	column.add_child(top)
	time_label = Label.new()
	time_label.clip_text = true
	time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(time_label)
	only_me = CheckBox.new()
	only_me.text = "Only for me"
	only_me.focus_mode = Control.FOCUS_NONE
	top.add_child(only_me)
	play_button = _button("Play from 0:00", "play")
	play_sel_button = _button("Play from selected", "play_sel")
	stop_button = _button("Stop", "stop")
	edit_button = _button("Back to editing", "unwatch")
	for b in [play_button, play_sel_button, stop_button, edit_button, _button("Show all", "time_all")]:
		top.add_child(b)
	timeline = TimelineScript.new()
	timeline.manager = self
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(timeline)
	timeline.connect("minimum_size_changed", self, "_place_timeline_soon")


func _place_timeline_soon():
	call_deferred("_place_timeline")


func _on_time_toggled(_on):
	_place_timeline()


# the line over the timeline: the bar under the mouse, or else the whole show
func timeline_text():
	if timeline == null:
		return
	var b = timeline.bar_of(timeline.hover)
	if b == null:
		b = timeline.bar_of(selected)
	var text = "Show length " + timeline.time_text(timeline.length, true) + "   " + str(timeline.bars.size()) + (" launcher" if timeline.bars.size() == 1 else " launchers")
	if b != null:
		text += "   |   Launcher " + str(b["id"]) + " (" + b["name"] + "): " + timeline.time_text(b["start"], true) + " to " + timeline.time_text(b["end"], true)
	elif _item(selected) != null:
		text += "   |   Launcher " + str(selected) + " does not join shows"
	var now = show_time()
	if now >= 0.0 and now <= timeline.length:
		text = "Playing " + timeline.time_text(now) + " of " + text.substr(12)
	time_label.text = text
	play_button.text = "Play from " + timeline.time_text(timeline.mark, true)
	play_button.disabled = timeline.bars.empty() or play_wait > 0.0
	play_sel_button.disabled = timeline.bar_of(selected) == null or play_wait > 0.0
	stop_button.disabled = not _fireworks_busy()


func _fireworks_busy():
	return hud.map_themes != null and hud.map_themes.fireworks != null and hud.map_themes.fireworks.busy()


# Starts the show at the green mark, as if it had been going that long. Everyone sees it, or only this screen ("Only for me").
# The window folds down to the timeline meanwhile: from above, and standing still, there is little to see of a show.
func _play(seconds):
	if timeline.bars.empty() or play_wait > 0.0 or hud.map_themes == null:
		return
	if hud.map_themes.local_off:
		_set_status("Your weather and themes are turned off, and fireworks with them. Turn them on with the cloud button.")
		return
	timeline.set_mark(seconds)
	if only_me.pressed:
		var ids = []
		for b in timeline.bars:
			ids.append(str(b["id"]))
		hud.map_themes.fireworks.take_show("wpk:%d:%s:%d:1" % [randi() % 2000000000 + 1, PoolStringArray(ids).join("-"), int(round(timeline.mark * 10.0))])
	elif not _send("!fireworks %.1f" % timeline.mark):
		return
	test_show = only_me.pressed
	play_wait = 1.0
	_watch()
	timeline_text()


func _stop_show():
	if test_show:
		hud.map_themes.fireworks.take_show("wpk:0:stop")
		test_show = false
	else:
		_send("!fireworks stop")


func _watch():
	if watching:
		return
	watching = true
	grab_id = -1
	have_spot = false
	panel.visible = false
	_not_sure()
	_release_typing()
	_clear_world()
	_stop_camera()
	_unlock()
	_place_timeline()


func _unwatch():
	watching = false
	panel.visible = true
	_lock()
	_refresh_ui()
	call_deferred("_place_panel")


# seconds into the show that is going on, -1 when there is none
func show_time():
	var fw = hud.map_themes.fireworks if hud.map_themes != null else null
	return fw.clock - fw.show_from if fw != null and fw.show_from != null else -1.0


func shape_text(s):
	var F = FireworksScript
	return F.SHAPES[int(clamp(s[F.F_SHAPE], 0, F.SHAPES.size() - 1))] if s[F.F_SHAPEMODE] == 0 else "Several shapes"


# choose a launcher, from the list or the timeline: the view from above goes there
func select(id):
	selected = id
	var item = _item(id)
	if item != null and cam != null:
		cam_at = item[1]
	_refresh_ui()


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
	elif action == "pull":
		_pull()
	elif action == "delete":
		if layout != "" and _send("!fwgrid delete " + _wire_name(layout)):
			_set_status("Deleting layout " + layout + "...")
	elif action == "away" or action == "back" or action == "clear":
		_whole_layout(action)
	elif action == "remove":
		if selected != -1 and _send("!fwgrid remove " + str(selected)):
			selected = -1
	elif action == "play":
		_play(timeline.mark)
	elif action == "play_sel":
		var b = timeline.bar_of(selected)
		if b != null:
			_play(max(0.0, b["start"] - 1.0)) # a moment to look up
	elif action == "stop":
		_stop_show()
	elif action == "unwatch":
		_unwatch()
	elif action == "time_all":
		timeline.show_all()
	elif action == "edit":
		var item = _item(selected)
		if item != null and hud.launcher_menu != null:
			hud.launcher_menu.open(item)


# every launcher of the open layout: away (off the map, the layout keeps them), back, or clear (gone for good, asks first)
func _whole_layout(action):
	if not layouts.has(layout):
		_set_status("Open a layout first.")
		return
	var out = layouts[layout]["ids"].size()
	var stored = layouts[layout]["away"]
	if action == "away" and out == 0:
		_set_status("Layout " + layout + " has no launchers on the map.")
	elif action == "back" and stored == 0:
		_set_status("Layout " + layout + " has no launchers put away.")
	elif action == "clear" and out + stored == 0:
		_set_status("Layout " + layout + " has no launchers.")
	elif action == "clear" and clear_sure <= 0.0:
		clear_sure = 6.0
		clear_button.text = "Sure?"
		_set_status("This removes all " + str(out + stored) + " launchers of " + layout + " for good. Click Sure? to do it.")
		return
	elif _send("!fwgrid " + action + " " + _wire_name(layout)):
		selected = -1
		grab_id = -1
		waiting.clear()
		if action == "away":
			_set_status("Putting away " + str(out) + " launchers. Bring back puts them where they were.")
		elif action == "back":
			_set_status("Bringing back " + str(stored) + " launchers...")
		else:
			_set_status("Removing all launchers of " + layout + "...")
	_not_sure()


func _not_sure():
	clear_sure = 0.0
	if clear_button != null:
		clear_button.text = "Remove all"


# old launchers onto the grid: each goes to the free spot nearest to where it stands
func _pull():
	if layout == "":
		_set_status("Make a layout first, near the old launchers: they are pulled onto its grid.")
		return
	var from = pull_names[pull_drop.selected] if pull_drop.selected >= 0 and pull_drop.selected < pull_names.size() else ""
	if from == "" and _loose_count() == 0:
		_set_status("Every launcher on the map is in a layout already. Choose a saved layout to bring in its launchers.")
		return
	if _send("!fwgrid pull " + _wire_name(layout) + (" " + from if from != "" else "")):
		_set_status("Pulling " + ("the loose launchers" if from == "" else "saved layout " + from) + " onto " + layout + "...")


func _loose_count():
	var n = 0
	for id in _other_ids():
		if _layout_of(id) == "":
			n += 1
	return n


# the choices for Pull onto grid; the one that was chosen stays
func _fill_pull():
	var saved = hud.map_themes.fw_layouts
	var was = pull_names[pull_drop.selected] if pull_drop.selected >= 0 and pull_drop.selected < pull_names.size() else ""
	var names = saved.keys()
	names.sort()
	pull_names = [""] + names
	pull_drop.clear()
	pull_drop.add_item("Loose launchers (" + str(_loose_count()) + ")")
	for n in names:
		pull_drop.add_item("Saved: " + n + " (" + str(saved[n]) + ")")
	pull_drop.select(int(max(0, pull_names.find(was))))


func _on_name_entered(_text):
	_new_layout()


# after typing, the keys belong to the camera again
func _release_typing():
	if name_edit != null and name_edit.has_focus():
		name_edit.release_focus()


func _typing():
	var focus = panel.get_focus_owner()
	return (focus is LineEdit or focus is TextEdit) or hud._typing_field() != null


# the launcher settings menu is open on top of this window, or a list is folded out
func _covered():
	return (hud.launcher_menu != null and hud.launcher_menu.open_id != -1) or layout_drop.get_popup().visible or pull_drop.get_popup().visible


func _clean_name(text):
	var out = ""
	for c in text.strip_edges():
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_":
			out += c
		elif c == " ":
			out += "_"
	return out.left(NAME_LENGTH)


func _wire_name(n):
	return n.replace(" ", "_")


func _new_layout():
	var name = _clean_name(name_edit.text)
	if name == "":
		_set_status("Type a name for the layout first (letters and numbers).")
		return
	if _same_name(name) != "":
		_set_status("There already is a layout called " + _same_name(name) + ". Choose another name, or open it in the Layout list.")
		return
	if layouts.size() >= 20:
		_set_status("There are 20 layouts, the most there can be. Delete one first.")
		return
	var p = _feet()
	if p == null:
		_set_status("I can't find where you stand.")
		return
	making = name # before sending: the answer can come at once
	making_left = 8.0
	grab_id = -1
	waiting.clear()
	_set_status("Making layout " + name + "...")
	if _send("!fwgrid new %s %.2f %.2f %.2f" % [name, p.x, p.y, p.z]):
		name_edit.text = ""
		_release_typing()
	else:
		making = ""


# the ground under your feet, null when there is no player
func _feet():
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		return null
	var p = players[0].global_transform.origin
	var ground = _ground(p + Vector3(0, 0.5, 0), players)
	return Vector3(p.x, ground.y if ground != null else p.y, p.z)


# the layout whose center is nearest to you
func _nearest_layout():
	var p = _feet()
	var best = layouts.keys()[0]
	if p != null:
		for n in layouts.keys():
			if layouts[n]["center"].distance_to(p) < layouts[best]["center"].distance_to(p):
				best = n
	return best


func _on_layout_picked(index):
	if index >= 0 and index < layout_drop.get_item_count():
		layout = layout_drop.get_item_metadata(index)
		_not_sure()
		selected = -1
		grab_id = -1
		waiting.clear()
		_refresh_ui()


func _on_list_picked(index):
	if index >= 0 and index < listed.size():
		select(listed[index])


func _layout_ids():
	if layouts.has(layout):
		var ids = layouts[layout]["ids"].duplicate()
		ids.sort()
		return ids
	return []


# the launcher with that id (looked up every frame, so there is an index of them, made again when the map's list changed)
func _item(id):
	var map = hud.map_themes
	if map == null:
		return null
	var key = str(map.revision) + "/" + str(map.items.size())
	if key != by_id_for:
		by_id_for = key
		by_id = {}
		for item in map.items:
			if item[0] == map.KIND_LAUNCHER:
				by_id[item[4]] = item
	return by_id.get(id)


# launchers on the map that the open layout doesn't have
func _other_ids():
	_item(-1)
	var mine = _layout_ids()
	var ids = []
	for id in by_id.keys():
		if not mine.has(id):
			ids.append(id)
	ids.sort()
	return ids


func _layout_of(id):
	for n in layouts.keys():
		if layouts[n]["ids"].has(id):
			return n
	return ""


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
		# how many launchers it has out, and put away
		var stored = layouts[k]["away"]
		layout_drop.add_item(k + " (" + str(layouts[k]["ids"].size()) + (", " + str(stored) + " away" if stored > 0 else "") + ")")
		layout_drop.set_item_metadata(layout_drop.get_item_count() - 1, k)
		if k == layout:
			at = layout_drop.get_item_count() - 1
	if at != -1:
		layout_drop.select(at)
	var here = layouts.get(layout, {"ids": [], "away": 0})
	away_button.disabled = here["ids"].empty()
	back_button.disabled = here["away"] == 0
	clear_button.disabled = here["ids"].empty() and here["away"] == 0
	_fill_pull()
	list.clear()
	listed = []
	for id in _layout_ids():
		var item = _item(id)
		var text = "Launcher " + str(id)
		if item != null:
			var s = _spot_of(item)
			text += "   spot " + str(int(s.x)) + ", " + str(int(s.y))
			var up = item[1].y - layouts[layout]["center"].y
			if abs(up) >= 0.05:
				text += "   " + ("%+.2f" % up) + " m"
		list.add_item(text)
		listed.append(id)
	# the rest of the map's launchers can be looked at and edited here too (they fire in the same show)
	for id in _other_ids():
		var where = _layout_of(id)
		list.add_item("Launcher " + str(id) + "   " + ("in layout " + where if where != "" else "not in a layout"))
		list.set_item_custom_fg_color(list.get_item_count() - 1, Color(0.62, 0.72, 0.78))
		listed.append(id)
	if listed.has(selected):
		list.select(listed.find(selected))
		list.ensure_current_is_visible()
	var item2 = _item(selected)
	if item2 == null:
		info_label.text = "Pick a launcher in the list, or select one in the world, to see how it is set up."
	else:
		info_label.text = _describe(item2)
	refreshed += 1
	timeline.set_items(by_id.values(), _layout_ids())
	timeline_text()
	signature = _make_signature()


func _signed(n):
	return ("+" if n > 0 else "") + str(n)


func _square(g):
	return int(floor((g + 1) / 3.0))


func _describe(item):
	var s = item[5]
	var F = FireworksScript
	var shape = shape_text(s)
	var t = "Launcher %d: %s, height %d m, %d rocket(s), %d burst(s) every %.1f s\n" % [item[4], shape, s[F.F_HEIGHT], s[F.F_ROCKETS], s[F.F_REPEATS], s[F.F_INTERVAL] / 10.0]
	t += "Start delay %.1f s, takes about %.0f s in all. " % [s[F.F_DELAY] / 10.0, F.launcher_seconds(s)]
	t += "Joins shows: " + ("yes" if s[F.F_INSHOWS] == 1 else "no")
	t += "\nThe burst is about %.0f m wide" % burst_width(s)
	if drift_of(s) > 0.3:
		t += " and can end up %.1f m to any side. Set Spread to 0 to line it up exactly." % drift_of(s)
	else:
		t += ", straight above the launcher."
	return t


func _make_signature():
	var sig = layout
	for id in _layout_ids():
		var item = _item(id)
		sig += "|" + str(id)
		if item != null:
			sig += "@" + str(_spot_of(item)) + str(item[1].y) + str(item[5])
	for id in _other_ids():
		sig += "|" + str(id) + str(_item(id)[5]) + _layout_of(id)
	sig += str(hud.map_themes.fw_layouts)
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
	if time_panel.visible and (show_time() >= 0.0 or was_playing):
		timeline.update() # the red line moves
		timeline_text()
		was_playing = show_time() >= 0.0
	if play_wait > 0.0:
		play_wait -= delta
		if play_wait <= 0.0:
			timeline_text()
	if watching:
		return
	for s in waiting.keys():
		waiting[s] -= delta
		if waiting[s] <= 0.0 or _id_at(s) != -1:
			waiting.erase(s)
	if clear_sure > 0.0:
		clear_sure -= delta
		if clear_sure <= 0.0:
			_not_sure()
	if making != "":
		making_left -= delta
		if making_left <= 0.0:
			_set_status("The server didn't answer, so layout " + making + " may not have been made. Try again.")
			making = ""
			hud._send_hidden("!fwgrid list")
	if not layouts.has(layout):
		_clear_world()
		_stop_camera()
		return
	var busy = _typing() or _covered()
	_move_level(delta, busy)
	_move_camera(delta, busy)
	_update_cursor()
	_update_marks()
	_update_sizes()


func _level_y():
	return base_y + level * LEVEL


# Q up, E down: one step a press, and more while held
func _move_level(delta, busy):
	var dir = 0
	if not busy:
		dir = int(Input.is_key_pressed(KEY_Q)) - int(Input.is_key_pressed(KEY_E))
	if dir == 0:
		key_wait = 0.0
	elif key_wait <= 0.0:
		key_wait = 0.35 if key_wait == 0.0 else 0.08
		level = int(clamp(level + dir, -MAX_LEVEL, MAX_LEVEL))
	else:
		key_wait -= delta
		if key_wait <= 0.0:
			key_wait = -1.0 # held: the next steps come faster
	level_label.text = "Grid level " + _signed(level) + "  (" + ("%+.2f" % (level * LEVEL)) + " m)" if level != 0 else "Grid level 0  (" + base_name + ")"


# --- the camera above the grid ---

func _move_camera(delta, busy):
	if cam_layout != layout:
		cam_layout = layout
		_start_view()
	if not birds_check.pressed:
		_stop_camera()
		return
	if cam == null or not is_instance_valid(cam):
		_start_camera()
		if cam == null:
			return
	if not busy:
		var dir = Vector3(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)), 0, int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W)))
		var speed = cam_height * (2.2 if Input.is_key_pressed(KEY_SHIFT) else 0.8)
		cam_at += dir.normalized().rotated(Vector3.UP, cam_yaw) * speed * delta
	# no farther than the grid goes
	var c = layouts[layout]["center"]
	var reach = MAX_SPOT * SPOT
	cam_at.x = clamp(cam_at.x, c.x - reach, c.x + reach)
	cam_at.z = clamp(cam_at.z, c.z - reach, c.z + reach)
	cam_at.y = _level_y()
	var want = cam_at + Vector3(0, cam_height, 0)
	var at = cam.global_transform.origin
	cam.global_transform = Transform(Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, -PI / 2.0), at.linear_interpolate(want, clamp(delta * 14.0, 0.0, 1.0)))
	# looking straight down, the near plane is a level slice through the world
	cam.near = max(0.1, cam.global_transform.origin.y - _level_y() - CAM_CUT)


# opening this or making a layout starts where you stand, at the height of your feet; picking another layout goes to its center
func _start_view():
	var center = layouts[layout]["center"]
	var feet = _feet() if at_feet else null
	at_feet = false
	level = 0
	cam_at = feet if feet != null else center
	base_y = cam_at.y
	base_name = "your feet" if feet != null else "the layout's center"
	if feet != null and max(abs(feet.x - center.x), abs(feet.z - center.z)) > MAX_SPOT * SPOT:
		_set_status("You are standing outside the grid of " + layout + ". Use New layout at my feet to build here.")


func _start_camera():
	var zone = _zone()
	var old = _camera()
	if zone == null or old == null:
		return
	cam = Camera.new()
	cam.fov = 50.0
	cam.near = 0.1
	cam.far = 1000.0
	# up on the screen is the way you were looking, turned to line up with the grid
	cam_yaw = round(old.global_transform.basis.get_euler().y / (PI / 2.0)) * PI / 2.0
	cam_height = CAM_START
	zone.add_child(cam)
	cam.global_transform.origin = cam_at + Vector3(0, cam_height, 0)
	# with a short view distance (or fog) the ground would vanish from up here
	var env = cam.get_world().environment
	if env != null and env.fog_enabled:
		cam.environment = env.duplicate()
		cam.environment.fog_enabled = false
	cam.current = true
	_calm_water(zone)


# The game's water draws shore foam by comparing depths, which only works with its own camera: cut away from above, the whole
# lake would turn to foam. Its shader has a switch for that part (the underwater view).
func _calm_water(node):
	if node is GeometryInstance:
		var mats = [node.material_override]
		if node is MeshInstance and node.mesh != null:
			for k in range(node.get_surface_material_count()):
				mats.append(node.get_active_material(k))
		elif node is MultiMeshInstance and node.multimesh != null and node.multimesh.mesh != null:
			# the Calico mod turns all the water tiles into one of these
			for k in range(node.multimesh.mesh.get_surface_count()):
				mats.append(node.multimesh.mesh.surface_get_material(k))
		for mat in mats:
			if mat is ShaderMaterial and mat.shader != null and mat.shader.has_param("underwater_vision") \
					and mat.get_shader_param("underwater_vision") != true:
				mat.set_shader_param("underwater_vision", true)
				calm_water.append(mat)
	for child in node.get_children():
		_calm_water(child)


func _stop_camera():
	for mat in calm_water:
		mat.set_shader_param("underwater_vision", false)
	calm_water.clear()
	if cam == null:
		return
	if is_instance_valid(cam):
		cam.current = false
		cam.queue_free()
	cam = null
	for p in get_tree().get_nodes_in_group("controlled_player"):
		var own = p.get("camera")
		if own is Camera and is_instance_valid(own):
			own.current = true


func _camera():
	if cam != null and is_instance_valid(cam):
		return cam
	if hud.map_themes != null and hud.map_themes.snow_node != null and is_instance_valid(hud.map_themes.snow_node):
		return hud.map_themes.snow_node.get_viewport().get_camera()
	var players = get_tree().get_nodes_in_group("controlled_player")
	if not players.empty():
		return players[0].get_viewport().get_camera()
	return null


func _ground(from, ignore = []):
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		return null
	var space = players[0].get_world().direct_space_state
	var hit = space.intersect_ray(from, from + Vector3(0, -40, 0), ignore, 1)
	if hit.empty():
		return null
	return hit["position"]


# over this window or the HUD itself
func _mouse_over_panel():
	for p in [panel, time_panel, hud.panel, hud.tray, hud.compact_button]:
		if p != null and is_instance_valid(p) and p.is_visible_in_tree() and p.get_global_rect().has_point(p.get_viewport().get_mouse_position()):
			return true
	return false


# where the mouse points, as a line through the world: [from, to]
func _mouse_line():
	var c = _camera()
	if c == null or _mouse_over_panel() or _covered():
		return null
	var vp = c.get_viewport()
	var mp = hud.get_viewport().get_mouse_position()
	var main_size = hud.get_viewport().get_visible_rect().size
	if main_size.x > 0 and main_size.y > 0:
		mp = mp * vp.size / main_size
	var from = c.project_ray_origin(mp)
	return [from, from + c.project_ray_normal(mp) * 300.0]


# the launcher the mouse points at, whatever its level
func _id_under(line):
	var best = -1
	var best_d = INF
	for id in _layout_ids():
		var item = _item(id)
		if item == null:
			continue
		var box = AABB(item[1] - Vector3(LAUNCHER_BOX.x / 2.0, 0, LAUNCHER_BOX.z / 2.0), LAUNCHER_BOX)
		if box.intersects_segment(line[0], line[1]):
			var d = item[1].distance_to(line[0])
			if d < best_d:
				best = id
				best_d = d
	return best


func _update_cursor():
	var line = _mouse_line()
	# the mouse only says where on the grid, never how high: the grid is a flat plane at its level
	var hit = null
	if line != null:
		hit = Plane(Vector3.UP, _level_y()).intersects_segment(line[0], line[1])
	var c = layouts[layout]["center"]
	have_spot = false
	hover_id = -1
	if hit != null:
		spot = Vector2(round((hit.x - c.x) / SPOT), round((hit.z - c.z) / SPOT))
		have_spot = abs(spot.x) <= MAX_SPOT and abs(spot.y) <= MAX_SPOT
		hover_id = _id_under(line)
		if hover_id == -1:
			hover_id = _id_at(spot)
	if not have_spot:
		if ghost != null and is_instance_valid(ghost):
			ghost.visible = false
		return
	var anchor = Vector3(_square(spot.x), _square(spot.y), level)
	if anchor != drawn_for or built_layout != layout or grid_mesh == null or not is_instance_valid(grid_mesh):
		drawn_for = anchor
		built_layout = layout
		_build_grid(c, _level_y())
	if grab_id != -1 or mode == MODE_PLACE:
		_show_ghost(Vector3(c.x + spot.x * SPOT, _level_y(), c.z + spot.y * SPOT), _free(spot))
	elif ghost != null and is_instance_valid(ghost):
		ghost.visible = false


func _free(s):
	var id = _id_at(s)
	return (id == -1 or id == grab_id) and not waiting.has(s)


# outlines: the layout's launchers (seen through trees, roofs and the ground), the selected one in gold, new ones in green
func _update_marks():
	var c = layouts[layout]["center"]
	var boxes = []
	for id in _layout_ids():
		var item = _item(id)
		if item != null and id != selected:
			boxes.append([item[1], Color(0.4, 0.95, 1.0, 0.55)])
	for s in waiting.keys():
		boxes.append([Vector3(c.x + s.x * SPOT, waiting_y.get(s, _level_y()), c.z + s.y * SPOT), Color(0.3, 1.0, 0.5, 0.9)])
	var chosen = _item(selected)
	if chosen != null:
		boxes.append([chosen[1], Color(1.0, 0.8, 0.2, 1.0)])
	var key = str(boxes)
	if marks != null and is_instance_valid(marks) and key == marks_for:
		return
	var zone = _zone()
	if zone == null:
		return
	if marks == null or not is_instance_valid(marks):
		marks = _lines_node(zone)
	marks_for = key
	marks.clear()
	if boxes.empty():
		return
	marks.begin(Mesh.PRIMITIVE_LINES)
	for b in boxes:
		marks.set_color(b[1])
		_box_lines(marks, b[0])
	marks.end()


func _box_lines(ig, at):
	var h = SPOT * 0.5
	var corners = [Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)]
	var up = Vector3(0, 0.45, 0)
	for k in range(4):
		var a = at + corners[k]
		var b = at + corners[(k + 1) % 4]
		for pair in [[a, b], [a + up, b + up], [a, a + up]]:
			ig.add_vertex(pair[0])
			ig.add_vertex(pair[1])


# --- how big the bursts get ---
# Flat on the ground under every launcher: a circle as wide as the burst, or for letters, faces, hearts and stars the shape
# itself at its real size. Those always turn to whoever is watching, so lying here with their top to the top of the screen they
# show what someone sees who stands at the bottom of it: a word can be read while it is put together. The dashed line around it
# is how far it can end up, because rockets lean (the Spread setting) and, letters aside, no two bursts are quite the same size.

func _update_sizes():
	if not size_check.pressed:
		for n in [sizes, ghost_sizes]:
			if n != null and is_instance_valid(n):
				n.visible = false
		return
	var zone = _zone()
	if zone == null:
		return
	var yaw = _view_yaw()
	var wide = _line_width()
	var key = str([refreshed, selected, yaw, wide, grab_id])
	if sizes == null or not is_instance_valid(sizes):
		sizes = _lines_node(zone)
		sizes_for = ""
	sizes.visible = true
	if key != sizes_for:
		sizes_for = key
		sizes.clear()
		if by_id.empty():
			sizes.visible = false
			sizes_for = ""
			return _update_ghost_size(zone, yaw, wide)
		sizes.begin(Mesh.PRIMITIVE_TRIANGLES)
		var mine = _layout_ids()
		for id in by_id.keys():
			if id == selected or id == grab_id:
				continue
			var c = timeline._bar_color(by_id[id][5])
			if not mine.has(id):
				c = c.linear_interpolate(Color(0.55, 0.6, 0.65), 0.7)
			_draw_size(sizes, by_id[id][1], by_id[id][5], Color(c.r, c.g, c.b, 0.75), yaw, wide)
		var chosen = _item(selected)
		if chosen != null and selected != grab_id:
			_draw_size(sizes, chosen[1], chosen[5], Color(1.0, 0.8, 0.2, 1.0), yaw, wide * 1.6)
		sizes.end()
	_update_ghost_size(zone, yaw, wide)


# the one on the mouse: what would be placed here, or the launcher that is being moved
func _update_ghost_size(zone, yaw, wide):
	var show = have_spot and ghost != null and is_instance_valid(ghost) and ghost.visible
	if ghost_sizes == null or not is_instance_valid(ghost_sizes):
		ghost_sizes = _lines_node(zone)
		ghost_sizes_for = ""
	ghost_sizes.visible = show
	if not show:
		return
	var from = _item(grab_id) if grab_id != -1 else (_item(selected) if copy_check.pressed else null)
	var s = from[5] if from != null else FireworksScript.default_settings()
	var key = str([s, yaw, wide])
	if key != ghost_sizes_for:
		ghost_sizes_for = key
		ghost_sizes.clear()
		ghost_sizes.begin(Mesh.PRIMITIVE_TRIANGLES)
		_draw_size(ghost_sizes, Vector3(), s, Color(0.4, 1.0, 0.55, 1.0), yaw, wide * 1.3)
		ghost_sizes.end()
	var c = layouts[layout]["center"]
	ghost_sizes.global_transform = Transform(Basis(), Vector3(c.x + spot.x * SPOT, _level_y(), c.z + spot.y * SPOT))


# which way is up on the screen, in quarter turns like the grid
func _view_yaw():
	if cam != null and is_instance_valid(cam):
		return cam_yaw
	var now = _camera()
	return round(now.global_transform.basis.get_euler().y / (PI / 2.0)) * PI / 2.0 if now != null else 0.0


# about three pixels from any height (in steps, so zooming doesn't draw everything again all the time)
func _line_width():
	if cam == null or not is_instance_valid(cam):
		return 0.08
	return 0.0026 * pow(1.3, round(log(cam_height) / log(1.3)))


# meters a burst can end up away from straight above its launcher: the rocket's lean
func drift_of(s):
	return s[FireworksScript.F_HEIGHT] * 1.06 * sin(deg2rad(s[FireworksScript.F_SPREAD]))


# the lines of a shape that stands up facing the viewer, in units of the burst's radius; empty for the round ones
func _flat_shape(s):
	if s[FireworksScript.F_SHAPEMODE] != 0:
		return [] # several shapes: their common circle
	var shape = s[FireworksScript.F_SHAPE]
	if shape >= GlyphScript.FIRST_LETTER:
		return GlyphScript.strokes(shape)
	var pts = []
	if shape == 4: # the heart and the star, as in fireworks.gd
		for k in range(41):
			var a = TAU * k / 40.0
			pts.append(Vector2(16.0 * pow(sin(a), 3), 13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a) + 3.0) / 17.0)
	elif shape == 5:
		for k in range(11):
			var a = PI / 2.0 + TAU * k / 10.0
			pts.append(Vector2(cos(a), sin(a)) * (1.0 if k % 2 == 0 else 0.42))
	return [pts] if not pts.empty() else []


# meters from left to right
func burst_width(s):
	var strokes = _flat_shape(s)
	if strokes.empty():
		return 2.0 * s[FireworksScript.F_SIZE] * (1.12 if s[FireworksScript.F_SHAPE] == 6 and s[FireworksScript.F_SHAPEMODE] == 0 else 1.0)
	var low = INF
	var high = -INF
	for stroke in strokes:
		for p in stroke:
			low = min(low, p.x)
			high = max(high, p.x)
	return (high - low) * s[FireworksScript.F_SIZE]


func _draw_size(ig, at, s, color, yaw, wide):
	at += Vector3(0, 0.03, 0)
	var right = Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
	var up = Vector3(0, 0, -1).rotated(Vector3.UP, yaw)
	var radius = float(s[FireworksScript.F_SIZE])
	var drift = drift_of(s)
	var strokes = _flat_shape(s)
	var faint = Color(color.r, color.g, color.b, color.a * 0.55)
	if strokes.empty():
		radius = burst_width(s) / 2.0
		_ribbon(ig, _circle(at, radius), wide, color, false)
		if drift > 0.3:
			_ribbon(ig, _circle(at, radius * 1.08 + drift), wide * 0.8, faint, true)
		return
	var box = Rect2(strokes[0][0], Vector2())
	for stroke in strokes:
		var pts = []
		for p in stroke:
			box = box.expand(p)
			pts.append(at + (right * p.x + up * p.y) * radius)
		_ribbon(ig, pts, wide * 1.5, color, false)
	if drift > 0.3:
		var most = radius * (1.0 if FireworksScript.is_letter(s) else 1.08)
		var a = box.position * most - Vector2(drift, 0)
		var b = box.end * most + Vector2(drift, 0)
		_ribbon(ig, _dashes([at + right * a.x + up * a.y, at + right * b.x + up * a.y, at + right * b.x + up * b.y, at + right * a.x + up * b.y, at + right * a.x + up * a.y]), wide * 0.8, faint, true)


func _circle(at, radius):
	var pts = []
	for k in range(49):
		pts.append(at + Vector3(cos(TAU * k / 48.0), 0, sin(TAU * k / 48.0)) * radius)
	return pts


# the same line in short pieces, so every other one can be left out
func _dashes(pts):
	var out = [pts[0]]
	for k in range(pts.size() - 1):
		var n = int(max(3, ceil(pts[k].distance_to(pts[k + 1]) / 1.2)))
		n += 1 - n % 2 # odd: every side begins and ends with a piece that is drawn
		for j in range(1, n + 1):
			out.append(pts[k].linear_interpolate(pts[k + 1], float(j) / n))
		if k < pts.size() - 2:
			out.append(pts[k + 1])
	return out


# a flat band along the points; dashed: every other piece
func _ribbon(ig, pts, wide, color, dashed):
	ig.set_color(color)
	for k in range(0, pts.size() - 1, 2 if dashed else 1):
		var a = pts[k]
		var b = pts[k + 1]
		var along = (b - a).normalized() * wide * 0.5
		var side = Vector3(-along.z, 0, along.x)
		if not dashed: # closes the corners
			a -= along
			b += along
		for v in [a - side, a + side, b + side, a - side, b + side, b - side]:
			ig.add_vertex(v)


# lines that are never hidden behind anything
func _lines_node(zone):
	var node = ImmediateGeometry.new()
	var mat = SpatialMaterial.new()
	mat.flags_unshaded = true
	mat.flags_transparent = true
	mat.vertex_color_use_as_albedo = true
	mat.flags_no_depth_test = true
	mat.params_cull_mode = SpatialMaterial.CULL_DISABLED
	mat.flags_do_not_receive_shadows = true
	mat.render_priority = 10 # after the water, which would be drawn over them
	node.material_override = mat
	node.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	zone.add_child(node)
	return node


func _zone():
	return hud.map_themes._zone() if hud.map_themes != null else null


func _build_grid(c, y):
	var zone = _zone()
	if zone == null:
		return
	if grid_mesh == null or not is_instance_valid(grid_mesh):
		grid_mesh = _lines_node(zone)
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
	var gy = y + 0.02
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
		mat.flags_no_depth_test = true
		mat.render_priority = 11
		ghost.material_override = mat
		ghost.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		zone.add_child(ghost)
	ghost.visible = true
	ghost.global_transform = Transform(Basis(), world + Vector3(0, 0.25, 0))
	ghost.material_override.albedo_color = Color(0.3, 1, 0.5, 0.5) if free else Color(1, 0.3, 0.3, 0.5)


func _clear_world():
	for n in [grid_mesh, ghost, marks, sizes, ghost_sizes]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	grid_mesh = null
	ghost = null
	marks = null
	marks_for = ""
	sizes = null
	sizes_for = ""
	ghost_sizes = null
	ghost_sizes_for = ""
	drawn_for = Vector3(-1000, 0, 0)
	built_layout = ""


func _input(event):
	if not is_open or watching:
		return
	if hud.launcher_menu != null and hud.launcher_menu.open_id != -1:
		return # the settings menu is on top and takes the keys and clicks
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_ESCAPE:
		if panel.get_focus_owner() is LineEdit:
			_release_typing() # the first Escape leaves the name box
		else:
			close()
		get_tree().set_input_as_handled()
		return
	if not (event is InputEventMouseButton) or _covered():
		return
	if event.pressed and not _mouse_over_panel():
		_release_typing()
		if cam != null and event.button_index in [BUTTON_WHEEL_UP, BUTTON_WHEEL_DOWN]:
			cam_height = clamp(cam_height * (0.88 if event.button_index == BUTTON_WHEEL_UP else 1.14), CAM_MIN, CAM_MAX)
			return
	if event.button_index != BUTTON_LEFT:
		return
	if not layouts.has(layout):
		grab_id = -1
		return
	if event.pressed:
		if not _mouse_over_panel() and have_spot:
			_press()
	elif grab_id != -1:
		_drop()


func _press():
	if making != "":
		_set_status("One moment, layout " + making + " is still being made.")
		return
	if mode == MODE_PLACE:
		var id = _id_at(spot)
		if id != -1:
			selected = id
			_refresh_ui()
			_set_status("That spot already has launcher " + str(id) + " (selected). Use Grab and move to move it.")
		elif _free(spot):
			# rotation 0, the launcher to copy (0: none), the height
			var copy = selected if copy_check.pressed and selected != -1 else 0
			if _send("!fwgrid add %s %d %d 0 %d %.2f" % [_wire_name(layout), int(spot.x), int(spot.y), copy, _level_y()]):
				_wait_for(spot)
				_set_status("Placed in " + layout + " at spot " + str(int(spot.x)) + ", " + str(int(spot.y)) + ".")
	elif hover_id != -1:
		selected = hover_id
		if mode == MODE_GRAB:
			grab_id = hover_id
			base_y = _item(grab_id)[1].y # it keeps its height unless you press Q or E
			level = 0
			base_name = "the height of launcher " + str(grab_id)
		_refresh_ui()


func _drop():
	var id = grab_id
	var item = _item(id)
	if _mouse_over_panel() or not have_spot or item == null:
		_set_status("Launcher " + str(id) + " stays where it was.")
	elif not _free(spot):
		_set_status("That spot already has a launcher.")
	elif _spot_of(item) != spot or abs(item[1].y - _level_y()) > 0.02:
		if _send("!fwgrid move %d %d %d %.2f" % [id, int(spot.x), int(spot.y), _level_y()]):
			if _spot_of(item) != spot:
				_wait_for(spot)
			_set_status("Moved launcher " + str(id) + ".")
	grab_id = -1


func _wait_for(s):
	waiting[s] = PENDING_TIME
	waiting_y[s] = _level_y()
