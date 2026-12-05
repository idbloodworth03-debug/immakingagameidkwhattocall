extends Node
## Lists scroll under a finger wherever it lands: on a button, a card, a
## picture or a row. A ScrollContainer only scrolls by touch when the drag
## reaches it, and a control that stops the mouse (a Button, a ColorRect,
## a PanelContainer's own drawing...) keeps the drag to itself, so a swipe
## that started on one did nothing. Every such control inside a
## ScrollContainer now lets the mouse pass on to the list: a tap still
## presses it, and a drag scrolls the list instead (the list tells its
## children it began scrolling, and a button's press is then let go).
## A list starts scrolling once the finger has moved feel.json "info"
## move_pixels (the same distance that stops a tap being a tap, or a hold
## a hold). A control in the group KEEP keeps the mouse to itself.

const KEEP := "keeps_drag"

## The frame a button inside a list was last pressed: a tappable panel
## around it (UIKit.on_tap) leaves that press to the button.
var button_frame := -100


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is ScrollContainer:
		(node as ScrollContainer).scroll_deadzone = int(Feel.num("info", "move_pixels", 24.0))
	elif node is Control and not _drags_itself(node) and _in_list(node):
		# After its _ready, which may set its own mouse filter.
		_later.call_deferred(node)


## (Untyped: it may be gone by then.)
func _later(node) -> void:
	if is_instance_valid(node):
		let_pass(node)


## Lets the mouse pass from `control` (in a list) on to the list, unless it
## keeps it (KEEP) or already lets it by.
func let_pass(control: Control) -> void:
	if not should_pass(control):
		return
	control.mouse_filter = Control.MOUSE_FILTER_PASS
	if control is BaseButton:
		(control as BaseButton).button_down.connect(func() -> void: button_frame = Engine.get_process_frames())


## True if `control` holds a drag a list under it should have.
static func should_pass(control: Control) -> bool:
	return is_instance_valid(control) and control.mouse_filter == Control.MOUSE_FILTER_STOP \
			and not control.is_in_group(KEEP) and not _drags_itself(control) and _in_list(control)


## Sliders, scroll bars and text fields are dragged themselves.
static func _drags_itself(control: Control) -> bool:
	return control is ScrollBar or control is Slider or control is LineEdit or control is TextEdit


## True if a button inside a list was pressed this frame.
func button_took_press() -> bool:
	return Engine.get_process_frames() - button_frame <= 0


## True if `control` sits inside a ScrollContainer.
static func _in_list(control: Control) -> bool:
	var node := control.get_parent()
	while node != null:
		if node is ScrollContainer:
			return true
		if node is CanvasLayer or node is Window:
			return false
		node = node.get_parent()
	return false
