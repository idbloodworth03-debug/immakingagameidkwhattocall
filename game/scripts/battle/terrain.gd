class_name Terrain
extends RefCounted
## The ground of an arena's field (terrain.json): patches where walkers are
## slow or fast, cover that takes the sting out of shots, and rocks walkers
## go round. Fliers and diggers underground pay it no mind (shots fly over
## rocks too).
##
## Patches are placed from the middle of the field and keep their size when
## the field grows for big armies, so the armies always line up clear of
## them. Every patch off the middle has a twin turned half way round: both
## sides meet the same ground.
##
## Whole numbers only, like the rest of the fight, so it plays out the same
## on every phone.

const T := BattleSim.TILE

## One patch of ground: its look (terrain.json "looks") and kind, and where
## it lies, in field units: a circle (r), or a rect (half sizes hw and hh,
## corners rounded by `corner`).
class Patch:
	extends RefCounted
	var look := ""
	var kind := ""
	var name := ""
	var circle := true
	## Across the whole field (a band): its ends are past the field's sides.
	var band := false
	var x := 0
	var y := 0
	var r := 0
	var hw := 0
	var hh := 0
	var corner := 0
	var walk_pct := 100
	var shot_pct := 100
	## For drawing it: the ground it's painted as (terrain.json "grounds"),
	## the props standing on it (art/terrain/props.json), and a seed, so
	## the same patch always looks the same (its twin differs).
	var ground := ""
	var props := ""
	var seed_value := 0

	## True if (px, py) is on it (or within `grow` of it).
	func contains(px: int, py: int, grow := 0) -> bool:
		if circle:
			var dx := px - x
			var dy := py - y
			var reach := r + grow
			return dx * dx + dy * dy <= reach * reach
		var ex := maxi(0, absi(px - x) - (hw - corner))
		var ey := maxi(0, absi(py - y) - (hh - corner))
		var round_reach := corner + grow
		return ex * ex + ey * ey <= round_reach * round_reach

	## Its bounds, in field units.
	func rect() -> Rect2i:
		if circle:
			return Rect2i(x - r, y - r, 2 * r, 2 * r)
		return Rect2i(x - hw, y - hh, 2 * hw, 2 * hh)


var arena_id := ""
## Every patch, in terrain.json order (each one's twin after it).
var patches: Array = []
## The rocks: circles walkers go round.
var blocks: Array = []
var width := 0
var height := 0
var _ground: Array = []
var _cover: Array = []


## The ground of `arena` on a field `field_width` by `field_height` (field
## units), or null where it's plain grass.
static func make(arena: String, field_width: int, field_height: int) -> Terrain:
	var layout: Dictionary = GameData.terrain.get("arenas", {}).get(arena, {})
	var list: Array = layout.get("patches", [])
	if list.is_empty():
		return null
	var terrain := Terrain.new()
	terrain.arena_id = arena
	terrain.width = field_width
	terrain.height = field_height
	for i in list.size():
		var entry: Dictionary = list[i]
		var at := Vector2i(roundi(float(entry.get("x", 0.0)) * T), roundi(float(entry.get("y", 0.0)) * T))
		terrain._add(entry, at, i * 2)
		if at != Vector2i.ZERO:
			terrain._add(entry, -at, i * 2 + 1)
	return terrain


## What the player is told about `arena`'s ground ("" for plain grass).
static func tip(arena: String) -> String:
	return String(GameData.terrain.get("arenas", {}).get(arena, {}).get("tip", ""))


## How much more the computer wants each class in `arena` (class -> bonus).
static func favors(arena: String) -> Dictionary:
	return GameData.terrain.get("arenas", {}).get(arena, {}).get("favors", {})


## A look's name and what its kind does, for holding a patch.
static func about(look_id: String) -> Dictionary:
	var look: Dictionary = GameData.terrain.get("looks", {}).get(look_id, {})
	var kind: Dictionary = GameData.terrain.get("kinds", {}).get(String(look.get("kind", "")), {})
	return {"name": String(look.get("name", look_id)), "says": String(kind.get("says", ""))}


func _add(entry: Dictionary, offset: Vector2i, seed_value: int) -> void:
	var look_id := String(entry.get("look", ""))
	var look: Dictionary = GameData.terrain.get("looks", {}).get(look_id, {})
	if look.is_empty():
		push_warning("terrain.json: no look %s" % look_id)
		return
	var kind_id := String(look.get("kind", ""))
	var kind: Dictionary = GameData.terrain.get("kinds", {}).get(kind_id, {})
	var p := Patch.new()
	p.look = look_id
	p.kind = kind_id
	p.name = String(look.get("name", look_id))
	p.seed_value = hash(arena_id) + seed_value
	p.x = width / 2 + offset.x
	p.y = height / 2 + offset.y
	if entry.has("r"):
		p.r = roundi(float(entry.r) * T)
	else:
		p.circle = false
		p.hh = roundi(float(entry.get("h", 1.0)) * T / 2.0)
		if entry.has("w"):
			p.hw = roundi(float(entry.w) * T / 2.0)
			p.corner = mini(roundi(float(entry.get("round", 0.0)) * T), mini(p.hw, p.hh))
		else:
			# A band: across the whole field, its ends past its sides.
			p.band = true
			p.x = width / 2
			p.hw = width / 2 + T
	p.walk_pct = int(kind.get("walk_pct", 100))
	p.shot_pct = int(kind.get("shot_pct", 100))
	p.ground = String(look.get("ground", ""))
	p.props = String(entry.get("props", look.get("props", look.get("prop", ""))))
	patches.append(p)
	match kind_id:
		"slow", "fast":
			_ground.append(p)
		"cover":
			_cover.append(p)
		"block":
			if p.circle:
				blocks.append(p)
			else:
				push_warning("terrain.json: a block must be a circle (%s)" % look_id)


# --- What it does ------------------------------------------------------------

## How fast a walker at (px, py) moves, in percent of its speed.
func walk_pct(px: int, py: int) -> int:
	for p: Patch in _ground:
		if p.contains(px, py):
			return p.walk_pct
	return 100


## The slow or fast patch at (px, py), or null.
func ground_at(px: int, py: int) -> Patch:
	for p: Patch in _ground:
		if p.contains(px, py):
			return p
	return null


## How much of a shot's damage an animal at (px, py) takes, in percent
## (100 out of cover).
func shot_pct(px: int, py: int) -> int:
	for p: Patch in _cover:
		if p.contains(px, py):
			return p.shot_pct
	return 100


## The patch at (px, py), the one drawn on top (rocks, then cover, then
## the ground), or null.
func patch_at(px: int, py: int) -> Patch:
	for group in [blocks, _cover, _ground]:
		for p: Patch in group:
			if p.contains(px, py):
				return p
	return null


## True if a body `body` across (from its middle) at (px, py) would stand
## in a rock.
func blocked(px: int, py: int, body: int) -> bool:
	for b: Patch in blocks:
		if b.contains(px, py, body):
			return true
	return false


## `goal`, moved out of any rock a body `body` across (from its middle)
## can't stand in: to the nearest point round it.
func outside(goal: Vector2i, body: int) -> Vector2i:
	for b: Patch in blocks:
		var reach := b.r + body
		var dx := goal.x - b.x
		var dy := goal.y - b.y
		var d2 := dx * dx + dy * dy
		if d2 >= reach * reach:
			continue
		var d := BattleSim.isqrt(d2)
		if d == 0:
			dx = 0
			dy = 1
			d = 1
		goal = Vector2i(b.x + dx * reach / d, b.y + dy * reach / d)
	return goal


## A walker's step from `from` to `to`, kept out of the rocks: a step into
## one goes along its edge instead, keeping its length. It picks its way
## round when it first meets the rock (the side its step leans to; its uid
## decides a step straight at it) and keeps to it until it's clear, but
## never into the pocket between a rock and the field's side it reaches
## past.
func slide(f: BattleSim.Fighter, from: Vector2i, to: Vector2i, body: int) -> Vector2i:
	var touching := -1
	for i in blocks.size():
		var b: Patch = blocks[i]
		var reach := b.r + body
		var vx := to.x - b.x
		var vy := to.y - b.y
		if vx * vx + vy * vy >= reach * reach:
			continue
		var sx := to.x - from.x
		var sy := to.y - from.y
		var step := BattleSim.isqrt(sx * sx + sy * sy)
		if step == 0:
			continue
		touching = i
		# Out from its middle, and the two ways along its edge.
		var nx := from.x - b.x
		var ny := from.y - b.y
		var nd := BattleSim.isqrt(nx * nx + ny * ny)
		if nd == 0:
			nx = 0
			ny = 1
			nd = 1
		var tx := -ny * 1000 / nd
		var ty := nx * 1000 / nd
		var side := 0
		if int(f.memory.get("round_rock", -1)) == i:
			side = int(f.memory.get("round_side", 1))
		else:
			var lean := tx * sx + ty * sy
			side = 1 if lean > 0 or (lean == 0 and f.uid % 2 == 0) else -1
		if _into_pocket(b, reach, from, tx * side, ty * side):
			side = -side
		f.memory.round_rock = i
		f.memory.round_side = side
		to = Vector2i(from.x + tx * side * step / 1000, from.y + ty * side * step / 1000)
		var ox := to.x - b.x
		var oy := to.y - b.y
		var od := BattleSim.isqrt(ox * ox + oy * oy)
		if od < reach and od > 0:
			to = Vector2i(b.x + ox * reach / od, b.y + oy * reach / od)
	if touching < 0 and f.memory.has("round_rock"):
		f.memory.erase("round_rock")
		f.memory.erase("round_side")
	return to


## True if going along rock `b`'s edge from `from`, way (dx, dy), heads
## into the pocket between it and the field's side it reaches past.
func _into_pocket(b: Patch, reach: int, from: Vector2i, dx: int, dy: int) -> bool:
	return (b.x - reach < 0 and dx < 0 and from.x < b.x) or (b.x + reach > width and dx > 0 and from.x > b.x) \
			or (b.y - reach < 0 and dy < 0 and from.y < b.y) or (b.y + reach > height and dy > 0 and from.y > b.y)


## Pushes a walker out of any rock its body (the circles along its spine)
## has got into: shoved there, knocked back, or come up from underground.
func push_out(f: BattleSim.Fighter) -> void:
	for b: Patch in blocks:
		var reach := b.r + f.half + f.hw
		if absi(f.x - b.x) >= reach or absi(f.y - b.y) >= reach:
			continue
		var room := b.r + f.hw
		var best := 0
		var bx := 0
		var by := 0
		var bd := 1
		for pf: Vector2i in BattleSim.spine(f.x, f.y, f.half, f.hw, f.heading, f.across):
			var dx := pf.x - b.x
			var dy := pf.y - b.y
			if absi(dx) >= room or absi(dy) >= room:
				continue
			var d := BattleSim.isqrt(dx * dx + dy * dy)
			if d >= room:
				continue
			if d == 0:
				dx = 1 if f.uid % 2 == 0 else -1
				dy = 0
				d = 1
			if room - d + 1 > best:
				best = room - d + 1
				bx = dx
				by = dy
				bd = d
		if best > 0:
			f.x += bx * best / bd
			f.y += by * best / bd
