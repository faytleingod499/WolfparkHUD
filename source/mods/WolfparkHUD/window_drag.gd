extends Node
# Makes one of the fireworks windows draggable: by its title, the :: in front of it, or any empty place in the window. Where it
# was put is remembered (main.gd "window_places", in the HUD's settings file). A double click on the title puts it back.

var hud = null
var window = null
var key = "" # the window's name in the settings
var from = null # where in the window it was grabbed
var moved = false


func attach(title_row, title):
	window.add_child(self) # goes with the window
	window.connect("gui_input", self, "_on_input")
	var grip = Label.new()
	grip.text = "::"
	grip.add_color_override("font_color", Color(0.55, 1.0, 1.0))
	title_row.add_child(grip)
	title_row.move_child(grip, 0)
	for l in [grip, title]:
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.mouse_default_cursor_shape = Control.CURSOR_MOVE
	hud._add_tooltip(grip, "Move", "Drag to move this window. Double click to put it back where it was.")


# to where it was dragged, or to its usual place; always on the screen
func place(usual):
	if from != null:
		return # it is on the mouse
	_put(hud.window_places.get(key, usual))


func _put(pos):
	var screen = window.get_viewport_rect().size
	var size = window.rect_size
	window.rect_position = Vector2(clamp(pos.x, 0, max(0, screen.x - size.x)), clamp(pos.y, 0, max(0, screen.y - size.y))).floor()


func _on_input(event):
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT:
		if event.pressed and event.doubleclick:
			from = null
			hud.window_places.erase(key)
			hud._save_config()
			emit_signal("put_back")
		elif event.pressed:
			from = window.get_global_mouse_position() - window.rect_position
			moved = false
		elif from != null:
			from = null
			if moved:
				hud.window_places[key] = window.rect_position
				hud._save_config()
		window.accept_event()
	elif event is InputEventMouseMotion and from != null:
		var to = window.get_global_mouse_position() - from
		if moved or to.distance_to(window.rect_position) > 3.0:
			moved = true
			_put(to)
		window.accept_event()


signal put_back
