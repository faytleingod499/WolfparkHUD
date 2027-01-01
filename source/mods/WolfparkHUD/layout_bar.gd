extends VBoxContainer
# The controls for the firework layouts. The Show Manager and the menu of a launcher (L) each have one of these, and both show
# the one list the server keeps (show_manager.gd "layouts", from the wpg: lines).
# A layout that is on the map can be changed there; Save Layout makes those changes part of it. Hide takes its launchers off the
# map and keeps the layout, Show puts the saved launchers back.

const NAME_LENGTH = 24 # the server cuts longer names
const MAX_LAYOUTS = 30
const WAIT = 4.0 # seconds for the server to do what was asked

var hud = null
var host = null # show_manager.gd or launcher_menu.gd: has "layout" (the name that is chosen here), _set_status, _send, layout_picked
var manager = false # in the Show Manager: with New layout and Snap to grid
var drop = null
var hint = null
var buttons_row = null
var save_button = null
var hide_button = null
var undo_button = null
var delete_button = null
var ask_row = null # takes the place of the buttons while something has to be answered
var ask_label = null
var ask_buttons = []
var name_edit = null
var loose_row = null
var loose_label = null
var snap_row = null
var snap_label = null
var doing = "" # what the server was asked to do with a layout, until its list shows that it is done
var doing_name = ""
var doing_left = 0.0


func build():
	add_constant_override("separation", 6)
	var row = _row(self)
	var l = _label("Layout")
	row.add_child(l)
	drop = OptionButton.new()
	drop.focus_mode = Control.FOCUS_NONE
	drop.clip_text = true
	drop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud._glass_button(drop)
	drop.connect("item_selected", self, "_on_picked")
	row.add_child(drop)
	hint = _label("")
	hint.autowrap = true
	hint.add_color_override("font_color", Color(1.0, 0.85, 0.45))
	add_child(hint)

	buttons_row = _row(self)
	save_button = _button("Save Layout", "save", "Saves the launchers of this layout as they are on the map now: where they stand and all their settings.")
	hide_button = _button("Hide", "hide", "Hide takes every launcher of this layout off the map. The layout is kept, and Show puts them back.")
	undo_button = _button("Undo changes", "revert", "Puts the layout back to how it was last saved.")
	delete_button = _button("Delete", "delete", "Deletes the layout for good, and its launchers with it.")
	for b in [save_button, hide_button, undo_button, delete_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons_row.add_child(b)

	ask_row = VBoxContainer.new()
	ask_row.visible = false
	add_child(ask_row)
	ask_label = _label("")
	ask_label.autowrap = true
	ask_label.add_color_override("font_color", Color(1.0, 0.85, 0.45))
	ask_row.add_child(ask_label)
	var answers = _row(ask_row)
	for action in ["yes", "no", "cancel"]:
		var b = _button("", "ask_" + action, "")
		ask_buttons.append(b)
		answers.add_child(b)

	var names = _row(self)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "New name"
	name_edit.max_length = NAME_LENGTH
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.connect("text_entered", self, "_on_entered")
	names.add_child(name_edit)
	if manager:
		names.add_child(_button("New at my feet", "new", "Makes an empty layout with this name. The middle of its grid is where you stand."))
	names.add_child(_button("Save as", "saveas", "Saves the launchers of this layout under the new name. The old layout stays as it was last saved. Launchers that are in no layout yet are saved this way too."))

	loose_row = _row(self)
	loose_label = _label("")
	loose_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loose_row.add_child(loose_label)
	loose_row.add_child(_button("Add to layout", "pull", "Puts the launchers that are in no layout onto the grid of this one, each on the free spot nearest to it."))
	snap_row = _row(self)
	snap_label = _label("")
	snap_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snap_row.add_child(snap_label)
	snap_row.add_child(_button("Snap to grid", "snap", "Moves the launchers that stand between the grid's spots to the nearest free spot."))
	refresh()


func _row(parent):
	var row = HBoxContainer.new()
	row.add_constant_override("separation", 5)
	parent.add_child(row)
	return row


func _label(text):
	var l = Label.new()
	l.text = text
	l.add_color_override("font_color", Color(0.85, 1.0, 1.0))
	return l


func _button(text, action, tip):
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	hud._glass_button(b)
	b.connect("pressed", self, "act", [action])
	if tip != "":
		hud._add_tooltip(b, text, tip)
	return b


func _store():
	return hud.show_manager.layouts


func _here():
	return _store().get(host.layout)


# the layout with that name as the server writes it ("" when there is none): it doesn't tell capitals apart
func find(name):
	for n in _store().keys():
		if n.to_lower() == name.to_lower():
			return n
	return ""


# the server's rule: letters, digits, _ and -; spaces become _
static func clean_name(text):
	var out = ""
	for c in text.strip_edges():
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_":
			out += c
		elif c == " ":
			out += "_"
	return out.left(NAME_LENGTH)


static func count_text(n):
	return str(n) + (" launcher" if n == 1 else " launchers")


func refresh():
	if drop == null:
		return
	var names = _store().keys()
	names.sort()
	drop.clear()
	if not names.has(host.layout):
		drop.add_item("(none)" if not names.empty() else "(no layouts yet)")
		drop.set_item_metadata(0, "")
	for n in names:
		var one = _store()[n]
		var text = n + " (" + str(one["ids"].size() if one["shown"] else one["saved"]) + ")"
		if not one["shown"]:
			text += "  hidden"
		elif one["unsaved"]:
			text += "  not saved"
		drop.add_item(text)
		drop.set_item_metadata(drop.get_item_count() - 1, n)
		if n == host.layout:
			drop.select(drop.get_item_count() - 1)
	var here = _here()
	var shown = here != null and here["shown"]
	hint.text = ""
	if here != null and here["old"]:
		hint.text = "The server has an older plugin: layouts need the newest one."
	elif here != null and not shown:
		hint.text = "Hidden. Show puts its " + count_text(here["saved"]) + " on the map."
	elif shown and here["unsaved"]:
		hint.text = "This layout has changes that are not saved yet."
	hint.visible = hint.text != ""
	save_button.disabled = not shown
	hide_button.text = "Show" if here != null and not shown else "Hide"
	hide_button.disabled = here == null
	undo_button.disabled = not shown or not here["unsaved"] or here["saved"] < 0
	delete_button.disabled = here == null
	var loose = hud.show_manager._loose_count()
	loose_row.visible = loose > 0
	loose_label.text = count_text(loose) + " in no layout"
	loose_row.get_child(1).disabled = not shown
	var off = hud.show_manager.between_spots(host.layout) if manager and shown else 0
	snap_row.visible = off > 0
	snap_label.text = count_text(off) + " between the spots"
	if ask_row.visible and here == null:
		_end_ask()
	_check_done()


func _on_picked(index):
	_end_ask()
	host.layout_picked(drop.get_item_metadata(index))


func _on_entered(_text):
	act("new" if manager else "saveas")


# --- the buttons ---

func act(action):
	var name = host.layout
	var here = _here()
	if action == "new":
		host._new_layout()
		return
	if action == "saveas":
		_save_as()
		return
	if action == "ask_cancel":
		_end_ask()
		return
	if action == "ask_yes" or action == "ask_no":
		var what = ask_row.get_meta("what")
		_end_ask()
		if here == null:
			return
		if what == "hide":
			if action == "ask_yes":
				host.before_layout_save()
			_ask_server("hide", name, " save" if action == "ask_yes" else " discard")
		else:
			_ask_server(what, name)
		return
	if here == null:
		host._set_status("Choose a layout in the list first.")
		return
	match action:
		"save":
			host.before_layout_save()
			_ask_server("save", name)
		"hide":
			if not here["shown"]:
				_ask_server("show", name)
			elif here["unsaved"] or host.has_unsent():
				_ask("hide", "Layout " + name + " has changes that are not saved.", ["Save and hide", "Hide without saving", "Cancel"])
			else:
				_ask_server("hide", name, " discard" if here["old"] else "")
		"revert":
			_ask("revert", "Put " + name + " back to its last save (" + count_text(here["saved"]) + ")?", ["Undo changes", "", "Cancel"])
		"delete":
			_ask("delete", "Delete layout " + name + " and its launchers for good?", ["Delete", "", "Cancel"])
		"pull", "snap":
			if host._send("!fwgrid " + action + " " + name):
				host._set_status("Moving launchers to the grid of " + name + "...")


func _save_as():
	var name = clean_name(name_edit.text)
	if name == "":
		host._set_status("Type a new name first (letters and numbers).")
		return
	if find(name) != "":
		host._set_status("There already is a layout called " + find(name) + ". Choose another name.")
		return
	if _store().size() >= MAX_LAYOUTS:
		host._set_status("There are " + str(MAX_LAYOUTS) + " layouts, the most there can be. Delete one first.")
		return
	if _here() == null and hud.show_manager._loose_count() == 0:
		host._set_status("Choose the layout to save under a new name first.")
		return
	host.before_layout_save()
	_ask_server("saveas", name, " " + host.layout if _here() != null else "")


func _ask(what, text, answers):
	ask_row.set_meta("what", what)
	ask_label.text = text
	for i in range(3):
		ask_buttons[i].text = answers[i]
		ask_buttons[i].visible = answers[i] != ""
	ask_row.visible = true
	buttons_row.visible = false


func _end_ask():
	ask_row.visible = false
	buttons_row.visible = true


func _ask_server(action, name, more = ""):
	doing = action
	doing_name = name
	doing_left = WAIT
	host._set_status({"save": "Saving ", "saveas": "Saving ", "show": "Showing ", "hide": "Hiding ", "revert": "Undoing the changes of ", "delete": "Deleting "}[action] + name + "...")
	if not host._send("!fwlayout " + action + " " + name + more):
		doing = ""


# An answer can be an older list that was on its way already, so only what was asked for counts. When it doesn't come, the
# server said no, and why is in the chat.
func _check_done():
	if doing == "":
		return
	var real = find(doing_name)
	var one = _store().get(real)
	var text = ""
	match doing:
		"save":
			if one != null and not one["unsaved"] and one["saved"] >= 0:
				text = "Saved " + real + " (" + count_text(one["saved"]) + ")."
		"saveas":
			if one != null:
				text = "Saved as " + real + " (" + count_text(one["saved"]) + ")."
		"show":
			if one != null and one["shown"]:
				text = real + " is on the map."
		"hide":
			if one != null and not one["shown"]:
				text = real + " is hidden. Show puts it back."
		"revert":
			if one != null and not one["unsaved"]:
				text = real + " is back to its last save."
		"delete":
			if one == null:
				text = "Deleted " + doing_name + "."
	if text == "":
		return
	var done = doing
	doing = ""
	host._set_status(text)
	if done == "saveas":
		name_edit.text = ""
		name_edit.release_focus()
		host.layout_picked(real)
	host.layout_done(done)


func _process(delta):
	if doing == "":
		return
	doing_left -= delta
	if doing_left <= 0.0:
		doing = ""
		host._set_status("That didn't work. The chat says why.")
