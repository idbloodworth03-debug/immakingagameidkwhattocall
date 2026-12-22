class_name Flames
extends Node2D
## Cartoon fire in a fight, drawn by flame.gdshader (every number is in
## data/feel.json "flames"):
##
##   line   a line of fire on the ground (the Dragon's run): it catches
##          from its start to its end behind a rolling front, burns as a
##          row of tongues (tall ones and small ones, each flickering its
##          own way, the far ones behind the near ones), and goes out a
##          tongue at a time, leaving scorched ground that fades.
##   jet    fire pouring from a mouth to where it lands, for as long as
##          the animal breathes (the Dragon on its run), or one short
##          breath (gout: the Dragon's own attack).
##   ball   a ball of fire rolling up and burning out (where a breath
##          lands, the head of a line's front).
##
## The field moves it along (step) with its own clock, so the fire slows
## and stops with the fight. It asks the field where a mouth is (`where`)
## and hands it embers and smoke to draw (`puff`), so it can be shown on
## its own (tests/flame_look.gd).

const SHADER := preload("res://scripts/fx/flame.gdshader")
const NOISE := preload("res://art/fx/noise_flame.png")
const C := "flames"

## Where an animal breathes from: called with its key in the field's
## views, answers [its mouth on the screen, where it stands, on its run?],
## or [] once it's gone.
var where := Callable()
## An ember or a puff of smoke to draw: (kind, at, velocity, seconds, size,
## color, gravity).
var puff := Callable()
## A crowded fight: fewer tongues to a line, no smoke.
var crowded := false

var lines: Array = []
var gouts: Array = []
var balls: Array = []
var _clock := 0.0


func _init() -> void:
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("noise", NOISE)
	material = look
	dress()


## The fire's colors and motion, from the data (again when it changes).
func dress() -> void:
	var cfg: Dictionary = GameData.feel.get(C, {})
	var look := material as ShaderMaterial
	for band in ["rim", "outer", "mid", "inner", "core"]:
		if cfg.has(band + "_color"):
			look.set_shader_parameter(band + "_color", Color(String(cfg[band + "_color"])))
	for value in ["outer_at", "mid_at", "inner_at", "core_at", "rise", "sway", "lick", "rush"]:
		if cfg.has(value):
			look.set_shader_parameter(value, float(cfg[value]))


func clear() -> void:
	lines.clear()
	gouts.clear()
	balls.clear()
	queue_redraw()


func burning() -> bool:
	return not (lines.is_empty() and gouts.is_empty() and balls.is_empty())


# --- Making fire ---------------------------------------------------------------

## A line of fire on the ground from `from` to `to` (the field's pixels),
## `half` pixels either side, burning for `seconds`; `by`: the animal
## breathing it (its key in the field's views), whose jet lights it.
func line(from: Vector2, to: Vector2, half: float, seconds: float, by: Variant = null) -> Dictionary:
	var length := from.distance_to(to)
	var dir := (to - from) / length if length > 0.001 else Vector2.RIGHT
	var gap := maxf(3.0, half * Feel.num(C, "line_gap", 0.62)) * (Feel.num(C, "crowded_gap", 1.7) if crowded else 1.0)
	var count := maxi(2, roundi(length / gap))
	var small := Feel.num(C, "small_share", 0.62)
	var spread := Feel.num(C, "line_spread", 0.45)
	var tongues: Array = []
	for i in count + 1:
		var size := randf_range(0.82, 1.18) * (1.0 if i % 2 == 0 else small)
		var u := clampf((i + randf_range(-0.3, 0.3)) / count, 0.0, 1.0)
		tongues.append({"u": u, "base": from.lerp(to, u) + dir.orthogonal() * randf_range(-1.0, 1.0) * half * spread,
			"wide": half * Feel.num(C, "tongue_wide", 2.1) * size,
			"tall": half * Feel.num(C, "tongue_tall", 2.9) * size * randf_range(0.85, 1.2),
			"place": randf(), "wait": randf() * Feel.num(C, "catch_spread_seconds", 0.08),
			"early": randf() * Feel.num(C, "out_spread_seconds", 0.7),
			"beat": randf() * TAU, "pace": randf_range(5.0, 9.0), "lit": -1.0})
	# The far ones first, so the near ones stand in front of them.
	tongues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.base.y < b.base.y)
	var made := {"from": from, "to": to, "half": half, "life": maxf(0.1, seconds), "age": 0.0, "by": by, "tongues": tongues,
		"reveal": maxf(0.01, Feel.num("styles", "fire_reveal_seconds", 0.45)), "place": randf(),
		"jet": {"power": 0.0, "from": from, "to": from, "place": randf(), "splash": 0.0},
		"embers": 0.0, "smoke": 0.0}
	lines.append(made)
	queue_redraw()
	return made


## One breath of fire from the mouth of `by` to `to`, `wide` pixels across
## where it lands, lasting `seconds`, starting `wait` seconds from now; a
## ball of fire bursts where it lands (`big` times the size: a big hit).
func gout(by: Variant, to: Vector2, wide: float, seconds: float, wait := 0.0, big := 1.0) -> Dictionary:
	var made := {"by": by, "from": to, "to": to, "wide": wide, "life": maxf(0.05, seconds), "age": -maxf(0.0, wait), "place": randf(),
		"power": 0.0, "landed": false, "seen": false, "big": big}
	gouts.append(made)
	queue_redraw()
	return made


## A ball of fire at `at`, `size` pixels across at its biggest, burning out
## over `seconds` as it drifts `drift` pixels.
func ball(at: Vector2, size: float, seconds: float, drift := Vector2.ZERO) -> Dictionary:
	var made := {"at": at, "size": size, "life": maxf(0.05, seconds), "age": 0.0, "drift": drift, "place": randf()}
	balls.append(made)
	queue_redraw()
	return made


# --- Each frame ------------------------------------------------------------------

func step(dt: float) -> void:
	if not burning():
		return
	_clock += dt
	(material as ShaderMaterial).set_shader_parameter("clock", _clock)
	var scorch := Feel.num(C, "scorch_seconds", 1.6)
	for l: Dictionary in lines:
		l.age += dt
		var front := front_of(l)
		for t: Dictionary in l.tongues:
			if float(t.lit) < 0.0 and front >= float(t.u):
				t.lit = float(l.age) + float(t.wait)
		_breathe(l, dt)
		_shed(l, dt)
	lines = lines.filter(func(l: Dictionary) -> bool: return float(l.age) < float(l.life) + scorch)
	for g: Dictionary in gouts:
		g.age += dt
		if float(g.age) >= 0.0:
			_blow(g)
	gouts = gouts.filter(func(g: Dictionary) -> bool: return float(g.age) < float(g.life))
	for b: Dictionary in balls:
		b.age += dt
	balls = balls.filter(func(b: Dictionary) -> bool: return float(b.age) < float(b.life))
	queue_redraw()


## How far along a line its front has run (0-1): fast off the mark, easing
## in to its end.
static func front_of(l: Dictionary) -> float:
	return Ease.out_cubic(clampf(float(l.age) / float(l.reveal), 0.0, 1.0))


## How hot a line's tongue is now (0: not lit yet or gone out; 1: full
## burn): it goes out `early` before the line's end, over out_seconds.
static func heat_of(l: Dictionary, t: Dictionary) -> float:
	if float(t.lit) < 0.0 or float(l.age) < float(t.lit):
		return 0.0
	var left := float(l.life) - float(t.early) - float(l.age)
	return clampf(left / maxf(0.01, Feel.num(C, "out_seconds", 0.45)), 0.0, 1.0)


## The jet of the animal breathing a line: onto the line's front while it
## catches, then onto the line just ahead of the animal for as long as it
## flies its run and the line burns. Never further than its breath
## reaches.
func _breathe(l: Dictionary, dt: float) -> void:
	var jet: Dictionary = l.jet
	var on := false
	if l.by != null and where.is_valid() and float(l.age) < float(l.life) - Feel.num(C, "out_spread_seconds", 0.7):
		var got: Array = where.call(l.by)
		if not got.is_empty():
			var mouth: Vector2 = got[0]
			var feet: Vector2 = got[1]
			on = float(l.age) < float(l.reveal) + Feel.num(C, "jet_hold_seconds", 0.25) or bool(got[2])
			var from: Vector2 = l.from
			var along: Vector2 = l.to - from
			var length := maxf(1.0, along.length())
			var want := from.lerp(l.to, front_of(l))
			if float(l.age) >= float(l.reveal):
				var ahead := float(l.half) * Feel.num(C, "jet_ahead", 1.6)
				want = from + along * clampf(((feet - from).dot(along / length) + ahead) / length, 0.0, 1.0)
			var reach := float(l.half) * Feel.num(C, "jet_reach", 3.4)
			if feet.distance_to(want) > reach:
				want = feet + (want - feet).normalized() * reach
			jet.to = want if float(jet.power) <= 0.01 else (jet.to as Vector2).lerp(want, 1.0 - exp(-dt * Feel.num(C, "jet_follow", 14.0)))
			jet.from = mouth
	var rate := Feel.num(C, "jet_in_seconds", 0.07) if on else Feel.num(C, "jet_out_seconds", 0.16)
	jet.power = move_toward(float(jet.power), 1.0 if on else 0.0, dt / maxf(0.01, rate))
	# Where it lands, fire splashes up.
	if float(jet.power) > 0.5 and dt > 0.0:
		jet.splash = float(jet.splash) + dt * Feel.num(C, "splash_per_second", 9.0)
		while float(jet.splash) >= 1.0:
			jet.splash = float(jet.splash) - 1.0
			var size := float(l.half) * Feel.num(C, "splash_size", 1.5) * randf_range(0.7, 1.15)
			var at: Vector2 = jet.to + Vector2(randf_range(-0.5, 0.5), randf_range(-0.3, 0.3)) * float(l.half)
			ball(at - Vector2(0, size * 0.25), size, Feel.num(C, "splash_seconds", 0.32), Vector2(randf_range(-0.2, 0.2), -0.7) * size)


## A gout's jet follows the mouth it comes from; where it lands, a ball of
## fire bursts (once), with smaller ones round it.
func _blow(g: Dictionary) -> void:
	if where.is_valid():
		var got: Array = where.call(g.by)
		if not got.is_empty():
			g.from = got[0]
			g.seen = true
		elif not bool(g.seen):
			g.age = g.life  # nobody to breathe it
			return
	var age := float(g.age)
	var life := float(g.life)
	var rise := minf(1.0, age / maxf(0.01, Feel.num(C, "gout_in_seconds", 0.05)))
	var fall := minf(1.0, (life - age) / maxf(0.01, Feel.num(C, "gout_out_seconds", 0.12)))
	g.power = clampf(minf(rise, fall), 0.0, 1.0)
	if not bool(g.landed) and age >= Feel.num(C, "gout_reach_seconds", 0.06):
		g.landed = true
		var wide := float(g.wide) * float(g.get("big", 1.0))
		var to: Vector2 = g.to
		ball(to, wide * Feel.num(C, "gout_burst", 1.9), Feel.num(C, "gout_burst_seconds", 0.4), Vector2(0, -0.3) * wide)
		for i in Feel.count(C, "gout_bits", 3):
			var off := Vector2.from_angle(randf() * TAU) * wide * randf_range(0.4, 0.8)
			ball(to + off, wide * randf_range(0.6, 0.95), Feel.num(C, "gout_burst_seconds", 0.4) * randf_range(0.7, 1.0), off * 0.5 + Vector2(0, -0.4) * wide)
		_embers(to, wide, Feel.count(C, "gout_embers", 7), 1.6)


## Embers rising off a burning line, and smoke as it burns down.
func _shed(l: Dictionary, dt: float) -> void:
	if not puff.is_valid() or dt <= 0.0 or float(l.age) > float(l.life):
		return
	var tongues: Array = l.tongues
	if tongues.is_empty():
		return
	l.embers = float(l.embers) + dt * Feel.num(C, "embers_per_second", 14.0) * (0.5 if crowded else 1.0)
	while float(l.embers) >= 1.0:
		l.embers = float(l.embers) - 1.0
		var t: Dictionary = tongues[randi() % tongues.size()]
		if heat_of(l, t) > 0.2:
			_embers(t.base - Vector2(0, float(t.tall) * randf_range(0.3, 0.8)), float(t.wide) * 0.5, 1, 1.0)
	if crowded:
		return
	l.smoke = float(l.smoke) + dt * Feel.num(C, "smoke_per_second", 5.0)
	while float(l.smoke) >= 1.0:
		l.smoke = float(l.smoke) - 1.0
		var t: Dictionary = tongues[randi() % tongues.size()]
		var hot := heat_of(l, t)
		if float(t.lit) < 0.0 or float(l.age) < float(t.lit):
			continue
		# (More of it as the tongue burns down.)
		if hot > 0.6 and randf() < 0.6:
			continue
		var smoke := Color(String(GameData.feel.get(C, {}).get("smoke_color", "#3b3430")), Feel.num(C, "smoke_alpha", 0.4))
		puff.call("puff", t.base - Vector2(randf_range(-0.3, 0.3) * float(t.wide), float(t.tall) * randf_range(0.5, 0.9) * maxf(hot, 0.3)),
			Vector2(randf_range(-10.0, 10.0), -Feel.num(C, "smoke_rise", 46.0) * randf_range(0.7, 1.2)),
			Feel.num(C, "smoke_seconds", 0.9) * randf_range(0.8, 1.2), float(l.half) * Feel.num(C, "smoke_size", 0.3) * randf_range(0.7, 1.2), smoke, -12.0)


func _embers(at: Vector2, spread: float, count: int, push: float) -> void:
	if not puff.is_valid():
		return
	var cfg: Dictionary = GameData.feel.get(C, {})
	var colors := [Color(String(cfg.get("inner_color", "#ffd64d"))), Color(String(cfg.get("mid_color", "#ff9a24"))), Color(String(cfg.get("core_color", "#fff7cc")))]
	for i in count:
		var from := at + Vector2(randf_range(-1.0, 1.0), randf_range(-0.5, 0.5)) * spread
		var up := Feel.num(C, "ember_rise", 70.0) * randf_range(0.6, 1.3) * push
		puff.call("glow", from, Vector2(randf_range(-0.5, 0.5) * up * push, -up), Feel.num(C, "ember_seconds", 0.7) * randf_range(0.7, 1.2),
			Feel.num(C, "ember_size", 2.6) * randf_range(0.7, 1.3), colors[randi() % colors.size()], -30.0)


# --- Drawing -----------------------------------------------------------------------

## Scorched ground under a line (it stays a while after the fire is out)
## and the fire's glow on the grass round it. Under the animals.
func paint_ground(canvas: CanvasItem) -> void:
	if lines.is_empty():
		return
	var cfg: Dictionary = GameData.feel.get(C, {})
	var scorch := Color(String(cfg.get("scorch_color", "#2b1a10")))
	var glow := Color(String(cfg.get("glow_color", "#ff8a2a")))
	for l: Dictionary in lines:
		var tip: Vector2 = (l.from as Vector2).lerp(l.to, front_of(l))
		var half := float(l.half)
		var after := clampf((float(l.age) - float(l.life)) / maxf(0.01, Feel.num(C, "scorch_seconds", 1.6)), 0.0, 1.0)
		_strip(canvas, l.from, tip, half * Feel.num(C, "scorch_wide", 1.05), Color(scorch, Feel.num(C, "scorch_alpha", 0.5) * (1.0 - after)), 0.6)
		var burn := clampf((float(l.life) - float(l.age)) / maxf(0.01, Feel.num(C, "out_spread_seconds", 0.7)), 0.0, 1.0)
		if burn > 0.0:
			var flicker := 0.86 + 0.14 * sin(float(l.age) * 19.0 + float(l.place) * TAU) * sin(float(l.age) * 7.3)
			_strip(canvas, l.from, tip, half * Feel.num(C, "glow_wide", 2.3), Color(glow, Feel.num(C, "glow_alpha", 0.34) * burn * flicker), 0.25)


## A soft-edged strip with round ends from `a` to `b`, `half` either side,
## its middle `core` (a share of its width) full color.
static func _strip(canvas: CanvasItem, a: Vector2, b: Vector2, half: float, color: Color, core: float) -> void:
	if color.a <= 0.003 or half <= 0.5:
		return
	var built := strip(a, b, half, color, core)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), built[0], built[1], built[2])


## Its triangles: [indices, points, colors].
static func strip(a: Vector2, b: Vector2, half: float, color: Color, core: float) -> Array:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var length := a.distance_to(b)
	var dir := (b - a) / length if length > 0.001 else Vector2.RIGHT
	var side := dir.orthogonal()
	var clear := Color(color, 0.0)
	var cap := 5
	var stops := PackedFloat32Array()
	for i in cap + 1:
		stops.append(-half * cos(PI * 0.5 * i / cap))
	for i in range(cap, -1, -1):
		stops.append(length + half * cos(PI * 0.5 * i / cap))
	for i in stops.size():
		var s := stops[i]
		var past := maxf(maxf(-s, s - length), 0.0)
		var wide := sqrt(maxf(0.0, half * half - past * past))
		var at := a + dir * s
		points.append_array([at + side * wide, at + side * wide * core, at - side * wide * core, at - side * wide])
		colors.append_array([clear, color, color, clear])
		if i == 0:
			continue
		var base := (i - 1) * 4
		for j in 3:
			indices.append_array([base + j, base + j + 1, base + j + 4, base + j + 1, base + j + 5, base + j + 4])
	return [indices, points, colors]


func _draw() -> void:
	var built := build()
	if (built[0] as PackedInt32Array).is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), built[0], built[1], built[2], built[3])


## Every flame as quads for the shader: [indices, points, colors, uvs].
## Lines first (each one's tongues far to near, then the ball at its
## front), then the loose balls, then the jets over them all. Flames that
## belong together (a line's tongues, a jet's puffs) melt into one fire
## (_melt).
func build() -> Array:
	var mesh := [PackedInt32Array(), PackedVector2Array(), PackedColorArray(), PackedVector2Array()]
	var catch_seconds := maxf(0.01, Feel.num(C, "catch_seconds", 0.16))
	var flare := Feel.num(C, "catch_flare", 0.3)
	var flare_seconds := maxf(0.01, Feel.num(C, "flare_seconds", 0.45))
	var stoke := Feel.num(C, "jet_stoke", 0.4)
	var foot := Feel.num(C, "tongue_foot", 0.12)
	for l: Dictionary in lines:
		var jet: Dictionary = l.jet
		var half := float(l.half)
		# (Tongues at about the same depth melt together; those well in front
		# of them start a new fire with its own rim, so a line running away
		# from the camera still reads as flames one behind another.)
		var group: Array = []
		var depth := half * Feel.num(C, "melt_depth", 1.1)
		var group_y := -INF
		for t: Dictionary in l.tongues:
			var hot := heat_of(l, t)
			if hot <= 0.0:
				continue
			if not group.is_empty() and float(t.base.y) - group_y > depth:
				_melt(mesh, group)
				group = []
			if group.is_empty():
				group_y = float(t.base.y)
			var since := float(l.age) - float(t.lit)
			var grow := Ease.out_back(clampf(since / catch_seconds, 0.0, 1.0))
			var flared := 1.0 + flare * pow(1.0 - clampf(since / flare_seconds, 0.0, 1.0), 2.0)
			var breath := 1.0 + 0.1 * sin(float(l.age) * float(t.pace) + float(t.beat))
			var base: Vector2 = t.base
			var stoked := 1.0 + stoke * float(jet.power) * clampf(1.0 - base.distance_to(jet.to) / (half * 2.5), 0.0, 1.0)
			var tall := float(t.tall) * grow * flared * breath * stoked * (0.45 + 0.55 * hot)
			var wide := float(t.wide) * (0.7 + 0.3 * grow) * (0.6 + 0.4 * hot) * sqrt(stoked)
			group.append([base + Vector2(-wide * 0.5, -tall), base + Vector2(wide * 0.5, -tall),
				base + Vector2(wide * 0.5, tall * foot), base + Vector2(-wide * 0.5, tall * foot), 0.0, float(t.place), hot])
		# The ball of fire rolling at its front as it catches.
		var run := float(l.age) / float(l.reveal)
		if run < 1.0:
			var at: Vector2 = (l.from as Vector2).lerp(l.to, front_of(l))
			var size := half * Feel.num(C, "front_size", 2.6) * (0.7 + 0.3 * sin(run * PI))
			group.append(_ball_quad(at - Vector2(0, size * 0.3), size, float(l.place), 1.0 - run * run * 0.5))
		_melt(mesh, group)
	for b: Dictionary in balls:
		var k := float(b.age) / float(b.life)
		var size := float(b.size) * (0.55 + 0.45 * Ease.out_cubic(k))
		_melt(mesh, [_ball_quad(b.at + (b.drift as Vector2) * Ease.out_cubic(k), size, float(b.place), 1.0 - k * k)])
	for l: Dictionary in lines:
		var jet: Dictionary = l.jet
		_melt(mesh, jet_quads(jet.from, jet.to, float(l.half) * Feel.num(C, "jet_wide", 1.15), float(jet.place), float(jet.power), _clock))
	for g: Dictionary in gouts:
		var reach := Ease.out_cubic(clampf(float(g.age) / maxf(0.01, Feel.num(C, "gout_reach_seconds", 0.06)), 0.0, 1.0))
		_melt(mesh, jet_quads(g.from, (g.from as Vector2).lerp(g.to, reach), float(g.wide) * 0.5, float(g.place), float(g.power), _clock))
	return mesh


## A jet from `from` to `to`, `half` pixels either side at its far end: a
## cone of fire (its last bit breaks up, so it is drawn a little past
## where it lands) with puffs of fire streaming down it, small at the
## mouth and swelling as they go, each cooling away as it gets there.
static func jet_quads(from: Vector2, to: Vector2, half: float, place: float, power: float, clock: float) -> Array:
	var quads: Array = []
	if power <= 0.02 or from.distance_to(to) < 2.0:
		return quads
	var along := to - from
	var dir := along.normalized()
	var side := dir.orthogonal()
	var end := from + along / 0.84
	var cone := half * Feel.num(C, "jet_cone", 0.8)
	quads.append([from + side * cone, end + side * cone, end - side * cone, from - side * cone, 2.0, place, power])
	var count := Feel.count(C, "jet_puffs", 8)
	var pace := clock / maxf(0.02, Feel.num(C, "jet_puff_seconds", 0.3))
	for i in count:
		var turn := pace + float(i) / float(count)
		var k := fposmod(turn, 1.0)
		# (Each puff its own wobble off the jet's middle, a new one every time round.)
		var own := fposmod(sin(floorf(turn) * 12.9898 + float(i) * 78.233 + place * 37.719) * 43758.5453, 1.0)
		var size := half * 2.0 * (0.3 + (0.7 + 0.4 * own) * pow(k, 0.85))
		var at := from + along * k + side * (own - 0.5) * half * 1.3 * k
		var hot := power * (1.0 - pow(k, 3.0) * 0.75)
		var puff := _ball_quad(at, size, fposmod(place + own, 1.0), hot)
		if not puff.is_empty():
			quads.append(puff)
	return quads


## A ball's quad (empty if it has burned out).
static func _ball_quad(at: Vector2, size: float, place: float, hot: float) -> Array:
	if hot <= 0.0 or size < 1.0:
		return []
	var r := size * 0.5
	return [at + Vector2(-r, -r), at + Vector2(r, -r), at + Vector2(r, r), at + Vector2(-r, r), 4.0, place, hot]


## Adds a group of quads ([four corners clockwise from the top left, shape:
## 0 a tongue, 2 a jet, 4 a ball; its place in the noise; how hot]) to the
## mesh. More than one are drawn band by band: all of them whole, then all
## of them from the outer band in (no rim), from the middle band in, the
## inner, and the core, so where they overlap the hotter band always shows
## and they read as one fire with one rim round it.
static func _melt(mesh: Array, group: Array) -> void:
	var indices: PackedInt32Array = mesh[0]
	var points: PackedVector2Array = mesh[1]
	var colors: PackedColorArray = mesh[2]
	var uvs: PackedVector2Array = mesh[3]
	var passes := 5 if group.size() > 1 else 1
	for band in passes:
		for q: Array in group:
			if q.is_empty():
				continue
			var base := points.size()
			points.append_array([q[0], q[1], q[2], q[3]])
			var own := Color(float(q[5]), clampf(float(q[6]), 0.0, 1.0), band / 4.0, 1.0)
			colors.append_array([own, own, own, own])
			var shape := float(q[4])
			uvs.append_array([Vector2(shape, 0.0), Vector2(shape + 1.0, 0.0), Vector2(shape + 1.0, 1.0), Vector2(shape, 1.0)])
			indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	mesh[0] = indices
	mesh[1] = points
	mesh[2] = colors
	mesh[3] = uvs
