class_name TerrainView
extends Node2D
## Draws an arena's terrain (Terrain, data/terrain.json) on its field, over
## the arena's picture and under the animals: water, shallows, snow, ice and
## paths painted (terrain.json "grounds"), and the props standing on it (tall
## grass, reeds, ferns, rocks: art/terrain/, made by tools/creatures/
## terrain_props.py), the far ones first.
##
## Everything is placed in field units and drawn through the field's camera
## (BattleField.field_to_screen), so it zooms, pans and turns with the
## field.

const ART := "res://art/terrain/"

static var _meta := {}
static var _textures := {}
static var _wade := {}

var field: BattleField
var _terrain: Terrain
## The props, far to near: [texture, region, anchor, field point, scale].
var _pieces: Array = []
## Each ground patch's look: [patch, its style, its glints].
var _grounds: Array = []
## Each cover patch's tint under its props: [patch, color].
var _bases: Array = []


func _init(owner: BattleField) -> void:
	field = owner


## A prop's pictures: {"texture", "variants": [{"rect", "anchor", "radius"}]},
## or {} without them.
static func prop_art(prop: String) -> Dictionary:
	if prop == "":
		return {}
	if _meta.is_empty():
		var text := FileAccess.get_file_as_string(ART + "props.json")
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_meta = parsed if parsed is Dictionary else {"props": {}}
	var info: Dictionary = _meta.get("props", {}).get(prop, {})
	if info.is_empty():
		return {}
	if not _textures.has(prop):
		var path := ART + String(info.file)
		_textures[prop] = load(path) if ResourceLoader.exists(path) else null
	if _textures[prop] == null:
		return {}
	return {"texture": _textures[prop], "variants": info.variants,
			"per_tile": float(_meta.get("pixels_per_tile", 64))}


## How a ground looks (terrain.json "grounds"), with the arena's own colors
## for it on top (its "grounds").
static func ground_style(arena: String, ground: String) -> Dictionary:
	var style: Dictionary = GameData.terrain.get("grounds", {}).get(ground, {}).duplicate()
	style.merge(GameData.terrain.get("arenas", {}).get(arena, {}).get("grounds", {}).get(ground, {}), true)
	return style


## The color of the ripples round the feet of a walker at (x, y) wading
## through the ground there (terrain.json "grounds" wade), or clear.
static func wade_color(terrain: Terrain, x: int, y: int) -> Color:
	var p := terrain.ground_at(x, y)
	if p == null or p.ground == "":
		return Color(0, 0, 0, 0)
	var key := terrain.arena_id + "/" + p.ground
	if not _wade.has(key):
		_wade[key] = Color(String(ground_style(terrain.arena_id, p.ground).get("wade", "#00000000")))
	return _wade[key]


func _draw() -> void:
	var sim := field.sim
	if sim == null or sim.terrain == null:
		_terrain = null
		return
	if sim.terrain != _terrain:
		_lay_out(sim.terrain)
	var s := field.field_scale()
	var xf := field.field_to_screen()
	var now := Time.get_ticks_msec() / 1000.0
	for g in _grounds:
		_draw_ground(g[0], g[1], g[2], s, xf, now)
	for b in _bases:
		draw_colored_polygon(xf * _outline(b[0], 0.0, 0.0), b[1])
	var view := Rect2(Vector2.ZERO, field.size).grow(40.0)
	var px := s * BattleSim.TILE
	var count := _pieces.size()
	for i in count:
		# Far to near as seen (the friend who joined sees the field turned).
		var piece: Array = _pieces[count - 1 - i if BattleField.home_team == 1 else i]
		var region: Rect2 = piece[1]
		var anchor: Vector2 = piece[2]
		var spot: Vector2 = piece[3]
		var k: float = px * float(piece[4])
		var at: Vector2 = xf * spot - anchor * k
		var box := Rect2(at, region.size * k)
		if view.intersects(box):
			draw_texture_rect_region(piece[0], box, region)


# --- Laying it out -----------------------------------------------------------

func _lay_out(terrain: Terrain) -> void:
	_terrain = terrain
	_pieces.clear()
	_grounds.clear()
	_bases.clear()
	var looks: Dictionary = GameData.terrain.get("looks", {})
	for p: Terrain.Patch in terrain.patches:
		var look: Dictionary = looks.get(p.look, {})
		var rng := RandomNumberGenerator.new()
		rng.seed = p.seed_value
		if p.ground != "":
			var style := ground_style(terrain.arena_id, p.ground)
			_grounds.append([p, style, _glints(p, style, rng)])
			if String(style.get("props", "")) != "":
				_scatter(p, String(style.props), float(style.get("spacing", 1.0)), style.get("scale", [0.8, 1.0]), rng)
		elif p.kind == "block":
			_rock(p, rng)
		elif p.props != "":
			if look.has("base"):
				_bases.append([p, Color(String(look.base))])
			_scatter(p, p.props, float(look.get("spacing", 0.45)), look.get("scale", [0.85, 1.15]), rng)
	_pieces.sort_custom(func(a: Array, b: Array) -> bool: return (a[3] as Vector2).y < (b[3] as Vector2).y)


## A rock: one prop, as big as the patch it blocks.
func _rock(p: Terrain.Patch, rng: RandomNumberGenerator) -> void:
	var art := prop_art(p.props)
	if art.is_empty():
		return
	var variants: Array = art.variants
	var v: Dictionary = variants[rng.randi() % variants.size()]
	var tiles := float(p.r) / BattleSim.TILE
	_add_piece(art, v, Vector2(p.x, p.y), tiles / maxf(0.05, float(v.radius)))


## Props scattered over a patch about `spacing` tiles apart (a jittered
## grid), each at a size between `sizes`, kept inside it.
func _scatter(p: Terrain.Patch, prop: String, spacing: float, sizes: Variant, rng: RandomNumberGenerator) -> void:
	var art := prop_art(prop)
	if art.is_empty():
		return
	var variants: Array = art.variants
	var low := 0.8
	var high := 1.0
	if sizes is Array and sizes.size() == 2:
		low = float(sizes[0])
		high = float(sizes[1])
	var step := spacing * BattleSim.TILE
	var box := p.rect()
	if p.band:
		box = Rect2i(0, box.position.y, _terrain.width, box.size.y)
	var margin := int(step * 0.3)
	var y := float(box.position.y) + step / 2.0
	var row := 0
	while y < box.end.y:
		# Every other row shifts half a step, so they don't line up.
		var x := float(box.position.x) + step * (0.25 + 0.5 * (row % 2))
		while x < box.end.x:
			var at := Vector2(x + rng.randf_range(-0.35, 0.35) * step, y + rng.randf_range(-0.35, 0.35) * step)
			var v: Dictionary = variants[rng.randi() % variants.size()]
			var k := rng.randf_range(low, high)
			if _inside(p, at, margin):
				_add_piece(art, v, at, k)
			x += step
		y += step
		row += 1


func _inside(p: Terrain.Patch, at: Vector2, margin: int) -> bool:
	var px := roundi(at.x)
	var py := roundi(at.y)
	if p.band and (px < margin or px > _terrain.width - margin):
		return false
	return p.contains(px + margin, py) and p.contains(px - margin, py) \
			and p.contains(px, py + margin) and p.contains(px, py - margin)


func _add_piece(art: Dictionary, v: Dictionary, at: Vector2, k: float) -> void:
	var r: Array = v.rect
	var anchor: Array = v.anchor
	var per_tile := float(art.per_tile)
	_pieces.append([art.texture, Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])),
			Vector2(float(anchor[0]), float(anchor[1])), at, k / per_tile])


## Where a ground's glints (ripples on water, sparkles on ice and snow) are,
## in field units, with a phase each.
func _glints(p: Terrain.Patch, style: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var per := float(style.get("glints_per_tile", 0.0))
	if per <= 0.0:
		return out
	var box := p.rect()
	if p.band:
		box = Rect2i(0, box.position.y, _terrain.width, box.size.y)
	var tiles := float(box.size.x) * float(box.size.y) / float(BattleSim.TILE * BattleSim.TILE)
	var inset := int(float(style.get("glint_inset_tiles", 0.3)) * BattleSim.TILE)
	for i in roundi(tiles * per):
		var at := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
		if _inside(p, at, inset):
			out.append([at, rng.randf() * TAU])
	return out


# --- Drawing the ground ------------------------------------------------------

func _draw_ground(p: Terrain.Patch, style: Dictionary, glints: Array, s: float, xf: Transform2D, now: float) -> void:
	var wobble := float(style.get("wobble_tiles", 0.05))
	var bank := float(style.get("bank_tiles", 0.0))
	if bank > 0.0:
		draw_colored_polygon(xf * _outline(p, bank, wobble), Color(String(style.get("bank", "#00000000"))))
	draw_colored_polygon(xf * _outline(p, 0.0, wobble), Color(String(style.get("fill", "#ffffff"))))
	var inset := float(style.get("deep_inset_tiles", 0.0))
	if inset > 0.0:
		var deep := _outline(p, -inset, wobble)
		if deep.size() >= 3:
			draw_colored_polygon(xf * deep, Color(String(style.get("deep", style.get("fill", "#ffffff")))))
	if glints.is_empty():
		return
	var color := Color(String(style.get("glint", "#ffffff")))
	var length := float(style.get("glint_tiles", 0.3)) * BattleSim.TILE * s
	var width := maxf(1.0, float(style.get("glint_width_tiles", 0.04)) * BattleSim.TILE * s)
	var speed := float(style.get("glint_speed", 1.0))
	var drift := float(style.get("glint_drift_tiles", 0.0)) * BattleSim.TILE * s
	for g in glints:
		var phase: float = now * speed + float(g[1])
		var a := 0.5 + 0.5 * sin(phase)
		if a < 0.15:
			continue
		var spot: Vector2 = g[0]
		var at: Vector2 = xf * spot + Vector2(sin(phase * 0.5) * drift, 0)
		var half := Vector2(length * (0.6 + 0.4 * a) / 2.0, 0)
		draw_line(at - half, at + half, Color(color, color.a * a), width, true)


## A patch's edge (field units), `grow` tiles out (in, when negative), its
## line wavering by up to `wobble` tiles; empty when it shrinks away. A band
## runs from one side of the field to the other.
func _outline(p: Terrain.Patch, grow: float, wobble: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var t := float(BattleSim.TILE)
	var g := grow * t
	var w := wobble * t
	var phase := float(p.seed_value % 1000) * 0.37
	if p.circle:
		var r := float(p.r) + g
		if r <= 0.0:
			return out
		var points := clampi(roundi(r / t * 24.0), 24, 72)
		for i in points:
			var a := TAU * i / points
			var d := r + w * (0.6 * sin(a * 3.0 + phase) + 0.4 * sin(a * 5.0 + phase * 1.7))
			out.append(Vector2(p.x + cos(a) * d, p.y + sin(a) * d))
		return out
	var hh := float(p.hh) + g
	if hh <= 0.0:
		return out
	if p.band:
		var steps := maxi(4, ceili(float(_terrain.width) / (t * 0.25)))
		for i in steps + 1:
			var x := float(_terrain.width) * i / steps
			out.append(Vector2(x, p.y - hh + w * sin(x / t * 1.7 + phase)))
		for i in range(steps, -1, -1):
			var x := float(_terrain.width) * i / steps
			out.append(Vector2(x, p.y + hh + w * sin(x / t * 1.3 + phase * 2.1)))
		return out
	var hw := float(p.hw) + g
	if hw <= 0.0:
		return out
	var corner := clampf(float(p.corner) + g, 0.0, minf(hw, hh))
	# Round the corners (a quarter circle each), then waver the whole edge.
	var centers := [Vector2(hw - corner, hh - corner), Vector2(-hw + corner, hh - corner),
			Vector2(-hw + corner, -hh + corner), Vector2(hw - corner, -hh + corner)]
	var per_corner := 8 if corner > 0.0 else 1
	for c in 4:
		for i in per_corner:
			var a := PI / 2.0 * c + (PI / 2.0 * i / maxf(1.0, per_corner - 1) if per_corner > 1 else PI / 4.0)
			var edge := Vector2(cos(a), sin(a))
			var point: Vector2 = centers[c] + edge * corner if corner > 0.0 else centers[c]
			var along := point.x + point.y
			out.append(Vector2(p.x, p.y) + point + edge * w * sin(along / t * 1.5 + phase))
	return out
