class_name SwingTrails
extends Node2D
## The arcs a strike leaves in the air. While a 3D model plays an attack,
## the ends of its limbs (its jaw, paws, tail tip, wing tips: the bones with
## nothing after them) are followed on the screen; whichever of them whips
## through the air fast enough leaves a soft, tapering ribbon behind it for
## a few frames, so a swipe, a bite's lunge or a tail slam reads as one
## sweep instead of a row of poses. Slow parts of the swing (the wind-up,
## the settle) leave nothing: how bright a stretch of ribbon is comes from
## how fast the limb was going there, measured in the animal's own heights
## a second.
##
## A limb on the far side of its own body (the paws of an animal seen from
## behind, a tail seen from the front) is hidden by that body, so its
## ribbon is drawn under the animals (the field's `under` painter); one on
## the near side is drawn over them.
##
## Only looks, and only for models (a sprite has no bones). One batch of
## triangles for the trails over the animals and one for those under them.
## Numbers: feel.json "trails".

var field: BattleField
## view key -> {bone index -> Track}
var _tracks := {}
## For the feel report and the tests: ribbons drawn last frame, and the
## most ever drawn at once.
var drawn := 0
var most := 0
## Which limb ends are worth following, learned by watching: animal id and
## animation -> {"seen": frames watched, "best": {bone -> its brightest},
## "keep": the bones to follow from then on}. The first learn_frames of a
## swing of each kind follow every limb end; after that only the few that
## ever showed (its fastest), which is most of the cost saved.
static var _learned := {}


## One limb's trail: where its end has been (the field's own pixels, newest
## last), when (field time) and how strongly each point shows (0-1, from
## its speed).
class Track:
	var points := PackedVector2Array()
	var times := PackedFloat32Array()
	var strength := PackedFloat32Array()
	var size := 40.0
	## On the camera's side of its own body (drawn over the animals).
	var front := true


func _init(owner_field: BattleField) -> void:
	field = owner_field
	name = "trails"


## True if trails are on (feel.json trails enabled).
static func enabled() -> bool:
	return bool(GameData.feel.get("trails", {}).get("enabled", false))


## Follows every striking model's limb ends for this frame and lets the
## old points go. Called once a frame, after the models are posed.
func sample(stage: ModelStage, views: Dictionary, now: float, dt: float) -> void:
	if not enabled() or stage == null:
		if not _tracks.is_empty():
			_tracks.clear()
			queue_redraw()
		return
	var c := "trails"
	var life := FxLayer.frames(Feel.num(c, "frames", 7.0))
	var slow := Feel.num(c, "speed_from", 4.0)
	var fast := maxf(slow + 0.1, Feel.num(c, "speed_full", 9.0))
	var crowded := field.fx != null and field.fx.crowded
	var learn := Feel.count(c, "learn_frames", 90)
	var per_view := Feel.count(c, "per_animal", 2)
	for key in views:
		var v: UnitView = views[key]
		if not v.modeled or v.defeat >= 0.0 or not v.m_visible:
			continue
		if not (v.m_anim in UnitView.ATTACK_ANIMS) or v.paused(now):
			continue
		if crowded and v.swarm:
			continue
		var tips: PackedInt32Array = stage.tips(key)
		if tips.is_empty():
			continue
		var kind := v.id + "/" + v.m_anim
		var known: Dictionary = _learned.get(kind, {})
		if known.is_empty():
			known = {"seen": 0, "best": {}, "keep": PackedInt32Array()}
			_learned[kind] = known
		var learning: bool = int(known.seen) < learn
		if not learning:
			tips = known.keep
		var size := maxf(8.0, UnitSprites.top(v.id) * v.body.k)
		var of_view: Dictionary = _tracks.get(key, {})
		for bone in tips:
			var place := stage.bone_place(key, bone)
			var at := Vector2(place.x, place.y)
			var track: Track = of_view.get(bone)
			if track == null:
				track = Track.new()
				of_view[bone] = track
			track.size = size
			track.front = place.z >= 0.0
			var count := track.points.size()
			var s := 0.0
			if count > 0 and dt > 0.0:
				var gap := now - track.times[count - 1]
				if gap > life or gap <= 0.0:
					# A new swing: it starts a new ribbon.
					track.points.clear()
					track.times.clear()
					track.strength.clear()
				else:
					var speed := at.distance_to(track.points[count - 1]) / gap / size
					s = smoothstep(slow, fast, speed)
			track.points.append(at)
			track.times.append(now)
			track.strength.append(s)
			if learning and s > float(known.best.get(bone, 0.0)):
				known.best[bone] = s
		_tracks[key] = of_view
		if learning and dt > 0.0:
			known.seen = int(known.seen) + 1
			if int(known.seen) >= learn:
				# Its fastest few (one more than are ever drawn at once, for
				# a swing seen from another side).
				var ranked: Array = known.best.keys()
				ranked.sort_custom(func(a, b): return float(known.best[a]) > float(known.best[b]))
				var keep := PackedInt32Array()
				for bone: int in ranked:
					if keep.size() <= per_view and float(known.best[bone]) > 0.02:
						keep.append(bone)
				known.keep = keep
	# Old points go; a trail with nothing left goes too.
	for key in _tracks.keys():
		var of_view: Dictionary = _tracks[key]
		for bone in of_view.keys():
			var track: Track = of_view[bone]
			var first := 0
			while first < track.times.size() and now - track.times[first] > life:
				first += 1
			if first > 0:
				track.points = track.points.slice(first)
				track.times = track.times.slice(first)
				track.strength = track.strength.slice(first)
			if track.points.is_empty():
				of_view.erase(bone)
		if of_view.is_empty():
			_tracks.erase(key)
	queue_redraw()


## Forgets every trail (a new fight).
func clear() -> void:
	_tracks.clear()
	queue_redraw()


## How strongly the trail of the animal under `key` shows right now (0-1:
## its brightest point), for the tests.
func strength_of(key: Variant) -> float:
	var best := 0.0
	for track: Track in (_tracks.get(key, {}) as Dictionary).values():
		for s in track.strength:
			best = maxf(best, s)
	return best


func _draw() -> void:
	drawn = 0
	paint(self, true)
	most = maxi(most, drawn)


## Draws the trails on the camera's side of their animals (`front`) or the
## ones behind them onto `canvas`.
func paint(canvas: CanvasItem, front: bool) -> void:
	if _tracks.is_empty():
		return
	var c := "trails"
	var now := field.now()
	var life := maxf(0.001, FxLayer.frames(Feel.num(c, "frames", 7.0)))
	var width_share := Feel.num(c, "width_share", 0.16)
	var core_share := clampf(Feel.num(c, "core_share", 0.45), 0.05, 0.95)
	var alpha := Feel.num(c, "alpha", 0.8)
	var per_view := Feel.count(c, "per_animal", 2)
	var color := Color(String(GameData.feel.get(c, {}).get("color", "#fffdf0")))
	var edge := Color(String(GameData.feel.get(c, {}).get("edge_color", "#fff2b8")))
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for key in _tracks:
		# Its strongest few (a paw and the jaw, not every toe).
		var ranked: Array = []
		for track: Track in (_tracks[key] as Dictionary).values():
			if track.points.size() < 2 or track.front != front:
				continue
			var best := 0.0
			for s in track.strength:
				best = maxf(best, s)
			if best > 0.02:
				ranked.append([best, track])
		ranked.sort_custom(func(a, b): return a[0] > b[0])
		for i in mini(per_view, ranked.size()):
			_ribbon(ranked[i][1], now, life, width_share, core_share, alpha, color, edge, points, colors, indices)
			drawn += 1
	if indices.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, colors)


## Adds one trail's triangles: a smooth curve through its points (newest
## last), four across (clear edge, bright core, bright core, clear edge),
## narrowing and fading toward its old end, and only as bright as the limb
## was fast.
func _ribbon(track: Track, now: float, life: float, width_share: float, core_share: float, alpha: float, color: Color, edge: Color,
		points: PackedVector2Array, colors: PackedColorArray, indices: PackedInt32Array) -> void:
	var n := track.points.size()
	# The curve: a few steps between each pair of points (Catmull-Rom), so a
	# fast sweep bends instead of showing its corners.
	var path := PackedVector2Array()
	var fresh := PackedFloat32Array()
	var glow := PackedFloat32Array()
	var steps := 3
	for i in n - 1:
		var p0 := track.points[maxi(i - 1, 0)]
		var p1 := track.points[i]
		var p2 := track.points[i + 1]
		var p3 := track.points[mini(i + 2, n - 1)]
		for k in steps:
			var u := float(k) / steps
			path.append(p1.cubic_interpolate(p2, p0, p3, u))
			fresh.append(1.0 - clampf((now - lerpf(track.times[i], track.times[i + 1], u)) / life, 0.0, 1.0))
			glow.append(lerpf(track.strength[i], track.strength[i + 1], u))
	path.append(track.points[n - 1])
	fresh.append(1.0 - clampf((now - track.times[n - 1]) / life, 0.0, 1.0))
	glow.append(track.strength[n - 1])
	var count := path.size()
	var half := track.size * width_share * 0.5
	var base := points.size()
	for i in count:
		var along := path[mini(i + 1, count - 1)] - path[maxi(i - 1, 0)]
		var normal := along.orthogonal().normalized() if along.length() > 0.001 else Vector2.UP
		var w := half * (0.25 + 0.75 * fresh[i]) * (0.4 + 0.6 * glow[i])
		var a := alpha * fresh[i] * glow[i]
		var clear := Color(edge.r, edge.g, edge.b, 0.0)
		var core := Color(color.r, color.g, color.b, a)
		points.append(path[i] + normal * w)
		points.append(path[i] + normal * w * core_share)
		points.append(path[i] - normal * w * core_share)
		points.append(path[i] - normal * w)
		colors.append(clear)
		colors.append(core)
		colors.append(core)
		colors.append(clear)
	for i in count - 1:
		var a0 := base + i * 4
		var b0 := a0 + 4
		for j in 3:
			indices.append(a0 + j)
			indices.append(a0 + j + 1)
			indices.append(b0 + j)
			indices.append(a0 + j + 1)
			indices.append(b0 + j + 1)
			indices.append(b0 + j)
