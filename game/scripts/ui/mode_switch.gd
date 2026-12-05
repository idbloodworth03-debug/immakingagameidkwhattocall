class_name ModeSwitch
extends VBoxContainer
## Which Draft Duel you play (Profile.draft_mode()): two buttons side by
## side, Classic and Take Turns, the one you play lit up, with a line under
## them saying what it is. On the Battle tab and on the Play a Friend screen
## (the host's choice is the match's).

const MODES := ["classic", "turns"]
const NAMES := {"classic": "Classic", "turns": "Take Turns"}
const ICONS := {"classic": "tab_battle", "turns": "reroll"}
const LINES := {
	"classic": "Pick 3 a round from your deck. First to 4 wins.",
	"turns": "Take turns picking from one row: what one takes, the other can't. First to 4 wins.",
}

var _buttons := {}
var _line: Label


## `line_size`: the text size key for the line under the buttons.
static func make(line_size := "small") -> ModeSwitch:
	var switch := ModeSwitch.new()
	# (The game's own theme, for the lit-up button: the home screen's has
	# only the plain blue one.)
	switch.theme = UIStyle.theme()
	switch.add_theme_constant_override("separation", UIStyle.space("xs"))
	switch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row := UIStyle.hbox("s")
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	switch.add_child(row)
	for mode: String in MODES:
		var button := UIStyle.button(String(NAMES[mode]), "secondary", String(ICONS[mode]), -1, "small")
		button.min_width = 250.0
		button.pressed.connect(func() -> void:
			if Profile.draft_mode() != mode:
				Profile.set_draft_mode(mode)
			switch.refresh())
		row.add_child(button)
		switch._buttons[mode] = button
	switch._line = UIStyle.label("", line_size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	switch._line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	switch._line.custom_minimum_size.x = 600
	switch.add_child(switch._line)
	switch.refresh()
	return switch


func refresh() -> void:
	var now := Profile.draft_mode()
	for mode: String in _buttons:
		(_buttons[mode] as ChunkyButton).kind = "gold" if mode == now else "secondary"
	_line.text = String(LINES[now])
