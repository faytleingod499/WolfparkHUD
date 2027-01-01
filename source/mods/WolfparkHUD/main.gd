extends Node

# Wolfpark HUD
# A small panel with your coin balance, a Feed Wolves button, a Buy menu and a gamble box.
# It only appears on servers that announce it (the server's "Feed" plugin does this through the
# lobby data), on every other server this mod does nothing at all.
# On such a server, anything you type that starts with ! goes only to the server and is not shown in chat.

const CONFIG_PATH = "user://wolfparkhud.json"
var window_places = {} # the fireworks windows that were dragged somewhere: name -> position (window_drag.gd)
# the titles this mod adds: file name (also the id part), text shown under the name
const TITLES = [["lonely", "Lonely"], ["battery_charger", "Battery Charger"]]
const DEFAULT_POS = Vector2(16, 52)
const FEED_DEBOUNCE_MS = 1500
const BUY_DEBOUNCE_MS = 1500
const GAMBLE_DEBOUNCE_MS = 1500
const POPUP_ID = "WOLFPARK"
const CHALK_CANVASES = 4
const CHALK_NAME_MAX = 32
const CHALK_DEBOUNCE_MS = 1500
const ARM_MS = 3000
const TRAY_BUTTON_WIDTH = 20
const DRAG_CLICK_PIXELS = 4 # a press that moves less than this is a click on the grip / the wolf button
const COLOR_SLIDER_WIDTH = 150
const COLOR_WHITE_END = 0.08 # the slider: white up to here, then the hues, then black from COLOR_BLACK_START
const COLOR_BLACK_START = 0.92
const DEFAULT_CHAT_COLOR = "87CEEB" # sky blue, what the server gives its messages unless the owner changed it
const MapThemesScript = preload("res://mods/WolfparkHUD/mapthemes.gd")
const LauncherMenuScript = preload("res://mods/WolfparkHUD/launcher_menu.gd")
const ShowManagerScript = preload("res://mods/WolfparkHUD/show_manager.gd")

var steam = null
var show_manager = null # the fireworks show manager window (show_manager.gd)
var show_button # opens it (admins only)
var launcher_menu = null # the admin menu for a fireworks launcher (launcher_menu.gd)
var map_themes = null # seasonal map decorations from the server (mapthemes.gd)
var layer
var panel
var panel_scroll # holds the whole column: scrolls when the panel would run off the bottom of the screen
var panel_column
var grip
# the little icon buttons live in a small menu that slides out beside the panel (the < button under the :: grip)
var tray # the menu
var tray_box
var tray_button
var tray_open = false
var coin_label
var feeds_label
var feed_button
var feed_bar
var buy_button
var board_button
var board_ready_at = 0
var title_label
var bet_field
var gamble_button
var shop_panel
var shop_box

var active = false
var coins = 0
var feeds = 0
var shop_items = []
var shop_signature = ""
var gamble_min = 0
var gamble_max = 0
var feed_ready_at = 0
var feed_cooldown_ms = 0
var feed_bar_start = 0
var feed_bar_end = 0
var last_feeds = -1
var feed_pressed_at = -100000
var buy_ready_at = 0
var gamble_ready_at = 0
var title_text = ""
var title_color = Color(0.0, 1.0, 1.0)
var chat_color = ""
var chat_expanded_for = 0
var title_ids = {} # file name -> the id the game knows it by
var lure_tries = 0
var prev_title = ""
var chat_connected = false

# the admin panel: only for admins of this server (the Feed plugin lists them in "wp_admins")
var is_admin = false
var admin_open = false
var admin_button
var admin_box
var admin_signature = ""
var ban_reason_for = "" # the player whose ban box (reason + confirm) is open
var ban_reason_text = "" # what is typed in it, kept when the list is rebuilt

# the ban list (admins): the server's bans.txt, asked for with the hidden !banlist and shown in the admin panel,
# with Unban and a reason box for each ban
const BANS_WIDTH = 340
const BANS_MAX_HEIGHT = 260
const BAN_REASON_MAX = 120
var bans_open = false
var bans_list = [] # [steam id, name, reason], newest first
var bans_total = 0
var bans_got = false # the server answered
var bans_text = ""
var bans_capturing = false
var bans_wait_until = 0 # catching the answer to !banlist until then
var bans_refresh_at = 0 # ask again at this time (after an unban or a new reason)
var bans_scroll = null
var bans_rows = null
var unban_armed = {} # steam id -> until when its Unban button is waiting for the second click
var reason_for = "" # the ban whose reason box is open
var reason_field = null

# the help button: asks the server for !help quietly and shows its answer here instead of in chat
var help_button
var help_box
var help_note
var help_scroll
var help_list
var small_font = null
const HELP_WIDTH = 380
const HELP_MAX_HEIGHT = 260
const HELP_DEBOUNCE_MS = 1000
# commands that need (or can take) more after them, with what to type: [hint, required]
const ARG_HINTS = {
	"kick": ["player name or Steam ID", true],
	"ban": ["player name or Steam ID", true],
	"unban": ["Steam ID", true],
	"say": ["message to everyone", true],
	"spawn": ["what to spawn", true],
	"setjoinable": ["true or false", true],
	"steam": ["player name or fisher ID", true],
	"buy": ["item", true],
	"gamble": ["coins", true],
	"clearstrikes": ["player", true],
	"chalksave": ["name and canvas 0-3", true],
	"chalkload": ["name and canvas 0-3", true],
	"chalkdelete": ["name", true],
	"chalkshare": ["name and player", true],
	"chalkaccept": ["new name (optional)", false],
	"clearchalk": ["canvas 0-3, empty for all", false],
	"clearoutside": ["canvas 0-3 (optional)", false],
	"chalkhistory": ["time like 2h or all (optional)", false],
	"chalkrollback": ["player, time (2h, all), canvas (optional)", true],
	"reloadplugins": ["plugin id (optional)", false],
	"maptheme": ["off, winter, christmas or auto", false],
	"mapadd": ["tree, smalltree, snowman, present, candycane or launcher, then size % (optional)", true],
	"mapclear": ["all for the theme's decorations, launchers for the launchers", true],
	"fwfire": ["launcher id", true],
	"fireworks": ["stop (optional)", false],
	"mapsnow": ["on or off", false],
	"joinmessage": ["new message (optional)", false],
	"strikes": ["player (optional)", false],
}
# these change things for everyone, so they need a second click
const CONFIRM_COMMANDS = ["exit", "shutdown", "clearchalk", "clearoutside", "chalkrollback", "reloadplugins", "ban", "say", "maptheme", "mapclear"]
# not shown: !help is what fills the list, the other two are used by the Chalk menu
const HIDDEN_COMMANDS = ["help", "chalkowners", "chalkbrowse", "chalkchanges", "catchcoins", "wphud", "banlist", "banreason", "wpmap", "fwset"]
var help_open = false
var help_commands = [] # [command, description]
var help_signature = ""
var help_wait_until = 0 # catching the answer to !help until then
var help_capturing = false
var help_text = ""
var help_last_seen = ""
var help_arg_for = "" # the command whose box is open
var help_arg_field = null
var help_rows_for = ""
var help_armed = {} # command -> until when it waits for the second click
var help_sent = {} # command -> until when its button says "Sent"
var help_ready_at = 0

# the Chalk menu: your chalk saves, from the server's "Chalk Saves" plugin (it lists them in "wp_cs<SteamID>")
var chalk_on = false
var chalk_open = false
var chalk_save_all = true
var chalk_load_all = true
var chalk_max = 20
var chalk_cooldown = 30
var chalk_names = []
var chalk_offer = "" # "from~name" while somebody is sharing a save with you
var chalk_offer_answered = ""
var chalk_signature = ""
var chalk_canvas = -1
var chalk_nearest = -1
var chalk_picked = false # a canvas was clicked, so stop following the nearest one
var chalk_share_for = "" # the save whose player list is open
var chalk_armed = {} # "load:name", "delete:name" or "save" -> until when it waits for the second click
var chalk_load_ready_at = 0
var chalk_ready_at = 0
var canvas_nodes = []
var chalk_button
var chalk_box
var chalk_canvas_buttons = []
var chalk_near_label
var chalk_name_field
var chalk_save_button
var chalk_save_row
var chalk_offer_row
var chalk_offer_label
var chalk_list
# admins: every player's saves ("wp_ca<SteamID>"), one player opened at a time ("wp_cb<SteamID>")
var chalk_all_open = false
var chalk_owners = [] # [steam id, name, count]
var chalk_browse_id = ""
var chalk_browse_names = []
var chalk_all_signature = ""
var chalk_all_opened_at = 0
var chalk_all_button
var chalk_all_list


var poll_timer = 0.0
var dragging = false
var drag_offset = Vector2()
var drag_start = Vector2()
var drag_moved = false
# the panel folded into a small wolf button (click the :: grip, click the button to open it again)
var collapsed = false
var compact_button
# the server message colour: a hue slider; empty = the colour the server gives
var chat_custom = ""
var color_open = false
var color_button
var weather_button # the cloud: turns the server's weather/theme (snow, particles, decorations) off or on for this player, e.g. on slow computers
var weather_tip = null
var color_box
var color_slider
var color_reset
var color_rainbow
var chalk_clear_button

# the Chalk menu for admins: who changed the chalk lately (the server's chalk history) and a way to roll it back
const CHANGES_WIDTH = 380
const CHANGES_MAX_HEIGHT = 220
# [what is sent to the server, how the roll back line says it, the button text]
var chalk_saves_open = true # the list of your own saves, folded away with its header button
var chalk_saves_button
var chalk_changes_open = false
var chalk_changes_window = "1h"
var chalk_changes = [] # [steam id, name, changes, [per canvas], minutes since the last one]; id 0 is the server
var chalk_changes_signature = ""
var chalk_changes_opened_at = 0
var chalk_changes_pick = "" # the player picked to roll back
var chalk_rb_canvas = -1 # -1 = all canvases
var chalk_changes_button
var chalk_changes_box
var chalk_changes_window_field = null
var chalk_changes_note
var chalk_changes_scroll
var chalk_changes_rows
var chalk_rb_label
var chalk_rb_all
var chalk_rb_canvas_buttons = []
var chalk_rb_check
var chalk_rb_button
var theme_applied = false
var locked_hud = null
var pending_unlock = false


func _ready():
	if Engine.has_singleton("Steam"):
		steam = Engine.get_singleton("Steam")
	_build_ui()
	map_themes = MapThemesScript.new()
	map_themes.name = "MapThemes"
	map_themes.hud = self
	add_child(map_themes)
	launcher_menu = LauncherMenuScript.new()
	launcher_menu.name = "LauncherMenu"
	launcher_menu.hud = self
	add_child(launcher_menu)
	show_manager = ShowManagerScript.new()
	show_manager.name = "ShowManager"
	show_manager.hud = self
	add_child(show_manager)
	_load_config()
	compact_button.rect_position = panel.rect_position
	_sync_color_slider()
	_connect_chat()
	_register_title()
	_revoke_title() # in case the game was closed while the title was still handed out


func _exit_tree():
	_unlock_hud()
	_revoke_title()


func _notification(what):
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		_revoke_title()


func _build_ui():
	layer = CanvasLayer.new()
	layer.layer = 3
	add_child(layer)

	panel = PanelContainer.new()
	panel.visible = false
	panel.rect_position = DEFAULT_POS
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_stylebox_override("panel", _glass(Color(0.06, 0.12, 0.18, 0.55), Color(0.55, 1.0, 1.0, 0.45), 10, 6))
	layer.add_child(panel)

	# the folded panel: a small wolf face in the same spot, it can be dragged too
	compact_button = Button.new()
	compact_button.visible = false
	compact_button.focus_mode = Control.FOCUS_NONE
	compact_button.rect_min_size = Vector2(34, 34)
	compact_button.rect_position = DEFAULT_POS
	compact_button.mouse_default_cursor_shape = Control.CURSOR_MOVE
	compact_button.connect("gui_input", self, "_on_grip_input")
	compact_button.connect("draw", self, "_draw_wolf")
	_glass_button(compact_button)
	compact_button.add_stylebox_override("normal", _glass(Color(0.06, 0.12, 0.18, 0.55), Color(0.55, 1.0, 1.0, 0.45), 8, 6))
	layer.add_child(compact_button)
	_add_tooltip(compact_button, "Wolf Park", "Click to open the panel, drag to move it")

	tray = PanelContainer.new()
	tray.visible = false
	tray.mouse_filter = Control.MOUSE_FILTER_STOP
	tray.add_stylebox_override("panel", _glass(Color(0.06, 0.12, 0.18, 0.55), Color(0.55, 1.0, 1.0, 0.45), 10, 6))
	layer.add_child(tray)
	var tray_margin = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		tray_margin.add_constant_override("margin_" + side, 6 if side == "left" or side == "right" else 4)
	tray_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray.add_child(tray_margin)
	tray_box = HBoxContainer.new()
	tray_box.add_constant_override("separation", 6)
	tray_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray_margin.add_child(tray_box)

	var margin = MarginContainer.new()
	# the last 2 pixels of the margin are inside the scroll box (pad, below): it cuts off whatever touches its edge, which
	# took the bottom border off the buttons when the game is scaled to another window size
	margin.add_constant_override("margin_left", 8)
	margin.add_constant_override("margin_right", 8)
	margin.add_constant_override("margin_top", 4)
	margin.add_constant_override("margin_bottom", 4)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	# everything sits in a scroll box: it is only as tall as the contents, but never taller than the room under the
	# panel, and shows a scrollbar when the contents are taller (see _fit_panel)
	panel_scroll = ScrollContainer.new()
	panel_scroll.scroll_horizontal_enabled = false
	panel_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(panel_scroll)
	var panel_bar = panel_scroll.get_v_scrollbar()
	panel_bar.add_stylebox_override("scroll", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	panel_bar.add_stylebox_override("scroll_focus", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	panel_bar.add_stylebox_override("grabber", _glass(Color(0.3, 1.0, 1.0, 0.35), Color(0.8, 1.0, 1.0, 0.6), 4, 0))
	panel_bar.add_stylebox_override("grabber_highlight", _glass(Color(0.3, 1.0, 1.0, 0.55), Color(0.8, 1.0, 1.0, 0.9), 4, 0))
	panel_bar.add_stylebox_override("grabber_pressed", _glass(Color(0.3, 1.0, 1.0, 0.7), Color(0.8, 1.0, 1.0, 1.0), 4, 0))

	var column = VBoxContainer.new()
	column.add_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_constant_override("margin_" + side, 2)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_scroll.add_child(pad)
	pad.add_child(column)
	panel_column = pad

	# top: the drag grip, the title on the left, the coins and the times fed on the right
	var row = HBoxContainer.new()
	row.add_constant_override("separation", 8) # like the row below, so the two line up
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(row)

	grip = Label.new()
	grip.align = Label.ALIGN_CENTER
	grip.rect_min_size = Vector2(TRAY_BUTTON_WIDTH, 0)
	grip.text = "::"
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip.connect("gui_input", self, "_on_grip_input")
	row.add_child(grip)
	_add_tooltip(grip, "Move", "Drag to move this window, click to fold it into a small button")

	# the title, coins and fed count start level with the Feed Wolves button below
	var info = HBoxContainer.new()
	info.add_constant_override("separation", 10)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	# admins get a button (in the small menu, like the next ones) that opens the player list under the panel
	admin_button = Button.new()
	admin_button.visible = false
	admin_button.focus_mode = Control.FOCUS_NONE
	admin_button.rect_min_size = Vector2(24, 20)
	admin_button.connect("pressed", self, "_on_admin_toggle")
	admin_button.connect("draw", self, "_draw_admin_icon")
	_glass_button(admin_button)
	tray_box.add_child(admin_button)
	_add_tooltip(admin_button, "Admin", "Players on the server, with kick and ban")

	help_button = Button.new()
	help_button.text = "?"
	help_button.visible = false
	help_button.focus_mode = Control.FOCUS_NONE
	help_button.rect_min_size = Vector2(24, 20)
	help_button.connect("pressed", self, "_on_help_toggle")
	_glass_button(help_button)
	tray_box.add_child(help_button)
	_add_tooltip(help_button, "Commands", "Every command you can use here. Click one to type it in chat")

	color_button = Button.new()
	color_button.focus_mode = Control.FOCUS_NONE
	color_button.rect_min_size = Vector2(24, 20)
	color_button.connect("pressed", self, "_on_color_toggle")
	color_button.connect("draw", self, "_draw_color_swatch")
	_glass_button(color_button)
	tray_box.add_child(color_button)
	_add_tooltip(color_button, "Message colour", "The colour of server messages in your chat")

	show_button = Button.new()
	show_button.focus_mode = Control.FOCUS_NONE
	show_button.rect_min_size = Vector2(24, 20)
	show_button.visible = false
	show_button.connect("pressed", self, "_on_show_button")
	show_button.connect("draw", self, "_draw_firecracker")
	_glass_button(show_button)
	tray_box.add_child(show_button)
	_add_tooltip(show_button, "Fireworks show manager", "Admins: plan and place fireworks launchers on a grid")

	weather_button = Button.new()
	weather_button.focus_mode = Control.FOCUS_NONE
	weather_button.rect_min_size = Vector2(24, 20)
	weather_button.visible = false
	weather_button.connect("pressed", self, "_on_weather_toggle")
	weather_button.connect("draw", self, "_draw_cloud")
	_glass_button(weather_button)
	tray_box.add_child(weather_button)
	weather_tip = _add_tooltip(weather_button, "Turn off weather/theme.", "Hides the snow, falling snow and decorations for you only, which helps if your game runs slowly. Everyone else still sees them.")

	title_label = Label.new()
	title_label.visible = false
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(title_label)

	coin_label = Label.new()
	coin_label.text = "Coins: 0"
	coin_label.add_color_override("font_color", Color(1.0, 0.85, 0.4))
	coin_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(coin_label)

	feeds_label = Label.new()
	feeds_label.text = "Fed: 0"
	feeds_label.add_color_override("font_color", Color(0.75, 0.95, 1.0))
	feeds_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(feeds_label)

	# middle: leaderboard, feed and buy
	var button_row = HBoxContainer.new()
	button_row.add_constant_override("separation", 8)
	button_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(button_row)

	# under the grip: opens the small menu with the icon buttons
	tray_button = Button.new()
	tray_button.focus_mode = Control.FOCUS_NONE
	tray_button.rect_min_size = Vector2(TRAY_BUTTON_WIDTH, 22)
	tray_button.connect("pressed", self, "_on_tray_toggle")
	tray_button.connect("draw", self, "_draw_tray_arrow")
	_glass_button(tray_button)
	button_row.add_child(tray_button)
	_add_tooltip(tray_button, "More", "Shows or hides the small buttons")

	# the leaderboard icon: a little clipboard that runs !wolves
	board_button = Button.new()
	board_button.focus_mode = Control.FOCUS_NONE
	board_button.rect_min_size = Vector2(24, 20)
	board_button.connect("pressed", self, "_on_board")
	board_button.connect("draw", self, "_draw_clipboard")
	_glass_button(board_button)
	tray_box.add_child(board_button)
	_add_tooltip(board_button, "Leaderboard", "Who has fed the wolves the most")


	feed_button = Button.new()
	feed_button.text = "Feed Wolves"
	feed_button.focus_mode = Control.FOCUS_NONE
	feed_button.connect("pressed", self, "_on_feed")
	_glass_button(feed_button)
	# while the wolves are full the button is clearly grey, the colour then comes back from left to right
	feed_button.add_stylebox_override("disabled", _glass(Color(0.45, 0.45, 0.45, 0.30), Color(0.7, 0.7, 0.7, 0.3), 8, 0))
	button_row.add_child(feed_button)

	# the cooldown bar: the button's colour, sliding back in behind the text as the cooldown runs down
	feed_bar = ColorRect.new()
	feed_bar.color = Color(0.3, 1.0, 1.0, 0.38)
	feed_bar.show_behind_parent = true
	feed_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed_bar.visible = false
	feed_button.add_child(feed_bar)

	buy_button = Button.new()
	buy_button.text = "Buy"
	buy_button.focus_mode = Control.FOCUS_NONE
	buy_button.connect("pressed", self, "_on_buy_toggle")
	_glass_button(buy_button)
	button_row.add_child(buy_button)

	chalk_button = Button.new()
	chalk_button.text = "Chalk"
	chalk_button.visible = false
	chalk_button.focus_mode = Control.FOCUS_NONE
	chalk_button.connect("pressed", self, "_on_chalk_toggle")
	_glass_button(chalk_button)
	button_row.add_child(chalk_button)
	_add_tooltip(chalk_button, "Chalk saves", "Save the chalk canvases and put them back later")

	bet_field = LineEdit.new()
	bet_field.placeholder_text = "coins"
	bet_field.max_length = 6
	bet_field.rect_min_size = Vector2(70, 0)
	bet_field.caret_blink = true
	bet_field.add_stylebox_override("normal", _glass(Color(0, 0, 0, 0.30), Color(0.55, 1.0, 1.0, 0.35), 8, 0))
	bet_field.add_stylebox_override("focus", _glass(Color(0, 0, 0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
	bet_field.add_color_override("font_color", Color(1, 1, 1))
	bet_field.connect("text_changed", self, "_on_bet_changed")
	bet_field.connect("focus_entered", self, "_on_bet_focus")
	bet_field.connect("focus_exited", self, "_on_bet_unfocus")
	bet_field.connect("text_entered", self, "_on_bet_entered")
	gamble_button = Button.new()
	gamble_button.text = "Gamble"
	gamble_button.focus_mode = Control.FOCUS_NONE
	gamble_button.connect("pressed", self, "_on_gamble")
	_glass_button(gamble_button)
	button_row.add_child(gamble_button)
	button_row.add_child(bet_field)

	# the admin player list, opening the panel downwards
	admin_box = VBoxContainer.new()
	admin_box.visible = false
	admin_box.add_constant_override("separation", 3)
	admin_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(admin_box)

	# the command list, opening the panel downwards
	help_box = VBoxContainer.new()
	help_box.visible = false
	help_box.add_constant_override("separation", 2)
	help_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(help_box)

	help_note = Label.new()
	help_note.add_color_override("font_color", Color(1, 1, 1, 0.55))
	help_box.add_child(help_note)

	# a fixed width and at most HELP_MAX_HEIGHT tall (less near the bottom of the screen), the rest scrolls
	help_scroll = ScrollContainer.new()
	help_scroll.scroll_horizontal_enabled = false
	help_scroll.rect_min_size = Vector2(HELP_WIDTH, 0)
	help_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	help_box.add_child(help_scroll)
	var bar = help_scroll.get_v_scrollbar()
	bar.add_stylebox_override("scroll", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	bar.add_stylebox_override("scroll_focus", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	bar.add_stylebox_override("grabber", _glass(Color(0.3, 1.0, 1.0, 0.35), Color(0.8, 1.0, 1.0, 0.6), 4, 0))
	bar.add_stylebox_override("grabber_highlight", _glass(Color(0.3, 1.0, 1.0, 0.55), Color(0.8, 1.0, 1.0, 0.9), 4, 0))
	bar.add_stylebox_override("grabber_pressed", _glass(Color(0.3, 1.0, 1.0, 0.7), Color(0.8, 1.0, 1.0, 1.0), 4, 0))

	help_list = VBoxContainer.new()
	help_list.add_constant_override("separation", 3)
	help_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_scroll.add_child(help_list)

	# the server message colour: one thin hue slider and a reset, opening the panel downwards
	color_box = HBoxContainer.new()
	color_box.visible = false
	color_box.add_constant_override("separation", 6)
	color_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(color_box)
	var track = Control.new()
	track.rect_min_size = Vector2(COLOR_SLIDER_WIDTH, 10)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	color_box.add_child(track)
	color_rainbow = TextureRect.new()
	color_rainbow.texture = _rainbow(0.43, 0.92)
	color_rainbow.expand = true
	color_rainbow.stretch_mode = TextureRect.STRETCH_SCALE
	color_rainbow.anchor_right = 1.0
	color_rainbow.anchor_bottom = 1.0
	color_rainbow.margin_top = 3
	color_rainbow.margin_bottom = -3
	color_rainbow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(color_rainbow)
	var outline = Panel.new()
	outline.add_stylebox_override("panel", _glass(Color(0, 0, 0, 0), Color(1, 1, 1, 0.45), 2, 0))
	outline.anchor_right = 1.0
	outline.anchor_bottom = 1.0
	outline.margin_top = 3
	outline.margin_bottom = -3
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(outline)
	color_slider = HSlider.new()
	color_slider.min_value = 0.0
	color_slider.max_value = 1.0
	color_slider.step = 0.002
	color_slider.focus_mode = Control.FOCUS_NONE
	color_slider.anchor_right = 1.0
	color_slider.anchor_bottom = 1.0
	color_slider.add_stylebox_override("slider", StyleBoxEmpty.new())
	color_slider.add_stylebox_override("grabber_area", StyleBoxEmpty.new())
	color_slider.add_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	color_slider.add_icon_override("grabber", _knob(false))
	color_slider.add_icon_override("grabber_highlight", _knob(true))
	color_slider.add_icon_override("grabber_disabled", _knob(false))
	color_slider.connect("value_changed", self, "_on_color_slider")
	color_slider.connect("drag_ended", self, "_on_color_drag_ended")
	track.add_child(color_slider)
	color_reset = Button.new()
	color_reset.text = "Reset"
	color_reset.focus_mode = Control.FOCUS_NONE
	color_reset.connect("pressed", self, "_on_color_reset")
	_glass_button(color_reset)
	# as thin as the bar: tight margins, small text
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style = color_reset.get_stylebox(state).duplicate()
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		style.content_margin_left = 6
		style.content_margin_right = 6
		style.set_corner_radius_all(5)
		color_reset.add_stylebox_override(state, style)
	color_reset.rect_min_size = Vector2(0, 10)
	color_reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color_box.add_child(color_reset)
	_add_tooltip(color_reset, "Reset", "Back to the colour the server uses")

	_build_chalk(column)

	# the list that opens under the panel with the Buy button
	shop_panel = PanelContainer.new()
	shop_panel.visible = false
	shop_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	shop_panel.add_stylebox_override("panel", _glass(Color(0.06, 0.12, 0.18, 0.7), Color(0.55, 1.0, 1.0, 0.45), 10, 6))
	layer.add_child(shop_panel)

	var shop_margin = MarginContainer.new()
	shop_margin.add_constant_override("margin_left", 8)
	shop_margin.add_constant_override("margin_right", 8)
	shop_margin.add_constant_override("margin_top", 6)
	shop_margin.add_constant_override("margin_bottom", 6)
	shop_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop_panel.add_child(shop_margin)

	shop_box = VBoxContainer.new()
	shop_box.add_constant_override("separation", 4)
	shop_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop_margin.add_child(shop_box)


# a see-through, softly outlined box
func _glass(fill, edge, radius, shadow):
	var box = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0, 0, 0, 0.3)
	box.shadow_size = shadow
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box


func _glass_button(button):
	var edge = Color(0.55, 1.0, 1.0, 0.5)
	button.add_stylebox_override("normal", _glass(Color(0.2, 0.9, 0.95, 0.16), edge, 8, 0))
	button.add_stylebox_override("hover", _glass(Color(0.3, 1.0, 1.0, 0.30), Color(0.8, 1.0, 1.0, 0.8), 8, 0))
	button.add_stylebox_override("pressed", _glass(Color(0.3, 1.0, 1.0, 0.45), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
	button.add_stylebox_override("disabled", _glass(Color(0.5, 0.5, 0.5, 0.12), Color(0.7, 0.7, 0.7, 0.25), 8, 0))
	button.add_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_color_override("font_color", Color(1, 1, 1))
	button.add_color_override("font_color_hover", Color(1, 1, 1))
	button.add_color_override("font_color_pressed", Color(1, 1, 1))
	button.add_color_override("font_color_disabled", Color(1, 1, 1, 0.4))


func _process(delta):
	poll_timer += delta
	if poll_timer >= 0.5:
		poll_timer = 0.0
		_poll()
		if active:
			_watch_catch()
		_sync_title()
		if active:
			_expand_chat()
	_refresh()
	# the game reads its keys before this node runs, so let go of its controls only after that
	if pending_unlock:
		pending_unlock = false
		if _typing_field() == null:
			_unlock_hud()


# --- reading what the server tells us ---

# --- coins for catches ---
# When I land a fish my game shares it (id and size) with everyone, the server too, but not its quality. So the HUD finds
# the fish that just went into my inventory and tells the server its quality; the server only pays for a catch it saw.

var catch_seen = ""      # the catch my game is showing, "id|size"
var catch_pending = null # [id, size, since] waiting for the fish to reach the inventory


func _watch_catch():
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		return
	var anim = players[0].get("animation_data")
	var item = anim.get("caught_item", {}) if typeof(anim) == TYPE_DICTIONARY else {}
	var seen = ""
	if typeof(item) == TYPE_DICTIONARY and item.has("id"):
		seen = str(item["id"]) + "|" + str(item.get("size", ""))
	if seen != catch_seen:
		catch_seen = seen
		if seen != "":
			catch_pending = [str(item["id"]), item.get("size", 0.0), OS.get_ticks_msec()]
	if catch_pending == null:
		return
	if OS.get_ticks_msec() - catch_pending[2] > 10000:
		catch_pending = null
		return
	var data = get_node_or_null("/root/PlayerData")
	if data == null or typeof(data.get("inventory")) != TYPE_ARRAY:
		return
	# the newest matching fish in the inventory (it arrives a moment after the catch is shown)
	var inv = data.inventory
	for i in range(inv.size() - 1, max(-1, inv.size() - 41), -1):
		var entry = inv[i]
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id")) == catch_pending[0] \
				and abs(float(entry.get("size", 0.0)) - float(catch_pending[1])) < 0.001:
			var quality = int(clamp(int(entry.get("quality", 0)), 0, 5))
			_send_hidden("!catchcoins " + str(quality) + " " + catch_pending[0])
			catch_pending = null
			return


func _poll():
	var was_active = active
	active = false
	if steam == null:
		return
	var net = get_node_or_null("/root/Network")
	if net == null:
		return
	if net.PLAYING_OFFLINE or net.STEAM_LOBBY_ID <= 0:
		return

	var lobby = net.STEAM_LOBBY_ID
	if str(steam.getLobbyData(lobby, "wp_hud")) != "1":
		return
	active = true
	if not was_active:
		# just arrived on the server (or came back to it): forget the old feed count and cooldown
		last_feeds = -1
		feed_bar_end = 0
		feed_bar_start = 0
		feed_ready_at = 0
		buff_seq = -1
		hello_at = OS.get_ticks_msec() + 3000

	_say_hello(lobby)

	title_text = str(steam.getLobbyData(lobby, "wp_title"))
	var color_text = str(steam.getLobbyData(lobby, "wp_title_color")).replace("#", "")
	title_color = Color(color_text) if color_text.length() == 6 else Color(0.0, 1.0, 1.0)

	var server_color = str(steam.getLobbyData(lobby, "wp_chat_color")).replace("#", "")
	if server_color.length() != 6 or not server_color.is_valid_hex_number():
		server_color = ""
	if server_color != chat_color:
		chat_color = server_color
		_update_rainbow()

	# what the Buy button lists, "id~Label~price;id~Label~price"
	var shop_text = str(steam.getLobbyData(lobby, "wp_shop"))
	if shop_text != shop_signature:
		shop_signature = shop_text
		shop_items = []
		for entry in shop_text.split(";", false):
			var bits = entry.split("~")
			if bits.size() >= 3:
				# a fourth part, if the server sends one, says what the item does (older Feed plugins send three)
				shop_items.append({"id": bits[0], "label": bits[1], "price": int(bits[2]), "desc": bits[3] if bits.size() >= 4 else ""})
		_rebuild_shop()

	feed_cooldown_ms = int(str(steam.getLobbyData(lobby, "wp_feed_cd"))) * 1000

	is_admin = str(steam.getLobbyData(lobby, "wp_admins")).split(",", false).has(str(net.STEAM_ID))
	if not is_admin:
		admin_open = false
	if admin_open:
		_rebuild_admin(net, lobby)

	_poll_chalk(net, lobby)

	# the bet limits "min,max", empty when the server has no gambling
	var gamble_text = str(steam.getLobbyData(lobby, "wp_gamble")).split(",")
	if gamble_text.size() >= 2:
		gamble_min = int(gamble_text[0])
		gamble_max = int(gamble_text[1])
	else:
		gamble_min = 0
		gamble_max = 0

	# mine: "coins,feeds" (the server may add more after that, the mod ignores it)
	var mine = str(steam.getLobbyData(lobby, "wp_p" + str(net.STEAM_ID)))
	var parts = mine.split(",")
	if parts.size() >= 2:
		coins = int(parts[0])
		feeds = int(parts[1])
	else:
		coins = 0
		feeds = 0
	# a feed just counted (from the button or typed), so the wolves are full for the cooldown.
	# The first number we see for this player is only where they stood when they joined, never a feed,
	# except when this player pressed feed a moment ago (a brand new player's very first feed).
	var now = OS.get_ticks_msec()
	if parts.size() < 2:
		pass
	elif last_feeds == -1:
		last_feeds = feeds
		if feeds > 0 and now - feed_pressed_at < 6000:
			_start_feed_bar(now)
	elif feeds > last_feeds:
		last_feeds = feeds
		_start_feed_bar(now)
	elif feeds < last_feeds:
		last_feeds = feeds

	_poll_buff(net, lobby)


# --- buffs bought in the shop ---
# The server publishes my last buff as "number,drink" in wp_b<my id>. When the number goes up I give my own player the
# same effect the game's drink of that name gives (same fields, same values, see player.gd _consume_item), without any
# item. The first number I see after arriving is where I stood, never a purchase. Nothing is saved: the fields are
# timers inside the player.

var buff_seq = -1
var hello_at = 0

const BUFF_NAMES = {
	"speed": "Speed Drink", "speed_burst": "Speed Burst", "catch": "Lucky Catch", "catch_big": "Big Catch",
	"catch_deluxe": "Deluxe Catch", "bounce": "Bouncy", "bounce_big": "Mega Bounce",
}


# tells the server this HUD can apply buffs (it only sells them to players that said so). Only sent to a server that
# says it understands it (wp_buffs), so older servers are not answered with "Command not found"; repeated every 5
# minutes in case the server's plugins were reloaded.
func _say_hello(lobby):
	var now = OS.get_ticks_msec()
	if hello_at == 0 or now < hello_at:
		return
	if str(steam.getLobbyData(lobby, "wp_buffs")) != "1":
		hello_at = now + 3000 # the server may not have published it yet
		return
	if _send_hidden("!wphud buffs"):
		hello_at = now + 300000
	else:
		hello_at = now + 3000


func _poll_buff(net, lobby):
	var parts = str(steam.getLobbyData(lobby, "wp_b" + str(net.STEAM_ID))).split(",")
	var seq = int(parts[0]) if parts.size() >= 2 else 0
	if buff_seq == -1 or seq < buff_seq:
		buff_seq = seq
	elif seq > buff_seq:
		buff_seq = seq
		_apply_buff(parts[1])


func _apply_buff(drink):
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty() or not BUFF_NAMES.has(drink):
		return
	var p = players[0]
	if p.get("boost_timer") == null or p.get("catch_drink_timer") == null or p.get("jump_bonus_timer") == null:
		return # a game version without these fields
	match drink:
		"speed":
			p.boost_timer = 18000
			p.boost_amt = 1.3
		"speed_burst":
			p.boost_timer = 900
			p.boost_amt = 4.0
		"catch":
			_set_catch(p, 1.15, 1.25, 1.0, 1, Vector2(1, 10), 0.0)
		"catch_big":
			_set_catch(p, 1.3, 1.45, 1.0, 2, Vector2(0, 0), 0.25)
		"catch_deluxe":
			_set_catch(p, 1.3, 1.45, 1.25, 3, Vector2(0, 0), 0.0)
		"bounce":
			p.jump_bonus_tier = 1
			p.jump_bonus_timer = 1200
			p.jump_bonus = 2.0
			p.dive_bonus = 2.0
		"bounce_big":
			p.jump_bonus_tier = 2
			p.jump_bonus_timer = 600
			p.jump_bonus = 4.0
			p.dive_bonus = 3.5
	if p.has_method("_sync_sfx"):
		p._sync_sfx("drink_nocap")
	var data = get_node_or_null("/root/PlayerData")
	if data != null and data.has_method("_send_notification"):
		data._send_notification(BUFF_NAMES[drink] + " is active!")


func _set_catch(p, boost, reel, xp, tier, gold_add, gold_percent):
	p.catch_drink_timer = 18000
	p.catch_drink_boost = boost
	p.catch_drink_reel = reel
	p.catch_drink_xp = xp
	p.catch_drink_tier = tier
	p.catch_drink_gold_add = gold_add
	p.catch_drink_gold_percent = gold_percent


func _start_feed_bar(now):
	if feed_cooldown_ms > 0:
		feed_bar_start = now
		feed_bar_end = now + feed_cooldown_ms


func _rebuild_shop():
	for child in shop_box.get_children():
		shop_box.remove_child(child)
		child.queue_free()
	for item in shop_items:
		var button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.align = Button.ALIGN_LEFT
		button.connect("pressed", self, "_on_buy_item", [item["id"]])
		_glass_button(button)
		button.set_meta("price", item["price"])
		button.set_meta("label", item["label"])
		shop_box.add_child(button)
		# hovering over the item says what it does, in the game's own hover box
		if item.get("desc", "") != "":
			_add_tooltip(button, item["label"], item["desc"])
	shop_panel.rect_size = Vector2(0, 0)


# --- the Lonely title ---
# A real title in the game's own list (Cosmetics > Misc). It is registered all the time, so the game can
# show it on other players, but only handed out to the player while they are on the server.
# Someone wearing it looks like a default character to players without this mod, so it is taken off
# again when they leave the server or close the game.

func _lure_id(key):
	return "WolfparkHUD." + key


func _plain_id(key):
	return "title_" + key


func _all_ids():
	var ids = []
	for entry in TITLES:
		ids.append(_lure_id(entry[0]))
		ids.append(_plain_id(entry[0]))
	return ids


func _register_title():
	var globals = get_node_or_null("/root/Globals")
	if globals == null:
		return
	# With Lure (LureRefreshed) installed the titles go through Lure: it changes how name tags are drawn and
	# swaps out any title it did not register itself for a blank one, which is what an unregistered title got.
	var lure = get_node_or_null("/root/SulayreLure")
	var use_lure = lure != null and lure.has_method("add_content")
	for entry in TITLES:
		var key = entry[0]
		if use_lure:
			if not globals.cosmetic_data.has(_lure_id(key)) and lure_tries < 5:
				lure.add_content("WolfparkHUD", key, "mod://titles/" + key + ".tres")
			if globals.cosmetic_data.has(_lure_id(key)):
				title_ids[key] = _lure_id(key)
				continue
			if lure_tries < 5:
				continue # try again at the next poll, Lure may not be ready yet
		_register_plain_title(globals, key, entry[1])
	if use_lure and not (title_ids.size() == TITLES.size()):
		lure_tries += 1


func _register_plain_title(globals, key, text):
	var id = _plain_id(key)
	title_ids[key] = id
	if globals.cosmetic_data.has(id):
		return
	# copy a title the game already has, so every field is exactly what the game (and other mods) expect
	var res = null
	for base in ["title_cozy", "title_rank_1"]:
		if globals.cosmetic_data.has(base):
			res = globals.cosmetic_data[base]["file"].duplicate()
			break
	if res == null:
		var script = load("res://Resources/Scripts/cosmetic_resource.gd")
		if script == null:
			return
		res = script.new()
	res.name = text
	res.desc = "Only for Wolf Park."
	res.title = text
	res.category = "title"
	res.cos_internal_id = 0
	res.in_rotation = false
	res.chest_reward = false
	print("[WolfparkHUD] title registered: ", id, " text='", res.title, "'")
	globals.cosmetic_data[id] = {"file": res}


func _sync_title():
	if active:
		_grant_title()
	else:
		_revoke_title()


func _grant_title():
	var data = get_node_or_null("/root/PlayerData")
	if data == null:
		return
	_register_title()
	var globals = get_node_or_null("/root/Globals")
	if globals != null:
		for key in title_ids.keys():
			var id = title_ids[key]
			if globals.cosmetic_data.has(id) and not data.cosmetics_unlocked.has(id):
				data.cosmetics_unlocked.append(id)
	var worn = data.cosmetics_equipped.get("title", "")
	if not _all_ids().has(worn) and worn != prev_title:
		prev_title = worn
		_save_config()


func _revoke_title():
	var data = get_node_or_null("/root/PlayerData")
	if data == null:
		return
	var ids = _all_ids()
	for id in ids:
		if data.cosmetics_unlocked.has(id):
			data.cosmetics_unlocked.erase(id)
	if ids.has(data.cosmetics_equipped.get("title", "")):
		var globals = get_node_or_null("/root/Globals")
		var back = prev_title
		if back == "" or ids.has(back) or globals == null or not globals.cosmetic_data.has(back):
			back = "title_rank_1"
		data.cosmetics_equipped["title"] = back


# --- server messages in colour ---

func _connect_chat():
	var net = get_node_or_null("/root/Network")
	if net == null or chat_connected:
		return
	if net.has_signal("_chat_update"):
		net.connect("_chat_update", self, "_on_chat_update")
		chat_connected = true


# Every chat line a player writes carries their coloured name, so a global line without any colour tag
# comes from the server (or the game itself). Those get wrapped in the server colour.
func _on_chat_update():
	if not active:
		return
	var net = get_node_or_null("/root/Network")
	if net == null:
		return
	var lines = net.GAMECHAT_COLLECTIONS
	# the map themes' lines first (they can come at any time), then the answers the HUD is waiting for
	var changed = map_themes != null and map_themes.capture(lines)
	if _capture_help(lines):
		changed = true
	elif _capture_bans(lines):
		changed = true
	var wrap = _wrap_color()
	if wrap == "":
		_chat_done(net, lines, changed)
		return
	for i in range(lines.size()):
		var line = str(lines[i])
		if line.find("[color=") == -1 and line.strip_edges() != "":
			var body = line.substr(1) if line.begins_with("\n") else line
			lines[i] = "\n[color=#" + wrap + "]" + body + "[/color]"
			changed = true
	_chat_done(net, lines, changed)


func _chat_done(net, lines, changed):
	help_last_seen = str(lines[lines.size() - 1]) if not lines.empty() else ""
	if not changed:
		return
	var all = ""
	for line in lines:
		all += str(line)
	net.GAMECHAT = all
	var hud = _get_hud()
	if hud != null and hud.has_method("_chat_update"):
		hud._chat_update()


# --- showing it ---

func _get_hud():
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		return null
	var hud = players[0].get("hud")
	if hud == null or not is_instance_valid(hud):
		return null
	return hud


# the chat window starts big on the server: once per game session, so it can still be made small again
func _expand_chat():
	var hud = _get_hud()
	if hud == null or chat_expanded_for == hud.get_instance_id():
		return
	chat_expanded_for = hud.get_instance_id()
	if hud.get("chat_expand") == false and hud.has_method("_on_expand_pressed"):
		hud._on_expand_pressed()


func _refresh():
	if not active:
		panel.visible = false
		compact_button.visible = false
		shop_panel.visible = false
		tray.visible = false
		dragging = false
		_unlock_hud()
		return

	var hud = _get_hud()
	if hud == null:
		panel.visible = false
		compact_button.visible = false
		shop_panel.visible = false
		tray.visible = false
		return

	# only while nothing else is open, like the game's own hotbar. Our own lock on the game
	# (while typing a bet) counts as a popup, so it has to be looked past.
	var show = true
	if hud.get("menu") != 0:
		show = false
	if hud.get("hud_hidden") == true:
		show = false
	var popups = hud.get("popups")
	if typeof(popups) == TYPE_ARRAY:
		for entry in popups:
			if entry != POPUP_ID:
				show = false
	var options = get_node_or_null("/root/OptionsMenu")
	if options != null and options.get("open") == true:
		show = false
	panel.visible = show and not collapsed
	compact_button.visible = show and collapsed
	if not show:
		shop_panel.visible = false
		tray.visible = false
		_unlock_hud()
		return

	if not theme_applied:
		theme_applied = true
		var main = hud.get_node_or_null("main")
		if main != null and main.theme != null:
			panel.theme = main.theme
			shop_panel.theme = main.theme
			tray.theme = main.theme
			compact_button.theme = main.theme
	if collapsed:
		shop_panel.visible = false
		tray.visible = false
		_unlock_hud()
		return

	var now = OS.get_ticks_msec()
	title_label.visible = title_text != ""
	title_label.text = title_text
	title_label.add_color_override("font_color", title_color)
	admin_button.visible = is_admin
	if show_button.visible != is_admin:
		show_button.visible = is_admin
	help_button.visible = true
	# the cloud only shows while the server has a weather/theme on
	var themed = map_themes != null and map_themes.map_on and map_themes.theme != 0
	if weather_button.visible != themed:
		weather_button.visible = themed
	if help_open:
		_refresh_help_buttons(OS.get_ticks_msec())
	if help_capturing and OS.get_ticks_msec() > help_wait_until:
		help_capturing = false # the whole answer is in
	if help_open:
		_rebuild_help()
	help_button.add_color_override("font_color", Color(0.55, 1.0, 1.0) if help_open else Color(1, 1, 1))
	var help_show = help_open and help_button.visible
	if help_show:
		_fit_help()
	if help_box.visible != help_show:
		help_box.visible = help_show
		panel.rect_size = Vector2()
	if color_box.visible != color_open:
		color_box.visible = color_open
		panel.rect_size = Vector2()
	if admin_box.visible != (is_admin and admin_open):
		admin_box.visible = is_admin and admin_open
		panel.rect_size = Vector2() # shrink back to fit when it closes
	if bans_refresh_at > 0 and now >= bans_refresh_at:
		bans_refresh_at = 0
		if bans_open:
			_request_bans(false)
	if bans_capturing and now > bans_wait_until:
		bans_capturing = false # the whole answer is in
	if admin_box.visible:
		if bans_open:
			_refresh_bans_buttons(now)
			_fit_bans()
	_refresh_chalk(now)
	coin_label.text = "Coins: " + str(coins)
	feeds_label.text = "Fed: " + str(feeds)
	feed_button.disabled = now < feed_ready_at or now < feed_bar_end
	if now < feed_bar_end and feed_bar_end > feed_bar_start:
		var progress = clamp(float(now - feed_bar_start) / float(feed_bar_end - feed_bar_start), 0.0, 1.0)
		feed_bar.visible = true
		feed_button.add_color_override("font_color_disabled", Color(1, 1, 1, 0.35 + 0.65 * progress))
		feed_bar.rect_position = Vector2(1, 1)
		feed_bar.rect_size = Vector2(max(0.0, (feed_button.rect_size.x - 2) * progress), max(0.0, feed_button.rect_size.y - 2))
	else:
		feed_bar.visible = false

	_fit_panel()
	_place_tray()

	# the gamble row only exists when the server has gambling
	var gamble_on = gamble_max > 0
	bet_field.visible = gamble_on
	gamble_button.visible = gamble_on
	bet_field.placeholder_text = str(gamble_min) + "-" + str(gamble_max)
	gamble_button.disabled = now < gamble_ready_at or coins < max(gamble_min, 1)

	buy_button.visible = shop_items.size() > 0
	buy_button.disabled = now < buy_ready_at
	shop_panel.visible = shop_open and shop_items.size() > 0
	if shop_panel.visible:
		var screen = get_viewport().get_visible_rect().size
		var below = panel.rect_position + Vector2(0, panel.rect_size.y + 4)
		if below.y + shop_panel.rect_size.y > screen.y - 4:
			# no room under the panel: beside it instead (left if the right side is off screen)
			var beside = Vector2(panel.rect_position.x + panel.rect_size.x + 4, panel.rect_position.y)
			if beside.x + shop_panel.rect_size.x > screen.x:
				beside.x = panel.rect_position.x - shop_panel.rect_size.x - 4
			below = Vector2(max(0, beside.x), clamp(beside.y, 0, max(0, screen.y - shop_panel.rect_size.y - 4)))
		shop_panel.rect_position = below
		for button in shop_box.get_children():
			var price = button.get_meta("price")
			button.text = str(button.get_meta("label")) + "  -  " + str(price)
			button.disabled = coins < price or now < buy_ready_at


# --- the buttons ---

var shop_open = false


# Sends a message that only the server gets, in the same shape as a normal chat message so the server reads it
# as the command it is. Nothing is shown in your chat and nobody else receives it.
func _say(text):
	if text.strip_edges().to_lower() == "!feed":
		feed_pressed_at = OS.get_ticks_msec()
	if _send_hidden(text):
		return
	# could not do it quietly, so say it in chat like normal
	var hud = _get_hud()
	if hud != null and hud.has_method("_send_message"):
		hud._send_message(text)


func _send_hidden(text):
	if text.strip_edges().to_lower() == "!feed":
		feed_pressed_at = OS.get_ticks_msec()
	if steam == null:
		return false
	var net = get_node_or_null("/root/Network")
	var data = get_node_or_null("/root/PlayerData")
	var globals = get_node_or_null("/root/Globals")
	if net == null or data == null or globals == null:
		return false
	if net.STEAM_LOBBY_ID <= 0 or net.PLAYING_OFFLINE:
		return false

	var host = int(steam.getLobbyOwner(net.STEAM_LOBBY_ID))
	if host <= 0 or host == net.STEAM_ID:
		return false

	var color = "ffffff"
	var equipped = data.cosmetics_equipped
	if typeof(equipped) == TYPE_DICTIONARY and equipped.has("primary_color") and globals.cosmetic_data.has(equipped["primary_color"]):
		var base = globals.cosmetic_data[equipped["primary_color"]]["file"].main_color
		color = str((base * Color(0.95, 0.9, 0.9)).to_html())

	net._send_P2P_Packet({
		"type": "message",
		"message": "%u: " + text,
		"color": color,
		"local": false,
		"position": net.MESSAGE_ORIGIN,
		"zone": net.MESSAGE_ZONE,
		"zone_owner": data.player_saved_zone_owner
	}, str(host), 2, net.CHANNELS.GAME_STATE)
	return true


func _on_feed():
	feed_pressed_at = OS.get_ticks_msec()
	feed_ready_at = OS.get_ticks_msec() + FEED_DEBOUNCE_MS
	_say("!feed")


# the game's own hover box (the one the backpack uses), so it looks and behaves like the rest of the game
func _add_tooltip(control, header, body):
	var scene = load("res://Scenes/Singletons/Tooltips/tooltip_node.tscn")
	if scene == null or get_node_or_null("/root/Tooltip") == null:
		control.hint_tooltip = header # no game tooltips here, the plain one will do
		return
	var tip = scene.instance()
	tip.header = "[color=#6a4420]" + header + "[/color]"
	tip.body = body
	tip.mouse_filter = Control.MOUSE_FILTER_PASS
	control.add_child(tip)
	return tip


func _on_board():
	var now = OS.get_ticks_msec()
	if now < board_ready_at:
		return
	board_ready_at = now + 1500
	_say("!wolves")


# --- the admin panel ---

func _on_admin_toggle():
	admin_open = not admin_open
	admin_signature = ""
	if not admin_open and reason_field != null and is_instance_valid(reason_field) and reason_field.has_focus():
		reason_field.release_focus()
	if admin_open and bans_open:
		_request_bans(true) # it was left on the ban list, show the current one
	admin_button.update()
	if admin_open:
		var net = get_node_or_null("/root/Network")
		if net != null:
			_rebuild_admin(net, net.STEAM_LOBBY_ID)


# everyone in the lobby except the host (the server) and yourself, each with Kick and Ban
func _rebuild_admin(net, lobby):
	var host = str(steam.getLobbyOwner(lobby)) if steam != null else ""
	var people = []
	for member in net.LOBBY_MEMBERS:
		var id = str(member.get("steam_id", ""))
		if id == "" or id == host or id == str(net.STEAM_ID):
			continue
		people.append([str(member.get("steam_name", id)), id])
	people.sort_custom(self, "_by_name")
	var waiting = bans_open and not bans_got and OS.get_ticks_msec() < bans_wait_until
	# in the ban list the players don't matter, so a player joining does not rebuild it (and close a reason box)
	var still_here = false
	for person in people:
		if person[1] == ban_reason_for:
			still_here = true
	if not still_here:
		ban_reason_for = "" # that player left
	var signature = str([true, bans_list, bans_total, bans_got, reason_for, waiting]) if bans_open else str([people, ban_reason_for])
	if signature == admin_signature:
		return
	admin_signature = signature
	if reason_field != null and is_instance_valid(reason_field) and reason_field.has_focus():
		reason_field.release_focus()
	reason_field = null
	bans_scroll = null
	bans_rows = null
	for child in admin_box.get_children():
		admin_box.remove_child(child)
		child.queue_free()
	# the top row: the total (players online: everyone but the host, you included) and the Bans / Players button
	var head = HBoxContainer.new()
	head.add_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	admin_box.add_child(head)
	var total = Label.new()
	total.text = ("Bans: " + str(bans_total)) if bans_open else ("Players online: " + str(people.size() + 1))
	total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total.add_color_override("font_color", Color(0.55, 1.0, 1.0))
	head.add_child(total)
	var mode_button = Button.new()
	mode_button.text = "Players" if bans_open else "Bans"
	mode_button.focus_mode = Control.FOCUS_NONE
	mode_button.rect_min_size = Vector2(64, 0)
	mode_button.connect("pressed", self, "_on_bans_toggle")
	_glass_button(mode_button)
	head.add_child(mode_button)
	_add_tooltip(mode_button, "Bans" if not bans_open else "Players", "The server's ban list: unban someone or add a reason" if not bans_open else "Back to the players on the server")
	if bans_open:
		_build_bans_view(waiting)
		panel.rect_size = Vector2()
		return
	if people.empty():
		var none = Label.new()
		none.text = "No other players"
		none.add_color_override("font_color", Color(1, 1, 1, 0.55))
		admin_box.add_child(none)
	for person in people:
		var row = HBoxContainer.new()
		row.add_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		admin_box.add_child(row)
		var name = Label.new()
		name.text = person[0]
		name.clip_text = true
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.rect_min_size = Vector2(120, 0)
		name.add_color_override("font_color", Color(1, 1, 1))
		row.add_child(name)
		var kick = Button.new()
		kick.text = "Kick"
		kick.focus_mode = Control.FOCUS_NONE
		kick.connect("pressed", self, "_on_kick", [person[1]])
		_glass_button(kick)
		row.add_child(kick)
		var ban = Button.new()
		ban.text = "Ban"
		ban.focus_mode = Control.FOCUS_NONE
		ban.rect_min_size = Vector2(52, 0)
		ban.set_meta("ban_id", person[1])
		ban.connect("pressed", self, "_on_ban", [person[1]])
		_glass_button(ban)
		ban.add_stylebox_override("normal", _glass(Color(0.45, 0.08, 0.08, 0.45), Color(1.0, 0.5, 0.5, 0.55), 8, 0))
		if ban_reason_for == person[1]:
			ban.add_stylebox_override("normal", _glass(Color(0.75, 0.12, 0.12, 0.65), Color(1.0, 0.6, 0.6, 0.95), 8, 0))
		row.add_child(ban)
		if ban_reason_for == person[1]:
			_add_ban_box(person[1])
	panel.rect_size = Vector2()


func _by_name(a, b):
	return a[0].to_lower() < b[0].to_lower()


# the server's own kick and ban commands, by Steam ID so names with spaces or twins can't go wrong
func _on_kick(id):
	_say("!kick " + str(id))


# Ban opens a box under the player for the reason (optional); the Ban button in it, or Enter, sends the ban.
# The reason goes into bans.txt next to the name and shows in the ban list.
func _on_ban(id):
	ban_reason_for = "" if ban_reason_for == id else id
	ban_reason_text = ""
	_rebuild_admin_now()


func _add_ban_box(id):
	var font = _small_font()
	var edit = HBoxContainer.new()
	edit.add_constant_override("separation", 6)
	edit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	admin_box.add_child(edit)
	var field = LineEdit.new()
	field.placeholder_text = "Reason (optional)"
	field.max_length = BAN_REASON_MAX
	field.text = ban_reason_text
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.rect_min_size = Vector2(150, 0)
	field.caret_blink = true
	field.add_stylebox_override("normal", _glass(Color(0, 0, 0, 0.30), Color(0.55, 1.0, 1.0, 0.35), 8, 0))
	field.add_stylebox_override("focus", _glass(Color(0, 0, 0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
	field.add_color_override("font_color", Color(1, 1, 1))
	if font != null:
		field.add_font_override("font", font)
	field.connect("text_changed", self, "_on_ban_reason_changed")
	field.connect("focus_entered", self, "_on_bet_focus")
	field.connect("focus_exited", self, "_on_bet_unfocus")
	field.connect("text_entered", self, "_on_ban_entered", [id])
	edit.add_child(field)
	reason_field = field
	field.call_deferred("grab_focus")
	var go = Button.new()
	go.text = "Ban"
	go.focus_mode = Control.FOCUS_NONE
	go.rect_min_size = Vector2(52, 0)
	go.connect("pressed", self, "_on_ban_confirm", [id])
	_glass_button(go)
	go.add_stylebox_override("normal", _glass(Color(0.75, 0.12, 0.12, 0.65), Color(1.0, 0.6, 0.6, 0.95), 8, 0))
	edit.add_child(go)


func _on_ban_reason_changed(text):
	ban_reason_text = text


func _on_ban_entered(_text, id):
	_on_ban_confirm(id)


func _on_ban_confirm(id):
	var reason = ban_reason_text
	if reason_field != null and is_instance_valid(reason_field):
		reason = reason_field.text
	reason = reason.replace("\n", " ").replace("\"", "'").strip_edges().left(BAN_REASON_MAX)
	# always with the quotes: the server's !ban asks for them as soon as there is anything after the ID
	_say("!ban " + id + " \"" + reason + "\"")
	ban_reason_for = ""
	ban_reason_text = ""
	_rebuild_admin_now()


# --- the ban list ---
# The Cove server answers the hidden !banlist (admins only) with "Bans: N" and then one "steamid|name|reason" line per
# ban, newest first, as chat messages from the server. They are taken out of the chat and shown in the admin panel.
# Unban sends !unban, a reason sends !banreason; the server still checks that you are an admin.

func _on_bans_toggle():
	bans_open = not bans_open
	reason_for = ""
	ban_reason_for = ""
	ban_reason_text = ""
	unban_armed.clear()
	admin_signature = ""
	if bans_open:
		_request_bans(true)
	_rebuild_admin_now()


func _rebuild_admin_now():
	var net = get_node_or_null("/root/Network")
	if net != null and admin_open:
		_rebuild_admin(net, net.STEAM_LOBBY_ID)


# clear = false keeps the list on screen until the new answer comes (after an unban or a new reason)
func _request_bans(clear):
	bans_text = ""
	bans_capturing = false
	if clear:
		bans_got = false
		bans_list = []
		bans_total = 0
	bans_wait_until = OS.get_ticks_msec() + 5000
	_say("!banlist")


# called for every new chat line while an answer is expected; true when the line was taken out of the chat
func _capture_bans(lines):
	if lines.empty():
		return false
	var last = str(lines[lines.size() - 1])
	if last == help_last_seen:
		return false # nothing new in the global chat (it was a local message)
	var now = OS.get_ticks_msec()
	if now > bans_wait_until:
		return false
	if last.find("[color=") != -1:
		return false # a player's message: those always carry their coloured name
	var body = last.substr(1) if last.begins_with("\n") else last
	if not bans_capturing:
		if not body.strip_edges().begins_with("Bans:"):
			return false
		bans_capturing = true
		bans_text = body
	else:
		bans_text += body # the server cuts long messages into pieces, they join back up exactly
	bans_wait_until = now + 1500 # a little longer for the next piece
	lines.remove(lines.size() - 1)
	_parse_bans(bans_text)
	return true


func _parse_bans(text):
	var list = []
	var first = true
	for line in text.split("\n", false):
		if first:
			first = false
			bans_total = int(line.replace("Bans:", "").strip_edges())
			bans_got = true
			continue
		var parts = line.split("|", true)
		if parts.size() < 3:
			continue # a piece that is not complete yet, or not part of the list
		var id = parts[0].strip_edges()
		if id.length() < 15 or not id.is_valid_integer():
			continue
		list.append([id, parts[1].strip_edges(), parts[2].strip_edges()])
	bans_list = list


func _build_bans_view(waiting):
	if not bans_got:
		var asking = Label.new()
		asking.text = "Asking the server..." if waiting else "The server did not answer !banlist"
		asking.add_color_override("font_color", Color(1, 1, 1, 0.55))
		admin_box.add_child(asking)
		return
	if bans_list.empty():
		var none = Label.new()
		none.text = "No bans"
		none.add_color_override("font_color", Color(1, 1, 1, 0.55))
		admin_box.add_child(none)
		return
	if bans_total > bans_list.size():
		var cut = Label.new()
		cut.text = "Showing the newest " + str(bans_list.size())
		cut.add_color_override("font_color", Color(1, 1, 1, 0.55))
		admin_box.add_child(cut)
	bans_scroll = ScrollContainer.new()
	bans_scroll.scroll_horizontal_enabled = false
	bans_scroll.rect_min_size = Vector2(BANS_WIDTH, 0)
	bans_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	admin_box.add_child(bans_scroll)
	var bar = bans_scroll.get_v_scrollbar()
	bar.add_stylebox_override("scroll", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	bar.add_stylebox_override("scroll_focus", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	bar.add_stylebox_override("grabber", _glass(Color(0.3, 1.0, 1.0, 0.35), Color(0.8, 1.0, 1.0, 0.6), 4, 0))
	bar.add_stylebox_override("grabber_highlight", _glass(Color(0.3, 1.0, 1.0, 0.55), Color(0.8, 1.0, 1.0, 0.9), 4, 0))
	bar.add_stylebox_override("grabber_pressed", _glass(Color(0.3, 1.0, 1.0, 0.7), Color(0.8, 1.0, 1.0, 1.0), 4, 0))
	bans_rows = VBoxContainer.new()
	bans_rows.add_constant_override("separation", 6)
	bans_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bans_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bans_scroll.add_child(bans_rows)
	for entry in bans_list:
		_add_ban_row(entry)
	_fit_bans()


# one ban: the name with Reason and Unban, the reason under it, and the reason box when it is open
func _add_ban_row(entry):
	var id = entry[0]
	var font = _small_font()
	var box = VBoxContainer.new()
	box.add_constant_override("separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bans_rows.add_child(box)

	var row = HBoxContainer.new()
	row.add_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var name = Label.new()
	name.text = entry[1] if entry[1] != "" else id
	name.clip_text = true
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.rect_min_size = Vector2(120, 0)
	name.add_color_override("font_color", Color(1, 1, 1))
	row.add_child(name)
	_add_tooltip(name, name.text, "Steam ID " + id)
	var reason_button = Button.new()
	reason_button.text = "Reason"
	reason_button.focus_mode = Control.FOCUS_NONE
	reason_button.connect("pressed", self, "_on_reason_toggle", [id])
	_glass_button(reason_button)
	if reason_for == id:
		reason_button.add_stylebox_override("normal", _glass(Color(0.3, 1.0, 1.0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
	row.add_child(reason_button)
	var unban = Button.new()
	unban.text = "Unban"
	unban.focus_mode = Control.FOCUS_NONE
	unban.rect_min_size = Vector2(56, 0)
	unban.set_meta("unban_id", id)
	unban.connect("pressed", self, "_on_unban", [id])
	_glass_button(unban)
	row.add_child(unban)

	var why = Label.new()
	why.text = entry[2] if entry[2] != "" else "No reason given"
	why.autowrap = true
	why.rect_min_size = Vector2(BANS_WIDTH - 14, 0) # room for the scrollbar
	why.add_color_override("font_color", Color(1, 1, 1, 0.8) if entry[2] != "" else Color(1, 1, 1, 0.4))
	if font != null:
		why.add_font_override("font", font)
	box.add_child(why)

	if reason_for == id:
		var edit = HBoxContainer.new()
		edit.add_constant_override("separation", 6)
		edit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(edit)
		var field = LineEdit.new()
		field.placeholder_text = "Reason for this ban"
		field.max_length = BAN_REASON_MAX
		field.text = entry[2]
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.caret_blink = true
		field.add_stylebox_override("normal", _glass(Color(0, 0, 0, 0.30), Color(0.55, 1.0, 1.0, 0.35), 8, 0))
		field.add_stylebox_override("focus", _glass(Color(0, 0, 0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
		field.add_color_override("font_color", Color(1, 1, 1))
		if font != null:
			field.add_font_override("font", font)
		field.connect("focus_entered", self, "_on_bet_focus")
		field.connect("focus_exited", self, "_on_bet_unfocus")
		field.connect("text_entered", self, "_on_reason_entered", [id])
		edit.add_child(field)
		reason_field = field
		field.call_deferred("grab_focus")
		var save = Button.new()
		save.text = "Save"
		save.focus_mode = Control.FOCUS_NONE
		save.connect("pressed", self, "_on_reason_save", [id])
		_glass_button(save)
		if font != null:
			save.add_font_override("font", font)
		edit.add_child(save)


# "Sure?" on an Unban that waits for its second click
func _refresh_bans_buttons(now):
	if bans_rows == null or not is_instance_valid(bans_rows):
		return
	for box in bans_rows.get_children():
		for row in box.get_children():
			for b in row.get_children():
				if b is Button and b.has_meta("unban_id"):
					b.text = "Sure?" if unban_armed.get(b.get_meta("unban_id"), 0) > now else "Unban"


func _fit_bans():
	if bans_scroll == null or not is_instance_valid(bans_scroll) or bans_rows == null:
		return
	var content = bans_rows.get_combined_minimum_size().y
	var room = BANS_MAX_HEIGHT
	if bans_scroll.is_inside_tree() and admin_box.visible:
		room = min(room, get_viewport().get_visible_rect().size.y - bans_scroll.rect_global_position.y - 16)
	var height = floor(clamp(content, 0, max(60, room)))
	if bans_scroll.rect_min_size.y != height:
		bans_scroll.rect_min_size = Vector2(BANS_WIDTH, height)
		bans_scroll.rect_size = Vector2(BANS_WIDTH, height)
		panel.rect_size = Vector2()


# an unban needs a second click within a few seconds
func _on_unban(id):
	var now = OS.get_ticks_msec()
	if unban_armed.get(id, 0) > now:
		unban_armed.erase(id)
		_say("!unban " + id)
		for i in range(bans_list.size()):
			if bans_list[i][0] == id:
				bans_list.remove(i)
				break
		bans_total = int(max(0, bans_total - 1))
		if reason_for == id:
			reason_for = ""
		bans_refresh_at = now + 1200 # then ask again to show what the server really has
		_rebuild_admin_now()
	else:
		unban_armed[id] = now + 3000


func _on_reason_toggle(id):
	reason_for = "" if reason_for == id else id
	_rebuild_admin_now()


func _on_reason_entered(_text, id):
	_on_reason_save(id)


func _on_reason_save(id):
	if reason_field == null or not is_instance_valid(reason_field):
		return
	var text = reason_field.text.replace("\n", " ").strip_edges()
	if text == "":
		reason_field.grab_focus()
		return
	text = text.left(BAN_REASON_MAX)
	_say("!banreason " + id + " " + text)
	for entry in bans_list:
		if entry[0] == id:
			entry[2] = text.replace("|", "/").replace("[", "(").replace("]", ")")
	reason_for = ""
	bans_refresh_at = OS.get_ticks_msec() + 1200
	_rebuild_admin_now()


# a small shield, drawn so it does not depend on any font having an icon for it
func _draw_admin_icon():
	var b = admin_button
	var c = Color(1, 1, 1, 0.95) if not admin_open else Color(0.55, 1.0, 1.0, 1.0)
	var o = b.rect_size / 2.0
	var pts = PoolVector2Array([o + Vector2(-6, -7), o + Vector2(6, -7), o + Vector2(6, 0), o + Vector2(0, 7), o + Vector2(-6, 0)])
	b.draw_colored_polygon(pts, Color(c.r, c.g, c.b, 0.25))
	pts.append(pts[0])
	b.draw_polyline(pts, c, 1.5, true)
	b.draw_line(o + Vector2(0, -4), o + Vector2(0, 4), c, 1.5)


# the clipboard is drawn, so it does not depend on any font having an icon for it
func _draw_clipboard():
	var b = board_button
	var c = Color(1, 1, 1, 0.95) if not b.disabled else Color(1, 1, 1, 0.4)
	var o = (b.rect_size - Vector2(12, 14)) / 2.0
	o = Vector2(floor(o.x), floor(o.y))
	b.draw_rect(Rect2(o + Vector2(0, 2), Vector2(12, 12)), c, false)
	b.draw_rect(Rect2(o + Vector2(3, 0), Vector2(6, 3)), c, true)
	b.draw_rect(Rect2(o + Vector2(3, 6), Vector2(6, 1)), c, true)
	b.draw_rect(Rect2(o + Vector2(3, 9), Vector2(6, 1)), c, true)


func _on_buy_toggle():
	shop_open = not shop_open


func _on_buy_item(id):
	buy_ready_at = OS.get_ticks_msec() + BUY_DEBOUNCE_MS
	shop_open = false
	_say("!buy " + str(id))


func _on_gamble():
	_do_gamble()


func _on_bet_entered(text):
	_do_gamble()
	bet_field.release_focus()


func _do_gamble():
	# the server explains the limits or missing coins in chat
	var amount = int(bet_field.text)
	if amount <= 0:
		return
	gamble_ready_at = OS.get_ticks_msec() + GAMBLE_DEBOUNCE_MS
	_say("!gamble " + str(amount))


# only digits in the bet box
func _on_bet_changed(text):
	var clean = ""
	for i in range(text.length()):
		var c = text[i]
		if c >= "0" and c <= "9":
			clean += c
	if clean != text:
		var caret = bet_field.caret_position
		bet_field.text = clean
		bet_field.caret_position = min(caret, clean.length())


# While the box has the keyboard the game must not react to the keys: the game counts a "popup" as
# something that takes over the controls, which is what stops digits from changing the hotbar
func _on_bet_focus():
	var hud = _get_hud()
	if hud == null:
		return
	var popups = hud.get("popups")
	if typeof(popups) == TYPE_ARRAY and not popups.has(POPUP_ID):
		popups.append(POPUP_ID)
	locked_hud = hud


func _on_bet_unfocus():
	pending_unlock = true


func _typing_field():
	if bet_field != null and bet_field.has_focus():
		return bet_field
	if chalk_name_field != null and chalk_name_field.has_focus():
		return chalk_name_field
	if help_arg_field != null and is_instance_valid(help_arg_field) and help_arg_field.has_focus():
		return help_arg_field
	if reason_field != null and is_instance_valid(reason_field) and reason_field.has_focus():
		return reason_field
	return null


func _unlock_hud():
	if locked_hud != null and is_instance_valid(locked_hud):
		var popups = locked_hud.get("popups")
		if typeof(popups) == TYPE_ARRAY:
			popups.erase(POPUP_ID)
	locked_hud = null


# --- the Chalk menu ---
# Opens under the panel with the Chalk button. Pick a canvas (it follows the nearest one until you click one),
# type a name and Save, or Load, Share or Delete one of your saves. Everything goes through the server's own
# !chalk commands, so the server still decides and answers in chat.

func _build_chalk(column):
	chalk_box = VBoxContainer.new()
	chalk_box.visible = false
	chalk_box.add_constant_override("separation", 4)
	chalk_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(chalk_box)

	var canvas_row = HBoxContainer.new()
	canvas_row.add_constant_override("separation", 4)
	canvas_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_box.add_child(canvas_row)
	var label = Label.new()
	label.text = "Canvas"
	label.add_color_override("font_color", Color(0.75, 0.95, 1.0))
	canvas_row.add_child(label)
	chalk_canvas_buttons = []
	for i in range(CHALK_CANVASES):
		var b = Button.new()
		b.text = str(i)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.rect_min_size = Vector2(28, 0)
		b.connect("pressed", self, "_on_chalk_canvas", [i])
		_glass_button(b)
		canvas_row.add_child(b)
		chalk_canvas_buttons.append(b)
	chalk_near_label = Label.new()
	chalk_near_label.add_color_override("font_color", Color(1, 1, 1, 0.55))
	chalk_near_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_row.add_child(chalk_near_label)
	# admins: wipe the picked canvas for everybody (!clearchalk), second click confirms
	chalk_clear_button = Button.new()
	chalk_clear_button.text = "Clear"
	chalk_clear_button.visible = false
	chalk_clear_button.focus_mode = Control.FOCUS_NONE
	chalk_clear_button.connect("pressed", self, "_on_chalk_clear")
	_glass_button(chalk_clear_button)
	chalk_clear_button.add_stylebox_override("normal", _glass(Color(0.45, 0.08, 0.08, 0.45), Color(1.0, 0.5, 0.5, 0.55), 8, 0))
	canvas_row.add_child(chalk_clear_button)
	_add_tooltip(chalk_clear_button, "Clear canvas", "Wipes the picked canvas for everybody. Click twice")

	chalk_save_row = HBoxContainer.new()
	chalk_save_row.add_constant_override("separation", 6)
	chalk_save_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_box.add_child(chalk_save_row)
	chalk_name_field = LineEdit.new()
	chalk_name_field.placeholder_text = "save name"
	chalk_name_field.max_length = CHALK_NAME_MAX
	chalk_name_field.rect_min_size = Vector2(130, 0)
	chalk_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chalk_name_field.caret_blink = true
	chalk_name_field.add_stylebox_override("normal", _glass(Color(0, 0, 0, 0.30), Color(0.55, 1.0, 1.0, 0.35), 8, 0))
	chalk_name_field.add_stylebox_override("focus", _glass(Color(0, 0, 0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
	chalk_name_field.add_color_override("font_color", Color(1, 1, 1))
	chalk_name_field.connect("text_changed", self, "_on_chalk_name_changed")
	chalk_name_field.connect("focus_entered", self, "_on_bet_focus")
	chalk_name_field.connect("focus_exited", self, "_on_bet_unfocus")
	chalk_name_field.connect("text_entered", self, "_on_chalk_name_entered")
	chalk_save_row.add_child(chalk_name_field)
	chalk_save_button = Button.new()
	chalk_save_button.text = "Save"
	chalk_save_button.focus_mode = Control.FOCUS_NONE
	chalk_save_button.rect_min_size = Vector2(64, 0)
	chalk_save_button.connect("pressed", self, "_on_chalk_save")
	_glass_button(chalk_save_button)
	chalk_save_row.add_child(chalk_save_button)

	# somebody is sharing a save with you
	chalk_offer_row = HBoxContainer.new()
	chalk_offer_row.visible = false
	chalk_offer_row.add_constant_override("separation", 6)
	chalk_offer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_box.add_child(chalk_offer_row)
	chalk_offer_label = Label.new()
	chalk_offer_label.clip_text = true
	chalk_offer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chalk_offer_label.rect_min_size = Vector2(120, 0)
	chalk_offer_label.add_color_override("font_color", Color(1.0, 0.85, 0.4))
	chalk_offer_row.add_child(chalk_offer_label)
	var accept = Button.new()
	accept.text = "Accept"
	accept.focus_mode = Control.FOCUS_NONE
	accept.connect("pressed", self, "_on_chalk_offer", [true])
	_glass_button(accept)
	chalk_offer_row.add_child(accept)
	var decline = Button.new()
	decline.text = "Decline"
	decline.focus_mode = Control.FOCUS_NONE
	decline.connect("pressed", self, "_on_chalk_offer", [false])
	_glass_button(decline)
	chalk_offer_row.add_child(decline)

	# your saves fold away with this button, so a long list does not push the rest off the screen
	chalk_saves_button = Button.new()
	chalk_saves_button.focus_mode = Control.FOCUS_NONE
	chalk_saves_button.align = Button.ALIGN_LEFT
	chalk_saves_button.connect("pressed", self, "_on_chalk_saves_toggle")
	_glass_button(chalk_saves_button)
	chalk_box.add_child(chalk_saves_button)
	_add_tooltip(chalk_saves_button, "My saves", "Show or hide the list of your saved canvases")

	chalk_list = VBoxContainer.new()
	chalk_list.add_constant_override("separation", 3)
	chalk_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_box.add_child(chalk_list)

	# admins only: everybody's saves, each player opens to show their drawings
	chalk_all_button = Button.new()
	chalk_all_button.visible = false
	chalk_all_button.focus_mode = Control.FOCUS_NONE
	chalk_all_button.align = Button.ALIGN_LEFT
	chalk_all_button.connect("pressed", self, "_on_chalk_all_toggle")
	_glass_button(chalk_all_button)
	chalk_box.add_child(chalk_all_button)
	_add_tooltip(chalk_all_button, "All players", "Every player's chalk saves, to look at and load")

	chalk_all_list = VBoxContainer.new()
	chalk_all_list.visible = false
	chalk_all_list.add_constant_override("separation", 3)
	chalk_all_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_box.add_child(chalk_all_list)

	_build_chalk_changes()


# admins: "Recent changes" lists who changed the chalk in the last 15 minutes to 48 hours (the server keeps that log, see
# the Chalk Observer plugin). Pick a player, a time and a canvas (or all), then Check or Roll back. The HUD asks the server
# for the list with the hidden !chalkchanges <time> (and !chalkchanges off when it closes) and reads it from "wp_cx<my id>":
# id~name~changes~c0,c1,c2,c3~minutes ago;...   Rolling back sends the normal !chalkrollback, the server decides.
func _build_chalk_changes():
	chalk_changes_button = Button.new()
	chalk_changes_button.visible = false
	chalk_changes_button.focus_mode = Control.FOCUS_NONE
	chalk_changes_button.align = Button.ALIGN_LEFT
	chalk_changes_button.connect("pressed", self, "_on_chalk_changes_toggle")
	_glass_button(chalk_changes_button)
	chalk_box.add_child(chalk_changes_button)
	_add_tooltip(chalk_changes_button, "Recent changes", "Who changed the chalk lately, and a way to put one player's chalk back")

	chalk_changes_box = VBoxContainer.new()
	chalk_changes_box.visible = false
	chalk_changes_box.add_constant_override("separation", 4)
	chalk_changes_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_box.add_child(chalk_changes_box)

	var time_row = HBoxContainer.new()
	time_row.add_constant_override("separation", 4)
	time_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_changes_box.add_child(time_row)
	var time_label = Label.new()
	time_label.text = "Last"
	time_label.add_color_override("font_color", Color(0.75, 0.95, 1.0))
	time_row.add_child(time_label)
	chalk_changes_window_field = LineEdit.new()
	chalk_changes_window_field.text = chalk_changes_window
	chalk_changes_window_field.max_length = 8
	chalk_changes_window_field.placeholder_text = "5m, 2h, 1d, all"
	chalk_changes_window_field.rect_min_size = Vector2(110, 0)
	chalk_changes_window_field.connect("text_entered", self, "_on_chalk_changes_time_entered")
	time_row.add_child(chalk_changes_window_field)
	var time_go = Button.new()
	time_go.text = "Show"
	time_go.focus_mode = Control.FOCUS_NONE
	time_go.connect("pressed", self, "_on_chalk_changes_time_entered", [""])
	_glass_button(time_go)
	time_row.add_child(time_go)
	_add_tooltip(time_go, "Show", "Minutes (5m), hours (2h) or days (1d); \"all\" is everything the server remembers (48 hours)")

	chalk_changes_note = Label.new()
	chalk_changes_note.add_color_override("font_color", Color(1, 1, 1, 0.55))
	chalk_changes_box.add_child(chalk_changes_note)

	# a fixed width, at most CHANGES_MAX_HEIGHT tall, the rest scrolls
	chalk_changes_scroll = ScrollContainer.new()
	chalk_changes_scroll.scroll_horizontal_enabled = false
	chalk_changes_scroll.rect_min_size = Vector2(CHANGES_WIDTH, 0)
	chalk_changes_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	chalk_changes_box.add_child(chalk_changes_scroll)
	var bar = chalk_changes_scroll.get_v_scrollbar()
	bar.add_stylebox_override("scroll", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	bar.add_stylebox_override("scroll_focus", _glass(Color(0, 0, 0, 0.25), Color(0.55, 1.0, 1.0, 0.25), 4, 0))
	bar.add_stylebox_override("grabber", _glass(Color(0.3, 1.0, 1.0, 0.35), Color(0.8, 1.0, 1.0, 0.6), 4, 0))
	bar.add_stylebox_override("grabber_highlight", _glass(Color(0.3, 1.0, 1.0, 0.55), Color(0.8, 1.0, 1.0, 0.9), 4, 0))
	bar.add_stylebox_override("grabber_pressed", _glass(Color(0.3, 1.0, 1.0, 0.7), Color(0.8, 1.0, 1.0, 1.0), 4, 0))
	chalk_changes_rows = VBoxContainer.new()
	chalk_changes_rows.add_constant_override("separation", 3)
	chalk_changes_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chalk_changes_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_changes_scroll.add_child(chalk_changes_rows)

	# the roll back controls: what is picked, which canvas, Check and Roll back
	chalk_rb_label = Label.new()
	chalk_rb_label.clip_text = true
	chalk_rb_label.rect_min_size = Vector2(CHANGES_WIDTH, 0)
	chalk_rb_label.add_color_override("font_color", Color(1.0, 0.85, 0.4))
	chalk_changes_box.add_child(chalk_rb_label)

	var canvas_row = HBoxContainer.new()
	canvas_row.add_constant_override("separation", 4)
	canvas_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chalk_changes_box.add_child(canvas_row)
	var canvas_label = Label.new()
	canvas_label.text = "Canvas"
	canvas_label.add_color_override("font_color", Color(0.75, 0.95, 1.0))
	canvas_row.add_child(canvas_label)
	chalk_rb_all = Button.new()
	chalk_rb_all.text = "All"
	chalk_rb_all.toggle_mode = true
	chalk_rb_all.focus_mode = Control.FOCUS_NONE
	chalk_rb_all.rect_min_size = Vector2(40, 0)
	chalk_rb_all.connect("pressed", self, "_on_chalk_rb_canvas", [-1])
	_glass_button(chalk_rb_all)
	canvas_row.add_child(chalk_rb_all)
	chalk_rb_canvas_buttons = []
	for i in range(CHALK_CANVASES):
		var b = Button.new()
		b.text = str(i)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.rect_min_size = Vector2(28, 0)
		b.connect("pressed", self, "_on_chalk_rb_canvas", [i])
		_glass_button(b)
		canvas_row.add_child(b)
		chalk_rb_canvas_buttons.append(b)
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_row.add_child(spacer)
	chalk_rb_check = Button.new()
	chalk_rb_check.text = "Check"
	chalk_rb_check.focus_mode = Control.FOCUS_NONE
	chalk_rb_check.connect("pressed", self, "_on_chalk_rb_go", [true])
	_glass_button(chalk_rb_check)
	canvas_row.add_child(chalk_rb_check)
	_add_tooltip(chalk_rb_check, "Check", "Tells you in chat how much would be put back. Changes nothing")
	chalk_rb_button = Button.new()
	chalk_rb_button.text = "Roll back"
	chalk_rb_button.focus_mode = Control.FOCUS_NONE
	chalk_rb_button.connect("pressed", self, "_on_chalk_rb_go", [false])
	_glass_button(chalk_rb_button)
	chalk_rb_button.add_stylebox_override("normal", _glass(Color(0.45, 0.08, 0.08, 0.45), Color(1.0, 0.5, 0.5, 0.55), 8, 0))
	canvas_row.add_child(chalk_rb_button)
	_add_tooltip(chalk_rb_button, "Roll back", "Puts back the chalk this player changed in this time. Chalk that somebody else drew over afterwards is kept. Click twice")


func _on_chalk_saves_toggle():
	chalk_saves_open = not chalk_saves_open
	chalk_list.visible = chalk_saves_open
	panel.rect_size = Vector2()
	_save_config()


func _on_chalk_changes_toggle():
	if chalk_changes_open:
		_close_chalk_changes()
		return
	chalk_changes_open = true
	chalk_changes = []
	chalk_changes_signature = ""
	chalk_changes_opened_at = OS.get_ticks_msec()
	chalk_armed.clear()
	panel.rect_size = Vector2()
	_say("!chalkchanges " + chalk_changes_window)
	_rebuild_chalk_changes()


func _close_chalk_changes():
	var was_open = chalk_changes_open
	chalk_changes_open = false
	chalk_changes = []
	chalk_changes_pick = ""
	chalk_changes_signature = ""
	for child in chalk_changes_rows.get_children():
		chalk_changes_rows.remove_child(child)
		child.queue_free()
	chalk_armed.clear()
	panel.rect_size = Vector2()
	if was_open and is_admin:
		_say("!chalkchanges off")


# "5m", "2h", "1d" or "all"; anything else is put back to the last good value
func _clean_time(text):
	var t = text.strip_edges().to_lower()
	if t == "all":
		return t
	if t.length() < 2:
		return ""
	var unit = t.substr(t.length() - 1, 1)
	var number = t.substr(0, t.length() - 1)
	if not (unit in ["m", "h", "d"]) or not number.is_valid_integer() or int(number) < 1 or number.length() > 6:
		return ""
	return str(int(number)) + unit


func _on_chalk_changes_time_entered(_text):
	var token = _clean_time(chalk_changes_window_field.text)
	if token == "":
		chalk_changes_window_field.text = chalk_changes_window
		return
	chalk_changes_window_field.text = token
	chalk_changes_window_field.release_focus()
	_on_chalk_changes_window(token)


func _on_chalk_changes_window(token):
	chalk_changes_window = token
	chalk_armed.clear()
	chalk_changes = []
	chalk_changes_signature = ""
	chalk_changes_opened_at = OS.get_ticks_msec()
	_say("!chalkchanges " + token)
	_rebuild_chalk_changes()


func _on_chalk_change_pick(id):
	chalk_changes_pick = "" if chalk_changes_pick == id else id
	chalk_armed.clear()
	chalk_changes_signature = "" # redraw the highlight
	_rebuild_chalk_changes()


func _on_chalk_rb_canvas(canvas):
	chalk_rb_canvas = canvas
	chalk_armed.clear()


# Check (only says in chat how much it would do) or Roll back (second click confirms)
func _on_chalk_rb_go(check):
	var entry = _picked_change()
	if entry == null or OS.get_ticks_msec() < chalk_ready_at:
		return
	if not check and not _arm("rollback:" + entry[0] + ":" + str(chalk_rb_canvas) + ":" + chalk_changes_window):
		return
	chalk_ready_at = OS.get_ticks_msec() + CHALK_DEBOUNCE_MS
	var command = "!chalkrollback " + ("server" if entry[0] == "0" else entry[0]) + " " + chalk_changes_window
	if chalk_rb_canvas >= 0:
		command += " " + str(chalk_rb_canvas)
	if check:
		command += " check"
	_say(command)


func _picked_change():
	for entry in chalk_changes:
		if entry[0] == chalk_changes_pick:
			return entry
	return null


func _window_name():
	if chalk_changes_window == "all":
		return "48 hours"
	var unit = {"m": "minute", "h": "hour", "d": "day"}[chalk_changes_window.substr(chalk_changes_window.length() - 1, 1)]
	var n = int(chalk_changes_window)
	return (unit if n == 1 else str(n) + " " + unit + "s")


func _ago_text(minutes):
	if minutes < 1:
		return "just now"
	if minutes < 60:
		return str(minutes) + "m ago"
	if minutes < 1440:
		return str(minutes / 60) + "h ago"
	return str(minutes / 1440) + "d ago"


func _rebuild_chalk_changes():
	if not chalk_changes_open:
		return
	var waiting = chalk_changes.empty() and OS.get_ticks_msec() - chalk_changes_opened_at < 4000
	var signature = str([chalk_changes, chalk_changes_pick, waiting])
	if signature == chalk_changes_signature:
		return
	chalk_changes_signature = signature

	for child in chalk_changes_rows.get_children():
		chalk_changes_rows.remove_child(child)
		child.queue_free()

	chalk_changes_note.visible = chalk_changes.empty()
	if chalk_changes.empty():
		chalk_changes_note.text = "Loading..." if waiting else "Nobody changed the chalk in this time"

	var font = _small_font()
	for entry in chalk_changes:
		var box = VBoxContainer.new()
		box.add_constant_override("separation", 0)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chalk_changes_rows.add_child(box)

		var who = Button.new()
		who.text = entry[1]
		who.clip_text = true
		who.align = Button.ALIGN_LEFT
		who.focus_mode = Control.FOCUS_NONE
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_glass_button(who)
		if entry[0] == chalk_changes_pick:
			who.add_stylebox_override("normal", _glass(Color(0.3, 1.0, 1.0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
		who.connect("pressed", self, "_on_chalk_change_pick", [entry[0]])
		box.add_child(who)
		_add_tooltip(who, entry[1], "Steam ID " + entry[0] if entry[0] != "0" else "Admin commands, loads and rollbacks")

		var detail = Label.new()
		var parts = []
		for i in range(CHALK_CANVASES):
			if int(entry[3][i]) > 0:
				parts.append("c" + str(i) + " " + str(entry[3][i]))
		var per_canvas = ""
		for part in parts:
			per_canvas += part + "  "
		detail.text = "   " + str(entry[2]) + " changes   " + per_canvas + " " + _ago_text(int(entry[4]))
		detail.add_color_override("font_color", Color(1, 1, 1, 0.65))
		if font != null:
			detail.add_font_override("font", font)
		box.add_child(detail)

	panel.rect_size = Vector2()


# keeps the list at a sensible height, the rest scrolls (less when the panel is near the bottom of the screen)
func _fit_changes():
	if chalk_changes_scroll == null or chalk_changes_rows == null:
		return
	var content = chalk_changes_rows.get_combined_minimum_size().y
	var room = CHANGES_MAX_HEIGHT
	if chalk_changes_scroll.is_inside_tree():
		room = min(room, get_viewport().get_visible_rect().size.y - chalk_changes_scroll.rect_global_position.y - 120)
	var height = floor(clamp(content, 0, max(60, room)))
	if chalk_changes_scroll.rect_min_size.y != height:
		chalk_changes_scroll.rect_min_size = Vector2(CHANGES_WIDTH, height)
		chalk_changes_scroll.rect_size = Vector2(CHANGES_WIDTH, height)
		panel.rect_size = Vector2()


func _refresh_chalk_changes(now):
	chalk_changes_button.visible = is_admin
	chalk_changes_button.text = ("-  " if chalk_changes_open else "+  ") + "Recent changes"
	var show = is_admin and chalk_changes_open
	if chalk_changes_box.visible != show:
		chalk_changes_box.visible = show
		panel.rect_size = Vector2()
	# the menu is wider while this is open, so the list and its buttons fit
	var width = CHANGES_WIDTH if show else 0
	if chalk_box.rect_min_size.x != width:
		chalk_box.rect_min_size = Vector2(width, 0)
		panel.rect_size = Vector2()
	if not show:
		return

	var entry = _picked_change()
	if entry != null and chalk_rb_canvas >= 0 and int(entry[3][chalk_rb_canvas]) == 0:
		chalk_rb_canvas = -1 # that player did not touch the canvas that was picked
	chalk_rb_all.pressed = chalk_rb_canvas == -1
	for i in range(CHALK_CANVASES):
		chalk_rb_canvas_buttons[i].pressed = chalk_rb_canvas == i
		chalk_rb_canvas_buttons[i].disabled = entry == null or int(entry[3][i]) == 0
	chalk_rb_all.disabled = entry == null

	if entry == null:
		chalk_rb_label.text = "Pick a player above"
	else:
		var count = int(entry[2]) if chalk_rb_canvas < 0 else int(entry[3][chalk_rb_canvas])
		var where = "all canvases" if chalk_rb_canvas < 0 else "canvas " + str(chalk_rb_canvas)
		chalk_rb_label.text = "Roll back " + entry[1] + ": " + str(count) + " changes on " + where + ", last " + _window_name()
	chalk_rb_check.disabled = entry == null or now < chalk_ready_at
	var key = "" if entry == null else "rollback:" + entry[0] + ":" + str(chalk_rb_canvas) + ":" + chalk_changes_window
	chalk_rb_button.text = "Sure?" if entry != null and _armed(key, now) else "Roll back"
	chalk_rb_button.disabled = entry == null or now < chalk_ready_at
	_fit_changes()


func _poll_chalk(net, lobby):
	var info = str(steam.getLobbyData(lobby, "wp_chalk")).split(",")
	chalk_on = info.size() >= 4
	if not chalk_on:
		chalk_open = false
		return
	chalk_save_all = info[0] == "1"
	chalk_load_all = info[1] == "1"
	chalk_max = int(info[2])
	chalk_cooldown = int(info[3])

	var me = str(net.STEAM_ID)
	chalk_names = Array(str(steam.getLobbyData(lobby, "wp_cs" + me)).split(",", false))
	chalk_offer = str(steam.getLobbyData(lobby, "wp_co" + me))
	if chalk_offer != chalk_offer_answered:
		chalk_offer_answered = ""

	if not chalk_names.has(chalk_share_for):
		chalk_share_for = ""
	_find_nearest_canvas()

	if chalk_all_open and not (is_admin and chalk_open):
		_close_chalk_all()
	if chalk_all_open:
		chalk_owners = []
		for entry in str(steam.getLobbyData(lobby, "wp_ca" + me)).split(";", false):
			var bits = entry.split("~")
			if bits.size() >= 3:
				chalk_owners.append([bits[0], bits[1], int(bits[2])])
		chalk_browse_names = []
		var browse = str(steam.getLobbyData(lobby, "wp_cb" + me)).split("~")
		if browse.size() >= 2 and browse[0] == chalk_browse_id:
			chalk_browse_names = Array(browse[1].split(",", false))

	if chalk_changes_open and not (is_admin and chalk_open):
		_close_chalk_changes()
	if chalk_changes_open:
		chalk_changes = []
		for entry in str(steam.getLobbyData(lobby, "wp_cx" + me)).split(";", false):
			var bits = entry.split("~")
			if bits.size() >= 5:
				var per = []
				for n in bits[3].split(",", false):
					per.append(int(n))
				while per.size() < CHALK_CANVASES:
					per.append(0)
				chalk_changes.append([bits[0], bits[1], int(bits[2]), per, int(bits[4])])
		if chalk_changes_pick != "" and _picked_change() == null and not chalk_changes.empty():
			chalk_changes_pick = ""

	if chalk_open:
		_rebuild_chalk(net, lobby)
		_rebuild_chalk_all()
		_rebuild_chalk_changes()


# every chalk canvas in the world, found once (and again after the map changes)
func _find_canvases():
	for node in canvas_nodes:
		if not is_instance_valid(node):
			canvas_nodes = []
			break
	if not canvas_nodes.empty():
		return
	var scene = get_tree().current_scene
	if scene == null:
		return
	var zones = scene.find_node("chalk_zones", true, false)
	if zones == null:
		return
	for child in zones.get_children():
		if child is Spatial and child.get("canvas_id") != null:
			canvas_nodes.append(child)


func _find_nearest_canvas():
	chalk_nearest = -1
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty():
		return
	_find_canvases()
	var me = players[0].global_transform.origin
	var best = INF
	for node in canvas_nodes:
		var there = node.global_transform.origin
		var d = Vector2(there.x - me.x, there.z - me.z).length()
		if d < best:
			best = d
			chalk_nearest = int(node.get("canvas_id"))
	if not chalk_picked and chalk_nearest >= 0:
		chalk_canvas = chalk_nearest


# the list of saves, only rebuilt when something in it changed
func _rebuild_chalk(net, lobby):
	var people = []
	if chalk_share_for != "":
		var host = str(steam.getLobbyOwner(lobby))
		for member in net.LOBBY_MEMBERS:
			var id = str(member.get("steam_id", ""))
			if id == "" or id == host or id == str(net.STEAM_ID):
				continue
			people.append([str(member.get("steam_name", id)), id])
		people.sort_custom(self, "_by_name")
	var signature = str([chalk_names, chalk_share_for, people, _may_load()])
	if signature == chalk_signature:
		return
	chalk_signature = signature

	for child in chalk_list.get_children():
		chalk_list.remove_child(child)
		child.queue_free()

	if chalk_names.empty():
		var none = Label.new()
		none.text = "No saves yet"
		none.add_color_override("font_color", Color(1, 1, 1, 0.55))
		chalk_list.add_child(none)

	for save in chalk_names:
		var row = HBoxContainer.new()
		row.add_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chalk_list.add_child(row)

		# clicking the name puts it in the name box, to save over it
		var name = Button.new()
		name.text = save
		name.flat = true
		name.clip_text = true
		name.align = Button.ALIGN_LEFT
		name.focus_mode = Control.FOCUS_NONE
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.rect_min_size = Vector2(110, 0)
		name.add_color_override("font_color", Color(1, 1, 1))
		name.add_color_override("font_color_hover", Color(0.55, 1.0, 1.0))
		name.connect("pressed", self, "_on_chalk_pick_name", [save])
		row.add_child(name)

		if _may_load():
			var load_btn = Button.new()
			load_btn.focus_mode = Control.FOCUS_NONE
			load_btn.rect_min_size = Vector2(52, 0)
			load_btn.set_meta("chalk_load", save)
			load_btn.set_meta("chalk_owner", "")
			load_btn.connect("pressed", self, "_on_chalk_load", [save, ""])
			_glass_button(load_btn)
			row.add_child(load_btn)

		var share = Button.new()
		share.text = "Share"
		share.focus_mode = Control.FOCUS_NONE
		share.connect("pressed", self, "_on_chalk_share", [save])
		_glass_button(share)
		if chalk_share_for == save:
			share.add_stylebox_override("normal", _glass(Color(0.3, 1.0, 1.0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
		row.add_child(share)

		var delete = Button.new()
		delete.focus_mode = Control.FOCUS_NONE
		delete.rect_min_size = Vector2(56, 0)
		delete.set_meta("chalk_delete", save)
		delete.set_meta("chalk_owner", "")
		delete.connect("pressed", self, "_on_chalk_delete", [save, ""])
		_glass_button(delete)
		delete.add_stylebox_override("normal", _glass(Color(0.45, 0.08, 0.08, 0.45), Color(1.0, 0.5, 0.5, 0.55), 8, 0))
		row.add_child(delete)

		# who to share it with
		if chalk_share_for == save:
			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_constant_override("hseparation", 4)
			grid.add_constant_override("vseparation", 3)
			grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chalk_list.add_child(grid)
			if people.empty():
				var nobody = Label.new()
				nobody.text = "Nobody else is here"
				nobody.add_color_override("font_color", Color(1, 1, 1, 0.55))
				grid.add_child(nobody)
			for person in people:
				var give = Button.new()
				give.text = person[0]
				give.clip_text = true
				give.rect_min_size = Vector2(110, 0)
				give.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				give.focus_mode = Control.FOCUS_NONE
				give.connect("pressed", self, "_on_chalk_share_to", [save, person[1]])
				_glass_button(give)
				grid.add_child(give)

	panel.rect_size = Vector2()


func _may_save():
	return chalk_save_all or is_admin


func _may_load():
	return chalk_load_all or is_admin


func _armed(key, now):
	return chalk_armed.get(key, 0) > now


# a click that needs a second one within a few seconds; true when this was the second one
func _arm(key):
	var now = OS.get_ticks_msec()
	if _armed(key, now):
		chalk_armed.erase(key)
		return true
	chalk_armed.clear()
	chalk_armed[key] = now + ARM_MS
	return false


func _refresh_chalk(now):
	chalk_button.visible = chalk_on
	var show = chalk_on and chalk_open
	if chalk_box.visible != show:
		chalk_box.visible = show
		if not show and chalk_name_field.has_focus():
			chalk_name_field.release_focus()
		panel.rect_size = Vector2()
	chalk_button.add_color_override("font_color", Color(0.55, 1.0, 1.0) if chalk_open else Color(1, 1, 1))
	if not show:
		return

	for i in range(chalk_canvas_buttons.size()):
		chalk_canvas_buttons[i].pressed = i == chalk_canvas
	chalk_near_label.text = "nearest" if chalk_canvas >= 0 and chalk_canvas == chalk_nearest else ""
	chalk_clear_button.visible = is_admin
	chalk_clear_button.disabled = chalk_canvas < 0 or now < chalk_ready_at
	chalk_clear_button.text = "Sure?" if _armed("clear:" + str(chalk_canvas), now) else "Clear"

	var typed = chalk_name_field.text
	var exists = chalk_names.has(typed)
	chalk_save_row.visible = _may_save()
	if _armed("save", now):
		chalk_save_button.text = "Sure?"
	else:
		chalk_save_button.text = "Replace" if exists else "Save"
	chalk_save_button.disabled = typed == "" or chalk_canvas < 0 or now < chalk_ready_at \
		or (not exists and chalk_names.size() >= chalk_max)

	var offer = chalk_offer.split("~")
	chalk_offer_row.visible = offer.size() >= 2 and chalk_offer != chalk_offer_answered
	if chalk_offer_row.visible:
		chalk_offer_label.text = offer[0] + " shares \"" + offer[1] + "\""

	chalk_saves_button.text = ("-  " if chalk_saves_open else "+  ") + "My saves  (" + str(chalk_names.size()) + " of " + str(chalk_max) + ")"
	chalk_list.visible = chalk_saves_open

	chalk_all_button.visible = is_admin
	chalk_all_button.text = ("-  " if chalk_all_open else "+  ") + "All players"
	chalk_all_list.visible = is_admin and chalk_all_open
	_refresh_chalk_changes(now)

	var wait = int(ceil((chalk_load_ready_at - now) / 1000.0))
	for row in chalk_list.get_children() + chalk_all_list.get_children():
		for b in row.get_children():
			if b.has_meta("chalk_load"):
				var save = b.get_meta("chalk_load")
				if _armed("load:" + b.get_meta("chalk_owner") + ":" + save, now):
					b.text = "Sure?"
				elif wait > 0:
					b.text = str(wait) + "s"
				else:
					b.text = "Load"
				b.disabled = chalk_canvas < 0 or now < chalk_load_ready_at or now < chalk_ready_at
			elif b.has_meta("chalk_delete"):
				b.text = "Sure?" if _armed("delete:" + b.get_meta("chalk_owner") + ":" + b.get_meta("chalk_delete"), now) else "Delete"
				b.disabled = now < chalk_ready_at


func _on_chalk_toggle():
	chalk_open = not chalk_open
	if not chalk_open and chalk_all_open:
		_close_chalk_all()
	if not chalk_open and chalk_changes_open:
		_close_chalk_changes()
	chalk_signature = ""
	chalk_share_for = ""
	chalk_armed.clear()
	chalk_picked = false # opening again follows the nearest canvas
	if chalk_open:
		var net = get_node_or_null("/root/Network")
		if net != null and steam != null:
			_poll_chalk(net, net.STEAM_LOBBY_ID)


func _on_chalk_canvas(i):
	chalk_canvas = i
	chalk_picked = true
	chalk_armed.clear()


# names become file names on the server: letters, numbers, - and _ only
func _on_chalk_name_changed(text):
	var clean = ""
	for c in text.to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "-" or c == "_":
			if clean == "" and (c == "-" or c == "_"):
				continue
			clean += c
	if clean != text:
		var caret = chalk_name_field.caret_position
		chalk_name_field.text = clean
		chalk_name_field.caret_position = min(caret, clean.length())
	chalk_armed.erase("save")


func _on_chalk_name_entered(_text):
	_on_chalk_save()
	chalk_name_field.release_focus()


func _on_chalk_pick_name(save):
	chalk_name_field.text = save
	chalk_armed.clear()


func _on_chalk_save():
	var name = chalk_name_field.text
	if name == "" or chalk_canvas < 0 or OS.get_ticks_msec() < chalk_ready_at:
		return
	# saving over one of your saves needs a second click
	if chalk_names.has(name) and not _arm("save"):
		return
	chalk_armed.clear()
	chalk_ready_at = OS.get_ticks_msec() + CHALK_DEBOUNCE_MS
	_say("!chalksave " + name + " " + str(chalk_canvas))


# loading wipes what is drawn on that canvas now, so it needs a second click
# owner is a Steam ID for an admin loading somebody else's save, empty for your own
func _on_chalk_load(save, owner):
	if chalk_canvas < 0 or not _arm("load:" + owner + ":" + save):
		return
	var now = OS.get_ticks_msec()
	chalk_ready_at = now + CHALK_DEBOUNCE_MS
	chalk_load_ready_at = now + (CHALK_DEBOUNCE_MS if is_admin else max(chalk_cooldown * 1000, CHALK_DEBOUNCE_MS))
	_say("!chalkload " + save + " " + str(chalk_canvas) + ("" if owner == "" else " " + owner))


# wipes the picked canvas for everybody, so it needs a second click
func _on_chalk_clear():
	if chalk_canvas < 0 or not _arm("clear:" + str(chalk_canvas)):
		return
	chalk_ready_at = OS.get_ticks_msec() + CHALK_DEBOUNCE_MS
	_say("!clearchalk " + str(chalk_canvas))


func _on_chalk_delete(save, owner):
	if not _arm("delete:" + owner + ":" + save):
		return
	chalk_ready_at = OS.get_ticks_msec() + CHALK_DEBOUNCE_MS
	_say("!chalkdelete " + save + ("" if owner == "" else " " + owner))


func _on_chalk_share(save):
	chalk_armed.clear()
	chalk_share_for = "" if chalk_share_for == save else save
	chalk_signature = ""
	var net = get_node_or_null("/root/Network")
	if net != null and steam != null:
		_rebuild_chalk(net, net.STEAM_LOBBY_ID)


func _on_chalk_share_to(save, id):
	chalk_share_for = ""
	chalk_signature = ""
	_say("!chalkshare " + save + " " + str(id))
	var net = get_node_or_null("/root/Network")
	if net != null and steam != null:
		_rebuild_chalk(net, net.STEAM_LOBBY_ID)


func _on_chalk_all_toggle():
	if chalk_all_open:
		_close_chalk_all()
	else:
		chalk_all_open = true
		chalk_all_signature = ""
		chalk_all_opened_at = OS.get_ticks_msec()
		_say("!chalkowners")


func _close_chalk_all():
	chalk_all_open = false
	chalk_browse_id = ""
	chalk_owners = []
	chalk_browse_names = []
	chalk_all_signature = ""
	for child in chalk_all_list.get_children():
		chalk_all_list.remove_child(child)
		child.queue_free()
	panel.rect_size = Vector2()
	if is_admin:
		_say("!chalkowners off")


func _on_chalk_owner(id):
	chalk_armed.clear()
	if chalk_browse_id == id:
		chalk_browse_id = ""
		_say("!chalkbrowse")
	else:
		chalk_browse_id = id
		_say("!chalkbrowse " + id)
	chalk_browse_names = []
	_rebuild_chalk_all()


func _rebuild_chalk_all():
	if not chalk_all_open:
		return
	var waiting = chalk_owners.empty() and OS.get_ticks_msec() - chalk_all_opened_at < 4000
	var signature = str([chalk_owners, chalk_browse_id, chalk_browse_names, _may_load(), waiting])
	if signature == chalk_all_signature:
		return
	chalk_all_signature = signature

	for child in chalk_all_list.get_children():
		chalk_all_list.remove_child(child)
		child.queue_free()

	if chalk_owners.empty():
		var none = Label.new()
		none.text = "Loading..." if waiting else "Nobody has saves yet"
		none.add_color_override("font_color", Color(1, 1, 1, 0.55))
		chalk_all_list.add_child(none)

	for entry in chalk_owners:
		var row = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chalk_all_list.add_child(row)
		var open = entry[0] == chalk_browse_id
		var who = Button.new()
		who.text = ("-  " if open else "+  ") + entry[1] + "  (" + str(entry[2]) + ")"
		who.flat = true
		who.clip_text = true
		who.align = Button.ALIGN_LEFT
		who.focus_mode = Control.FOCUS_NONE
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.rect_min_size = Vector2(200, 0)
		who.add_color_override("font_color", Color(0.55, 1.0, 1.0) if open else Color(0.75, 0.95, 1.0))
		who.add_color_override("font_color_hover", Color(1, 1, 1))
		who.connect("pressed", self, "_on_chalk_owner", [entry[0]])
		row.add_child(who)
		if not open:
			continue

		if chalk_browse_names.empty():
			var wait = Label.new()
			wait.text = "      ..."
			wait.add_color_override("font_color", Color(1, 1, 1, 0.55))
			chalk_all_list.add_child(wait)
		for save in chalk_browse_names:
			var line = HBoxContainer.new()
			line.add_constant_override("separation", 6)
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chalk_all_list.add_child(line)
			var name = Label.new()
			name.text = "      " + save
			name.clip_text = true
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name.rect_min_size = Vector2(110, 0)
			name.add_color_override("font_color", Color(1, 1, 1))
			line.add_child(name)
			var load_btn = Button.new()
			load_btn.focus_mode = Control.FOCUS_NONE
			load_btn.rect_min_size = Vector2(52, 0)
			load_btn.set_meta("chalk_load", save)
			load_btn.set_meta("chalk_owner", entry[0])
			load_btn.connect("pressed", self, "_on_chalk_load", [save, entry[0]])
			_glass_button(load_btn)
			line.add_child(load_btn)
			var delete = Button.new()
			delete.focus_mode = Control.FOCUS_NONE
			delete.rect_min_size = Vector2(56, 0)
			delete.set_meta("chalk_delete", save)
			delete.set_meta("chalk_owner", entry[0])
			delete.connect("pressed", self, "_on_chalk_delete", [save, entry[0]])
			_glass_button(delete)
			delete.add_stylebox_override("normal", _glass(Color(0.45, 0.08, 0.08, 0.45), Color(1.0, 0.5, 0.5, 0.55), 8, 0))
			line.add_child(delete)

	panel.rect_size = Vector2()


func _on_chalk_offer(take):
	chalk_offer_answered = chalk_offer # hidden until the server says something new
	_say("!chalkaccept" if take else "!chalkdecline")


# --- the help button ---
# Cove servers answer !help with "Commands:" and one "command - description" line per command the player can use
# (only those: admin commands only for admins). The answer comes as one or more chat messages from the server, which
# are taken out of the chat and shown in the list instead.

func _on_help_toggle():
	help_open = not help_open
	help_signature = ""
	help_arg_for = ""
	help_armed.clear()
	if not help_open and help_arg_field != null and is_instance_valid(help_arg_field) and help_arg_field.has_focus():
		help_arg_field.release_focus()
	if help_open:
		help_commands = []
		help_text = ""
		help_capturing = false
		help_wait_until = OS.get_ticks_msec() + 5000
		_say("!help")
		_rebuild_help()


# called for every new chat line while an answer is expected; true when the line was taken out of the chat
func _capture_help(lines):
	if lines.empty():
		return false
	var last = str(lines[lines.size() - 1])
	if last == help_last_seen:
		return false # nothing new in the global chat (it was a local message)
	var now = OS.get_ticks_msec()
	if now > help_wait_until:
		return false
	if last.find("[color=") != -1:
		return false # a player's message: those always carry their coloured name
	var body = last.substr(1) if last.begins_with("\n") else last
	if not help_capturing:
		if not body.strip_edges().begins_with("Commands:"):
			return false
		help_capturing = true
		help_text = body
	else:
		help_text += body # the server cuts long messages into pieces, they join back up exactly
	help_wait_until = now + 1500 # a little longer for the next piece
	lines.remove(lines.size() - 1)
	help_commands = _parse_help(help_text)
	help_commands.sort_custom(self, "_by_command")
	return true


func _parse_help(text):
	var list = []
	for line in text.split("\n", false):
		line = line.strip_edges()
		if line.begins_with("Commands:"):
			continue
		var cut = line.find(" - ")
		if cut > 0:
			list.append([line.left(cut).strip_edges(), line.substr(cut + 3).strip_edges()])
		elif line != "" and not list.empty() and help_capturing:
			# a piece boundary can fall anywhere, a line without " - " belongs to the one before
			list[list.size() - 1][1] += " " + line
	return list


func _rebuild_help():
	var waiting = help_commands.empty() and OS.get_ticks_msec() < help_wait_until
	var signature = str([help_commands, waiting])
	if signature == help_signature:
		return
	help_signature = signature
	# opening a command's box rebuilds the rows, stay where the list was scrolled to
	var commands_now = str(help_commands)
	var keep = help_scroll.scroll_vertical if commands_now == help_rows_for else 0
	help_rows_for = commands_now
	help_arg_field = null
	for child in help_list.get_children():
		help_list.remove_child(child)
		child.queue_free()
	help_note.visible = help_commands.empty()
	help_note.text = "Asking the server..." if waiting else "The server did not answer !help"
	help_scroll.visible = not help_commands.empty()
	_add_command_rows(help_commands)
	_fit_help()
	help_scroll.scroll_vertical = keep
	help_scroll.call_deferred("set", "scroll_vertical", keep) # again once the new rows have their size


# as tall as the list, but never more than HELP_MAX_HEIGHT or past the bottom of the screen
# The panel grows with whatever is open (chalk menu, admin lists, colors...). When it would reach the bottom of the
# screen the contents get a scrollbar instead: the scroll box is as tall as the contents, but at most as tall as the
# room between the top of the panel and the bottom of the screen.
func _fit_panel():
	if panel_scroll == null or not panel.visible or not panel.is_inside_tree():
		return
	var content = panel_column.get_combined_minimum_size().y
	# the margins of the panel around the scroll box, the border, and a little air at the bottom of the screen
	var room = get_viewport().get_visible_rect().size.y - panel.rect_position.y - 12 - 10
	var height = ceil(clamp(content, 0, max(120, room)))
	if abs(panel_scroll.rect_min_size.y - height) >= 1:
		panel_scroll.rect_min_size = Vector2(0, height)
		panel.rect_size = Vector2() # shrink or grow to fit
	if content <= height:
		panel_scroll.scroll_vertical = 0
	if panel.rect_size.x > panel.get_combined_minimum_size().x + 1:
		panel.rect_size = Vector2() # no wider than its rows (the title and the coins change, and so does the font when joining)


func _fit_help():
	var content = help_list.get_combined_minimum_size().y
	var room = HELP_MAX_HEIGHT
	if help_box.is_inside_tree() and help_box.visible:
		room = min(room, get_viewport().get_visible_rect().size.y - help_box.rect_global_position.y - 16)
	var height = floor(clamp(content, 0, max(60, room)))
	if help_scroll.rect_min_size.y != height:
		help_scroll.rect_min_size = Vector2(HELP_WIDTH, height)
		help_scroll.rect_size = Vector2(HELP_WIDTH, height)
		panel.rect_size = Vector2()


# the game's font, smaller, for the list
func _small_font():
	if small_font != null:
		return small_font
	var base = help_list.get_font("font", "Label")
	if base is DynamicFont:
		small_font = base.duplicate()
		small_font.size = int(max(10, round(base.size * 0.72)))
		small_font.outline_size = int(round(base.outline_size * 0.72))
	return small_font


func _by_command(a, b):
	return a[0].to_lower() < b[0].to_lower()


# [hint, required] for a command that takes more after it, or null
func _command_args(command, description):
	if ARG_HINTS.has(command):
		return ARG_HINTS[command]
	var at = description.find("Usage:")
	if at >= 0:
		var usage = description.substr(at + 6).strip_edges()
		if usage.begins_with("!" + command):
			usage = usage.substr(command.length() + 1).strip_edges()
		if usage != "":
			return [usage, usage.find("<") != -1]
	return null


func _add_command_rows(list):
	var font = _small_font()
	for entry in list:
		if HIDDEN_COMMANDS.has(entry[0]):
			continue
		var args = _command_args(entry[0], entry[1])
		var row = HBoxContainer.new()
		row.add_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		help_list.add_child(row)
		var button = Button.new()
		button.text = "!" + entry[0]
		button.focus_mode = Control.FOCUS_NONE
		button.rect_min_size = Vector2(104, 0)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.clip_text = true
		button.set_meta("help_cmd", entry[0])
		button.connect("pressed", self, "_on_help_command", [entry[0], args != null])
		_glass_button(button)
		if args != null and help_arg_for == entry[0]:
			button.add_stylebox_override("normal", _glass(Color(0.3, 1.0, 1.0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
		if CONFIRM_COMMANDS.has(entry[0]):
			button.add_stylebox_override("normal", _glass(Color(0.45, 0.08, 0.08, 0.45), Color(1.0, 0.5, 0.5, 0.55), 8, 0))
		if font != null:
			button.add_font_override("font", font)
		_add_tooltip(button, "!" + entry[0], "Click to fill in what it needs" if args != null else "Click to send it to the server")
		row.add_child(button)
		var about = Label.new()
		about.text = entry[1]
		about.autowrap = true
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		about.rect_min_size = Vector2(HELP_WIDTH - 104 - 6 - 14, 0) # room for the scrollbar
		about.add_color_override("font_color", Color(1, 1, 1, 0.8))
		if font != null:
			about.add_font_override("font", font)
		row.add_child(about)

		# the box for what comes after the command
		if args != null and help_arg_for == entry[0]:
			var arg_row = HBoxContainer.new()
			arg_row.add_constant_override("separation", 6)
			arg_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			help_list.add_child(arg_row)
			var field = LineEdit.new()
			field.placeholder_text = args[0]
			field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			field.caret_blink = true
			field.add_stylebox_override("normal", _glass(Color(0, 0, 0, 0.30), Color(0.55, 1.0, 1.0, 0.35), 8, 0))
			field.add_stylebox_override("focus", _glass(Color(0, 0, 0, 0.40), Color(0.8, 1.0, 1.0, 0.9), 8, 0))
			field.add_color_override("font_color", Color(1, 1, 1))
			if font != null:
				field.add_font_override("font", font)
			field.connect("focus_entered", self, "_on_bet_focus")
			field.connect("focus_exited", self, "_on_bet_unfocus")
			field.connect("text_entered", self, "_on_help_arg_entered", [entry[0], args[1]])
			arg_row.add_child(field)
			help_arg_field = field
			field.call_deferred("grab_focus")
			var send = Button.new()
			send.text = "Send"
			send.focus_mode = Control.FOCUS_NONE
			send.set_meta("help_send", entry[0])
			send.connect("pressed", self, "_on_help_arg_send", [entry[0], args[1]])
			_glass_button(send)
			if font != null:
				send.add_font_override("font", font)
			arg_row.add_child(send)


# shown on the buttons while the list is open: "Sure?" waiting for the second click, "Sent" for a moment after
func _refresh_help_buttons(now):
	for row in help_list.get_children():
		for b in row.get_children():
			if b.has_meta("help_cmd"):
				var command = b.get_meta("help_cmd")
				if help_armed.get(command, 0) > now and help_arg_for != command:
					b.text = "Sure?"
				elif help_sent.get(command, 0) > now:
					b.text = "Sent"
				else:
					b.text = "!" + command
			elif b.has_meta("help_send"):
				b.text = "Sure?" if help_armed.get(b.get_meta("help_send"), 0) > now else "Send"
				b.disabled = now < help_ready_at


func _on_help_command(command, takes_args):
	if takes_args:
		# open (or close) its box, the command is sent from there
		help_arg_for = "" if help_arg_for == command else command
		help_armed.clear()
		help_signature = ""
		_rebuild_help()
		return
	if not _help_confirmed(command):
		return
	_help_send("!" + command, command)


func _on_help_arg_entered(_text, command, required):
	_on_help_arg_send(command, required)


func _on_help_arg_send(command, required):
	if help_arg_field == null or not is_instance_valid(help_arg_field):
		return
	var extra = help_arg_field.text.strip_edges()
	if extra == "" and required:
		help_arg_field.grab_focus()
		return
	if not _help_confirmed(command):
		return
	_help_send("!" + command + ("" if extra == "" else " " + extra), command)
	help_arg_field.text = ""
	help_arg_field.release_focus()
	help_arg_for = ""
	help_signature = ""
	_rebuild_help()


# true when the command can go now; the ones in CONFIRM_COMMANDS need a second click within 3 seconds
func _help_confirmed(command):
	if not CONFIRM_COMMANDS.has(command):
		return true
	var now = OS.get_ticks_msec()
	if help_armed.get(command, 0) > now:
		help_armed.erase(command)
		return true
	help_armed.clear()
	help_armed[command] = now + ARM_MS
	return false


func _help_send(text, command):
	var now = OS.get_ticks_msec()
	if now < help_ready_at:
		return
	help_ready_at = now + HELP_DEBOUNCE_MS
	help_sent[command] = now + 1500
	_say(text)


# --- typed commands and moving the panel ---

# typed commands: when Enter is pressed with a ! message in the chat box, take it before the game
# sends it, send it to the server only and empty the box so the game has nothing left to say
func _input(event):
	if dragging:
		_drag(event)
		return

	# Escape or a click somewhere else lets go of the bet box (or the chalk name box)
	var field = _typing_field()
	if field != null:
		if event is InputEventKey and event.pressed and event.scancode == KEY_ESCAPE:
			field.release_focus()
			get_tree().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed:
			if not field.get_global_rect().has_point(event.position):
				field.release_focus()
		return

	if not active or not event.is_action_pressed("chat_enter"):
		return
	var hud = _get_hud()
	if hud == null or hud.get("using_chat") != true:
		return
	var box = hud.get("chat")
	if box == null:
		return
	var typed = str(box.text).strip_edges()
	if typed.begins_with("!"):
		if _send_hidden(typed):
			box.text = ""


func _on_grip_input(event):
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT:
		if event.pressed:
			dragging = true
			drag_moved = false
			drag_start = panel.get_global_mouse_position()
			var target = compact_button if collapsed else panel
			drag_offset = target.rect_position - drag_start
		elif dragging:
			_end_drag()


func _drag(event):
	if event is InputEventMouseMotion:
		var mouse = panel.get_global_mouse_position()
		if not drag_moved and mouse.distance_to(drag_start) < DRAG_CLICK_PIXELS:
			return # still a click
		drag_moved = true
		var target = compact_button if collapsed else panel
		var pos = mouse + drag_offset
		var area = get_viewport().get_visible_rect().size
		pos.x = clamp(pos.x, 0, max(0, area.x - target.rect_size.x))
		pos.y = clamp(pos.y, 0, max(0, area.y - target.rect_size.y))
		pos = pos.floor() # whole pixels, or thin borders blur
		panel.rect_position = pos
		compact_button.rect_position = pos
	elif event is InputEventMouseButton and event.button_index == BUTTON_LEFT and not event.pressed:
		_end_drag()


# letting go: after a drag the spot is saved, without one it was a click, which folds or opens the panel
func _end_drag():
	dragging = false
	if drag_moved:
		_save_config()
	else:
		_set_collapsed(not collapsed)


func _set_collapsed(value):
	collapsed = value
	var field = _typing_field()
	if field != null:
		field.release_focus()
	shop_open = false
	if collapsed:
		compact_button.rect_position = panel.rect_position
	else:
		# the panel opens where the button is, and is moved back on screen if it would stick out
		var area = get_viewport().get_visible_rect().size
		var size = panel.get_combined_minimum_size()
		var pos = compact_button.rect_position
		pos.x = clamp(pos.x, 0, max(0, area.x - size.x))
		pos.y = clamp(pos.y, 0, max(0, area.y - size.y))
		panel.rect_position = pos
		compact_button.rect_position = pos
		panel.rect_size = Vector2()
	_save_config()


# --- the server message colour ---
# The server gives its messages a colour (sky blue unless the owner changed it). This slider picks another hue for
# your own chat, with the same softness as the server's colour; Reset goes back. Only new messages change.

func _wrap_color():
	return chat_custom if chat_custom != "" else chat_color


# softness (saturation and brightness) of the server's colour, so the slider only moves the hue
func _color_sv():
	var base = Color(chat_color if chat_color != "" else DEFAULT_CHAT_COLOR)
	return [base.s, base.v]


func _rainbow(sat, val):
	var gradient = Gradient.new()
	var colors = PoolColorArray()
	var offsets = PoolRealArray()
	var span = COLOR_BLACK_START - COLOR_WHITE_END
	colors.append(Color(1, 1, 1))
	offsets.append(0.0)
	colors.append(Color(1, 1, 1))
	offsets.append(COLOR_WHITE_END - 0.002)
	for k in range(7):
		colors.append(Color.from_hsv(k / 6.0, sat, val))
		offsets.append(COLOR_WHITE_END + span * k / 6.0)
	colors.append(Color(0, 0, 0))
	offsets.append(COLOR_BLACK_START + 0.002)
	colors.append(Color(0, 0, 0))
	offsets.append(1.0)
	gradient.offsets = offsets
	gradient.colors = colors
	var tex = GradientTexture.new()
	tex.gradient = gradient
	tex.width = 256
	return tex


# the slider position -> the colour (hex): white at the left end, the hues in the middle, black at the right end
func _color_for_slider(value):
	if value < COLOR_WHITE_END:
		return "FFFFFF"
	if value > COLOR_BLACK_START:
		return "000000"
	var sv = _color_sv()
	var hue = (value - COLOR_WHITE_END) / (COLOR_BLACK_START - COLOR_WHITE_END)
	return Color.from_hsv(hue, sv[0], sv[1]).to_html(false).to_upper()


# and back: where the handle sits for a colour
func _slider_for_color(hex):
	if hex.to_upper() == "FFFFFF":
		return COLOR_WHITE_END / 2.0
	if hex.to_upper() == "000000":
		return (COLOR_BLACK_START + 1.0) / 2.0
	return COLOR_WHITE_END + Color(hex).h * (COLOR_BLACK_START - COLOR_WHITE_END)


# a thin handle that shows against any colour
func _knob(bright):
	var img = Image.new()
	img.create(6, 10, false, Image.FORMAT_RGBA8)
	img.lock()
	for x in range(6):
		for y in range(10):
			var edge = x == 0 or x == 5 or y == 0 or y == 9
			var c = Color(0.1, 0.1, 0.15, 0.9) if edge else (Color(1, 1, 1, 1) if bright else Color(0.92, 0.97, 1.0, 0.95))
			img.set_pixel(x, y, c)
	img.unlock()
	var tex = ImageTexture.new()
	tex.create_from_image(img, 0)
	return tex


func _update_rainbow():
	var sv = _color_sv()
	color_rainbow.texture = _rainbow(sv[0], sv[1])
	_sync_color_slider()
	color_button.update()


# the handle shows the hue of the colour in use, without counting as a change
func _sync_color_slider():
	var shown = _wrap_color() if _wrap_color() != "" else DEFAULT_CHAT_COLOR
	color_slider.set_block_signals(true)
	color_slider.value = _slider_for_color(shown)
	color_slider.set_block_signals(false)


func _on_color_toggle():
	color_open = not color_open
	if color_open:
		_sync_color_slider()
		var font = _small_font()
		if font != null:
			color_reset.add_font_override("font", font)
	color_button.update()


func _on_color_slider(value):
	chat_custom = _color_for_slider(value)
	color_button.update()


func _on_color_drag_ended(_changed):
	_save_config()


func _on_color_reset():
	chat_custom = ""
	_sync_color_slider()
	color_button.update()
	_save_config()


# --- the small menu with the icon buttons ---

func _on_tray_toggle():
	tray_open = not tray_open
	_place_tray()
	_save_config()


# beside the panel, level with its < button: on the left, or on the right when the panel is too close to the left edge
func _tray_on_left():
	return panel.rect_position.x >= tray.get_combined_minimum_size().x + 4


func _place_tray():
	tray.visible = tray_open and panel.visible
	tray_button.update()
	if not tray.visible:
		return
	tray.rect_size = Vector2() # as small as the buttons that are there
	var x = panel.rect_position.x + panel.rect_size.x + 4
	if _tray_on_left():
		x = panel.rect_position.x - tray.rect_size.x - 4
	var y = tray_button.rect_global_position.y + (tray_button.rect_size.y - tray.rect_size.y) / 2.0
	var screen = get_viewport().get_visible_rect().size
	tray.rect_position = Vector2(x, clamp(y, 0, max(0, screen.y - tray.rect_size.y))).floor()


# points to where the menu comes out, and back at the panel while it is open
func _draw_tray_arrow():
	var b = tray_button
	var o = b.rect_size / 2.0
	var d = -1.0 if _tray_on_left() != tray_open else 1.0
	var c = Color(0.55, 1.0, 1.0) if tray_open else Color(1, 1, 1, 0.95)
	b.draw_polyline(PoolVector2Array([o + Vector2(-2.5 * d, -5), o + Vector2(2.5 * d, 0), o + Vector2(-2.5 * d, 5)]), c, 1.8, true)


# a little firecracker: a red tube with a paper band, a curly fuse and a spark
func _draw_firecracker():
	var b = show_button
	var open = show_manager != null and show_manager.is_open
	var edge = Color(0.55, 1.0, 1.0) if open else Color(1, 1, 1, 0.95)
	var mid = (b.rect_size / 2.0).floor()
	b.draw_set_transform(mid + Vector2(-2.5, 3.0), 0.42, Vector2.ONE)
	var tube = Rect2(-3.2, -5.5, 6.4, 11.5)
	b.draw_rect(tube, Color(0.95, 0.25, 0.25))
	b.draw_rect(Rect2(-3.2, -1.2, 6.4, 3.0), Color(1.0, 0.82, 0.35))
	b.draw_polyline(PoolVector2Array([tube.position, Vector2(3.2, -5.5), tube.end, Vector2(-3.2, 6.0), tube.position]), edge, 1.1, true)
	b.draw_set_transform(mid, 0.0, Vector2.ONE)
	# the fuse from the top of the tube, and a four-pointed spark at its end
	b.draw_polyline(PoolVector2Array([Vector2(-0.3, -2), Vector2(0.4, -4.5), Vector2(2.0, -6.0), Vector2(3.8, -6.2)]), edge, 1.2, true)
	var tip = Vector2(6.5, -6.5)
	var spark = Color(1.0, 0.9, 0.35)
	b.draw_line(tip + Vector2(-3.5, 0), tip + Vector2(3.5, 0), spark, 1.0)
	b.draw_line(tip + Vector2(0, -3.5), tip + Vector2(0, 3.5), spark, 1.0)
	b.draw_rect(Rect2(tip - Vector2(1.5, 1.5), Vector2(3, 3)), spark)


func _on_show_button():
	if show_manager != null:
		show_manager.toggle()


func _on_weather_toggle():
	if map_themes == null:
		return
	map_themes.set_local_off(not map_themes.local_off)
	_update_weather_button()
	_save_config()


func _update_weather_button():
	var off = map_themes != null and map_themes.local_off
	if weather_tip != null:
		weather_tip.header = "[color=#6a4420]" + ("Turn on weather/theme." if off else "Turn off weather/theme.") + "[/color]"
		weather_tip.body = "Hides the snow, falling snow and decorations for you only, which helps if your game runs slowly. Everyone else still sees them."
	elif weather_button != null:
		weather_button.hint_tooltip = "Turn on weather/theme." if off else "Turn off weather/theme."
	if weather_button != null:
		weather_button.update()


# a little cloud; crossed out and dimmed while the weather/theme is off for this player
func _draw_cloud():
	var b = weather_button
	var off = map_themes != null and map_themes.local_off
	var o = b.rect_size / 2.0 + Vector2(0, 1)
	var fill = Color(0.85, 1.0, 1.0, 0.35 if off else 0.95)
	var edge = Color(0.55, 1.0, 1.0, 0.5 if off else 1.0)
	# three puffs on a flat base
	var puffs = [[Vector2(-4.5, 1.0), 3.6], [Vector2(0.5, -1.8), 4.6], [Vector2(5.0, 1.2), 3.3]]
	for puff in puffs:
		b.draw_circle(o + puff[0], puff[1] + 0.8, edge)
	b.draw_rect(Rect2(o + Vector2(-8.3, 0.8), Vector2(16.6, 4.6)), edge)
	for puff in puffs:
		b.draw_circle(o + puff[0], puff[1], fill)
	b.draw_rect(Rect2(o + Vector2(-7.5, 1.2), Vector2(15.0, 3.4)), fill)
	if off:
		b.draw_line(o + Vector2(-8, 6), o + Vector2(8, -7), Color(1.0, 0.45, 0.45, 0.95), 1.6, true)


# a round swatch of the colour in use
func _draw_color_swatch():
	var b = color_button
	var shown = _wrap_color() if _wrap_color() != "" else DEFAULT_CHAT_COLOR
	var o = b.rect_size / 2.0
	b.draw_circle(o, 6.5, Color(shown))
	b.draw_arc(o, 6.5, 0.0, TAU, 24, Color(0.55, 1.0, 1.0, 1.0) if color_open else Color(1, 1, 1, 0.9), 1.3, true)


# the wolf face on the folded panel, drawn so it does not depend on any font or image
func _draw_wolf():
	var b = compact_button
	# drawn around (0, 0) and scaled to fit the 34x34 button (the size of the Plushie mod's folded button)
	b.draw_set_transform(b.rect_size / 2.0 + Vector2(0, 0.5), 0.0, Vector2(1.1, 1.1))
	var o = Vector2.ZERO
	var c = Color(0.85, 1.0, 1.0, 0.95)
	# head: tall ears, fur points on the cheeks, a long muzzle
	var head = PoolVector2Array([
		o + Vector2(-10, -13), o + Vector2(-4, -7), o + Vector2(4, -7), o + Vector2(10, -13),
		o + Vector2(11, -3), o + Vector2(13, 1), o + Vector2(9, 3), o + Vector2(10, 7),
		o + Vector2(4, 8), o + Vector2(2, 12), o + Vector2(-2, 12), o + Vector2(-4, 8),
		o + Vector2(-10, 7), o + Vector2(-9, 3), o + Vector2(-13, 1), o + Vector2(-11, -3)])
	b.draw_colored_polygon(head, Color(0.3, 1.0, 1.0, 0.22))
	var outline = PoolVector2Array(head)
	outline.append(head[0])
	b.draw_polyline(outline, c, 1.4, true)
	# inner ears
	b.draw_line(o + Vector2(-8, -10), o + Vector2(-5, -7), c, 1.2, true)
	b.draw_line(o + Vector2(8, -10), o + Vector2(5, -7), c, 1.2, true)
	# slanted eyes and the nose on the muzzle
	b.draw_line(o + Vector2(-8, -2), o + Vector2(-3, 0), c, 1.8, true)
	b.draw_line(o + Vector2(8, -2), o + Vector2(3, 0), c, 1.8, true)
	b.draw_colored_polygon(PoolVector2Array([o + Vector2(-2.5, 6), o + Vector2(2.5, 6), o + Vector2(0, 9.5)]), c)


func _load_config():
	var file = File.new()
	if not file.file_exists(CONFIG_PATH):
		return
	if file.open(CONFIG_PATH, File.READ) != OK:
		return
	var data = parse_json(file.get_as_text())
	file.close()
	if typeof(data) == TYPE_DICTIONARY and data.has("x") and data.has("y"):
		panel.rect_position = Vector2(float(data["x"]), float(data["y"])).floor()
	if typeof(data) == TYPE_DICTIONARY and data.has("prev_title"):
		prev_title = str(data["prev_title"])
	if typeof(data) == TYPE_DICTIONARY and data.has("collapsed"):
		collapsed = bool(data["collapsed"])
	if typeof(data) == TYPE_DICTIONARY and data.has("tray_open"):
		tray_open = bool(data["tray_open"])
	if typeof(data) == TYPE_DICTIONARY and data.has("saves_open"):
		chalk_saves_open = bool(data["saves_open"])
	if typeof(data) == TYPE_DICTIONARY and data.has("chat_custom"):
		var saved = str(data["chat_custom"]).replace("#", "")
		chat_custom = saved.to_upper() if saved.length() == 6 and saved.is_valid_hex_number() else ""
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("windows")) == TYPE_DICTIONARY:
		for name in data["windows"].keys():
			var at = data["windows"][name]
			if typeof(at) == TYPE_ARRAY and at.size() == 2:
				window_places[name] = Vector2(float(at[0]), float(at[1]))
	if typeof(data) == TYPE_DICTIONARY and data.has("weather_off") and map_themes != null:
		map_themes.set_local_off(bool(data["weather_off"]))
	_update_weather_button()


func _save_config():
	var file = File.new()
	if file.open(CONFIG_PATH, File.WRITE) != OK:
		return
	var windows = {}
	for name in window_places.keys():
		windows[name] = [window_places[name].x, window_places[name].y]
	file.store_string(to_json({"windows": windows, "x": panel.rect_position.x, "y": panel.rect_position.y, "prev_title": prev_title,
		"collapsed": collapsed, "chat_custom": chat_custom, "saves_open": chalk_saves_open, "tray_open": tray_open,
		"weather_off": map_themes != null and map_themes.local_off}))
	file.close()
