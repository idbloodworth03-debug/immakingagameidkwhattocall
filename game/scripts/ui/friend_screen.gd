class_name FriendScreen
extends Control
## Play a Friend: one player hosts and gets a code to tell their friend
## (online.json code_digits digits); the friend types it in on a keypad.
## The two phones find each other (PeerLink), say hello (FriendSession: who
## they are, their decks, the same build of the game), and both go to the
## match (DraftScreen picks the session up). Just for fun: no trophies.
## The host chooses which Draft Duel (ModeSwitch: Classic or Take Turns).
##
## Sizes: feel.json "friend".

const MENU_SCENE := "res://scenes/main.tscn"
const DRAFT_SCENE := "res://scenes/draft.tscn"
const C := "friend"

## For testing (the website opened with ?friend=host or ?friend=join,
## dev tools on; main_menu.gd): {"mode": "host"|"join", "code", "auto"}:
## hosts or joins that code at once, and (auto) the computer plays the
## match for you; "play": the Draft Duel to host ("classic" or "turns").
static var dev: Dictionary = {}

var _session: FriendSession = null
var _link: PeerLink = null
var _typed := ""
var _tries := 0
var _dev: Dictionary = {}
var _started := false

var _column: VBoxContainer
var _body: VBoxContainer
var _waiting_label: Label
var _waiting_text := ""
var _typed_label: Label
var _join_button: ChunkyButton
var _problem_label: Label
var _dots := 0.0


func _ready() -> void:
	theme = UIStyle.theme()
	add_child(UIStyle.backdrop())
	var safe := UIStyle.safe_margins(get_viewport())
	_column = UIKit.vbox(16)
	_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_column.offset_left = 16
	_column.offset_right = -16
	_column.offset_top = 12 + float(safe.top)
	_column.offset_bottom = -12 - float(safe.bottom)
	add_child(_column)

	var top := UIKit.hbox(12)
	var back := UIStyle.button("Back", "secondary", "", -1, "small")
	back.pressed.connect(_back)
	top.add_child(back)
	var title := UIStyle.label("PLAY A FRIEND", "title", Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	# (Balances the Back button, so the title sits in the middle.)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 120
	top.add_child(spacer)
	_column.add_child(top)

	_dev = dev
	dev = {}
	match String(_dev.get("mode", "")):
		"host":
			_host(String(_dev.get("code", "")))
		"join":
			_typed = String(_dev.get("code", ""))
			_join()
		_:
			_show_choice()


func _process(delta: float) -> void:
	_dots += delta
	if _waiting_label != null and is_instance_valid(_waiting_label):
		var n := int(_dots / Feel.num(C, "dots_seconds", 0.45)) % 4
		_waiting_label.text = _waiting_text + ".".repeat(n)
	if _session == null or _started:
		return
	_session.poll()
	if _session.problem != "":
		_trouble()
	elif _session.is_ready():
		_go_to_match()
	elif _link.is_open() and _waiting_text != "Starting":
		_show_waiting("Starting", "")


func _exit_tree() -> void:
	# (Leaving before the match: hang up. The match takes the line over.)
	if not _started and _link != null:
		_link.close()


# --- What the screen shows -------------------------------------------------

func _clear() -> void:
	if _body != null:
		_column.remove_child(_body)
		_body.queue_free()
	_body = UIKit.vbox(18)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_child(_body)
	_waiting_label = null
	_typed_label = null
	_join_button = null
	_problem_label = null


func _text(text: String, size_key := "body", tint := Color.WHITE) -> Label:
	var label := UIStyle.label(text, size_key, tint, HORIZONTAL_ALIGNMENT_CENTER)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 560
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return label


func _big_button(text: String, kind: String, icon_key: String, on_press: Callable) -> ChunkyButton:
	var button := UIStyle.button(text, kind, icon_key)
	button.min_width = 520.0
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(on_press)
	return button


## Host (in the Draft Duel chosen above it) or join.
func _show_choice(problem := "") -> void:
	_clear()
	_body.add_child(ModeSwitch.make("small"))
	var gap0 := Control.new()
	gap0.custom_minimum_size.y = 12
	_body.add_child(gap0)
	_body.add_child(_big_button("Host a Game", "primary", "tab_clan", func() -> void: _host()))
	_body.add_child(_text("You get a code to tell your friend.", "body", UIStyle.color("text")))
	var gap := Control.new()
	gap.custom_minimum_size.y = 24
	_body.add_child(gap)
	_body.add_child(_big_button("Join a Game", "secondary", "paw", func() -> void:
		_typed = ""
		_show_keypad()))
	_body.add_child(_text("Type in your friend's code.", "body", UIStyle.color("text")))
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 24
	_body.add_child(gap2)
	_body.add_child(_text("You both need the game open and the internet on. You each play from your own deck. Just for fun: no trophies.", "small", Color(1, 1, 1, 0.85)))
	if problem != "":
		_body.add_child(_problem(problem))


func _problem(text: String) -> Label:
	var label := _text(text, "body", UIStyle.color("danger").lightened(0.45))
	_problem_label = label
	return label


## The host's code, big, while it waits for the friend.
func _show_code(code: String) -> void:
	_clear()
	_body.add_child(_text("Your code", "large", Color.WHITE))
	var digits := UIStyle.label(" ".join(code.split("")), "title", UIStyle.color("gold"), HORIZONTAL_ALIGNMENT_CENTER)
	var size := Feel.count(C, "code_size", 132)
	digits.add_theme_font_size_override("font_size", size)
	digits.add_theme_constant_override("outline_size", UIStyle.outline_for(size))
	var chip := UIStyle.chip(digits)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(chip)
	_body.add_child(_text("Tell your friend this code. They tap Join a Game and type it in.", "body", Color.WHITE))
	_body.add_child(_text(String(ModeSwitch.NAMES.get(_session.mode, "Classic")), "large", UIStyle.color("gold")))
	_waiting_label = _text("", "large", Color.WHITE)
	_waiting_text = "Waiting for your friend"
	_body.add_child(_waiting_label)
	_body.add_child(_big_button("Cancel", "secondary", "", _cancel))


## A message while connecting, with dots that count up (and Cancel).
func _show_waiting(text: String, under: String, can_cancel := true) -> void:
	_clear()
	_waiting_text = text
	_waiting_label = _text(text, "large", Color.WHITE)
	_body.add_child(_waiting_label)
	if under != "":
		_body.add_child(_text(under, "body", Color.WHITE))
	if can_cancel:
		_body.add_child(_big_button("Cancel", "secondary", "", _cancel))


## The keypad: the digits typed so far, 1 to 9, Delete, 0, and Join.
func _show_keypad(problem := "") -> void:
	_clear()
	_body.add_child(_text("Your friend's code", "large", Color.WHITE))
	_typed_label = UIStyle.label("", "title", UIStyle.color("gold"), HORIZONTAL_ALIGNMENT_CENTER)
	var typed_size := Feel.count(C, "typed_size", 96)
	_typed_label.add_theme_font_size_override("font_size", typed_size)
	_typed_label.add_theme_constant_override("outline_size", UIStyle.outline_for(typed_size))
	var chip := UIStyle.chip(_typed_label)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(chip)
	var grid := GridContainer.new()
	grid.columns = 3
	var gap := Feel.count(C, "key_gap", 14)
	grid.add_theme_constant_override("h_separation", gap)
	grid.add_theme_constant_override("v_separation", gap)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "<", "0", "join"]:
		grid.add_child(_key(key))
	_body.add_child(grid)
	if problem != "":
		_body.add_child(_problem(problem))
	_show_typed()


func _key(key: String) -> ChunkyButton:
	var size: Array = GameData.feel.get(C, {}).get("key_size", [168, 112])
	var button: ChunkyButton
	if key == "join":
		button = UIStyle.button("Join", "primary")
		_join_button = button
	elif key == "<":
		button = UIStyle.button("Delete", "secondary", "", -1, "small")
	else:
		button = UIStyle.button(key, "secondary")
		var font := Feel.count(C, "key_font", 60)
		button.text_label.add_theme_font_size_override("font_size", font)
		button.text_label.add_theme_constant_override("outline_size", UIStyle.outline_for(font))
	button.min_width = float(size[0])
	button.fixed_height = float(size[1])
	button.pressed.connect(_on_key.bind(key))
	return button


func _on_key(key: String) -> void:
	var digits := int(GameData.online.get("code_digits", 4))
	if key == "join":
		if _typed.length() == digits:
			_join()
		return
	if key == "<":
		_typed = _typed.substr(0, maxi(0, _typed.length() - 1))
	elif _typed.length() < digits:
		_typed += key
	if _problem_label != null and is_instance_valid(_problem_label):
		_problem_label.text = ""
	_show_typed()


## (A keyboard works too, on a computer.)
func _unhandled_key_input(event: InputEvent) -> void:
	if _typed_label == null or not is_instance_valid(_typed_label) or not event.pressed:
		return
	var key := event as InputEventKey
	if key.keycode >= KEY_0 and key.keycode <= KEY_9:
		_on_key(str(key.keycode - KEY_0))
	elif key.keycode == KEY_BACKSPACE:
		_on_key("<")
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_on_key("join")


func _show_typed() -> void:
	var digits := int(GameData.online.get("code_digits", 4))
	var shown := []
	for i in digits:
		shown.append(_typed[i] if i < _typed.length() else "_")
	_typed_label.text = " ".join(shown)
	if _join_button != null:
		_join_button.kind = "primary" if _typed.length() == digits else "disabled"


# --- Connecting ------------------------------------------------------------

func _host(code := "") -> void:
	_tries += 1
	_link = PeerLink.host(code if code != "" else PeerLink.new_code())
	var mode := String(_dev.get("play", ""))
	_session = FriendSession.new(_link, true, FriendSession.about_me(), mode if mode != "" else Profile.draft_mode())
	_show_code(_link.code)


func _join() -> void:
	_link = PeerLink.join(_typed)
	_session = FriendSession.new(_link, false, FriendSession.about_me())
	_show_waiting("Finding your friend", "Code %s" % _typed)


## Something went wrong: say what, and offer to try again.
func _trouble() -> void:
	var kind := _link.problem_kind if _link != null else ""
	var text := _session.problem
	var hosting := _session.host
	_session = null
	_link = null
	if hosting and kind == "taken" and _tries < Feel.count(C, "max_tries", 4):
		_host()  # (that code is in use: another one)
		return
	if hosting:
		_show_choice(text)
	else:
		_show_keypad(text)


func _cancel() -> void:
	if _link != null:
		_link.close()
	_session = null
	_link = null
	_tries = 0
	_show_choice()


func _back() -> void:
	if _link != null:
		_link.close()
	_link = null
	_session = null
	Transition.go(MENU_SCENE)


## Both phones are set up: on to the match, the same one on both.
func _go_to_match() -> void:
	_started = true
	FriendSession.current = _session
	if bool(_dev.get("auto", false)):
		DraftScreen.dev_auto = {"seed": 1}
	_show_waiting("Starting", "", false)
	Transition.go(DRAFT_SCENE)
