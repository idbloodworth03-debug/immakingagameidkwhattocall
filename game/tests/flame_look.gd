extends Node2D
## The fights' fire on its own, on grass, for looking at (and recording
## with --write-movie) while its numbers are tuned: a burning line that
## catches, burns and goes out again and again, a jet from a mouth that
## moves along it, and a breath with its burst.
##
##     godot --path game res://tests/flame_look.tscn

var flames: Flames
var _time := 0.0
var _next := 0.0
var _mouth := Vector2(120, 200)
var _bits: Array = []


func _ready() -> void:
	flames = Flames.new()
	flames.where = func(key: Variant) -> Array:
		return [_mouth, _mouth + Vector2(0, 120), true] if int(key) == 1 else [Vector2(130, 700), Vector2(130, 800), false]
	flames.puff = func(kind: String, at: Vector2, vel: Vector2, seconds: float, size: float, color: Color, gravity: float) -> void:
		_bits.append({"kind": kind, "at": at, "vel": vel, "life": seconds, "age": 0.0, "size": size, "color": color, "gravity": gravity})
	add_child(flames)


func _process(delta: float) -> void:
	var dt := delta * BattleField.fight_speed()
	_time += dt
	if _time >= _next:
		_next = _time + 5.2
		_mouth = Vector2(120, 200)
		flames.line(Vector2(140, 420), Vector2(600, 300), 42.0, 3.0, 1)
		flames.line(Vector2(520, 900), Vector2(520, 560), 42.0, 3.0)
	if fposmod(_time, 1.3) < dt:
		flames.gout(2, Vector2(240, 800), 70.0, 0.3)
	_mouth.x += dt * 80.0
	flames.step(dt)
	for b: Dictionary in _bits:
		b.age += dt
		b.vel += Vector2(0, float(b.gravity)) * dt
		b.at += (b.vel as Vector2) * dt
	_bits = _bits.filter(func(b: Dictionary) -> bool: return float(b.age) < float(b.life))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color("#63b356"))
	flames.paint_ground(self)
	draw_circle(_mouth, 9.0, Color("#2fa868"))
	draw_circle(Vector2(130, 700), 9.0, Color("#2fa868"))
	for b: Dictionary in _bits:
		var k := float(b.age) / float(b.life)
		var color: Color = b.color
		draw_circle(b.at, float(b.size) * (1.0 + (1.5 * k if b.kind == "puff" else 0.0)), Color(color, color.a * (1.0 - k)))
