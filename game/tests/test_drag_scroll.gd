extends TestCase
## Lists scroll under a finger wherever it lands (scripts/autoload/
## drag_scroll.gd): what's inside a ScrollContainer lets a drag pass on to
## it, so a swipe that starts on a button, a picture or a row still scrolls
## the list, and a tap still presses the button.

var _made: Array = []


func cleanup() -> void:
	for node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()


func _host() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_child(tree.root.get_child_count() - 1)


func test_what_sits_in_a_list_lets_the_list_scroll() -> void:
	var scroll := ScrollContainer.new()
	var column := VBoxContainer.new()
	scroll.add_child(column)
	var button := Button.new()
	var picture := ColorRect.new()
	var row := PanelContainer.new()
	var inside_row := Control.new()
	row.add_child(inside_row)
	var slider := HSlider.new()
	var field := LineEdit.new()
	var kept := Button.new()
	kept.add_to_group(DragScroll.KEEP)
	for control in [button, picture, row, slider, field, kept]:
		column.add_child(control)
	var outside := Button.new()
	_made.append(scroll)
	_made.append(outside)
	_host().add_child(scroll)
	_host().add_child(outside)
	check_eq(scroll.scroll_deadzone, int(Feel.num("info", "move_pixels", 24.0)), "it scrolls once the finger has moved as far as stops a tap")
	for control: Control in [button, picture, inside_row, slider, field, kept, outside]:
		DragScroll.let_pass(control)
	check_eq(button.mouse_filter, Control.MOUSE_FILTER_PASS, "a button in it")
	check_eq(picture.mouse_filter, Control.MOUSE_FILTER_PASS, "a picture in it")
	check_eq(inside_row.mouse_filter, Control.MOUSE_FILTER_PASS, "something deep in a row of it")
	check_eq(slider.mouse_filter, Control.MOUSE_FILTER_STOP, "a slider keeps its drag")
	check_eq(field.mouse_filter, Control.MOUSE_FILTER_STOP, "a text field keeps its own")
	check_eq(kept.mouse_filter, Control.MOUSE_FILTER_STOP, "and so does one that asks to")
	check_eq(outside.mouse_filter, Control.MOUSE_FILTER_STOP, "a button that isn't in a list is left alone")


## A tappable panel with a button inside: a press on the button is the
## button's alone.
func test_a_button_press_is_not_also_a_tap_on_its_panel() -> void:
	var scroll := ScrollContainer.new()
	var panel := PanelContainer.new()
	var button := Button.new()
	panel.add_child(button)
	scroll.add_child(panel)
	_made.append(scroll)
	_host().add_child(scroll)
	DragScroll.let_pass(button)
	var taps := [0]
	UIKit.on_tap(panel, func() -> void: taps[0] += 1)
	check(not DragScroll.button_took_press(), "no button pressed yet")
	button.button_down.emit()
	check(DragScroll.button_took_press(), "the button took this frame's press")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	panel.gui_input.emit(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	panel.gui_input.emit(release)
	check_eq(taps[0], 0, "so the panel doesn't count it as its tap")
