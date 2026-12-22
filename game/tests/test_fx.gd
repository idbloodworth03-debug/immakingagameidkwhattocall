extends TestCase
## Keeping big fights readable (scripts/fx/fx_layer.gd, feel.json "crowd"):
## only so many impacts and numbers at once, the biggest hits first; and how
## a blow lands (feel.json "impacts"): one chunky impact picture of the
## attack's own kind, on the target's side toward the attacker, gone in a
## blink, a number over the target's head and a shake along heavy blows.

var fx: FxLayer


func _init() -> void:
	fx = FxLayer.new(null)


func cleanup() -> void:
	fx.free()


func test_sparks_are_capped_and_favor_big_hits() -> void:
	fx.crowded = true
	var most := Feel.count("crowd", "hit_sparks_when_crowded", 6)
	for i in most:
		check(fx.allow_sparks(100 + i), "room for spark %d" % i)
	check(not fx.allow_sparks(50), "full: a smaller hit gets none")
	check(fx.allow_sparks(900), "a bigger hit takes the smallest one's place")
	check_eq(fx._sparks.size(), most, "still no more than the cap")
	fx.time += 10.0
	check(fx.allow_sparks(1), "once they fade there's room again")


func test_numbers_are_capped_and_favor_big_hits() -> void:
	fx.crowded = true
	var most := Feel.count("crowd", "numbers_when_crowded", 6)
	for i in most:
		fx.number(Vector2.ZERO, 100 + i, "hurt_enemy", false)
	check_eq(fx.numbers.size(), most, "up to the cap")
	fx.number(Vector2.ZERO, 10, "hurt_enemy", false)
	check(fx.numbers.all(func(n): return int(n.amount) >= 100), "a small hit isn't shown")
	fx.number(Vector2.ZERO, 999, "hurt_enemy", false)
	check_eq(fx.numbers.size(), most, "still at the cap")
	check(fx.numbers.any(func(n): return int(n.amount) == 999), "the big hit is shown")
	check(not fx.numbers.any(func(n): return int(n.amount) == 100), "in place of the smallest")


func test_a_quiet_hit_adds_to_a_number_but_never_makes_one() -> void:
	fx.crowded = false
	fx.numbers.clear()
	fx.number(Vector2.ZERO, 40, "hurt_enemy", false, "bear", true)
	check_eq(fx.numbers.size(), 0, "no new number from a quiet hit")
	fx.number(Vector2.ZERO, 300, "hurt_enemy", true, "bear")
	fx.numbers[0].age = 0.2
	fx.number(Vector2.ZERO, 40, "hurt_enemy", false, "bear", true)
	check_eq(fx.numbers.size(), 1, "still one number")
	check_eq(int(fx.numbers[0].amount), 340, "the quiet hit is counted in it")
	check_eq(float(fx.numbers[0].age), 0.2, "without making it pop again or stay longer")


func test_crowded_fights_use_fewer_particles() -> void:
	fx.density = 0.5
	fx.particles.clear()
	fx.burst("puff", Vector2.ZERO, 10, 100.0, 0.5, 5.0, [Color.WHITE])
	check_eq(fx.particles.size(), 5, "half the particles")


## A field (built by hand: not in the scene tree), with a bear and a boar
## squaring up.
func _field() -> Dictionary:
	var field := BattleField.new()
	field.size = Vector2(720, 1080)
	field._ready()
	var sim := BattleSim.new([{}, {}], 1)
	field.sim = sim
	field.blend = 1.0
	var bear: BattleSim.Fighter = sim.spawn(0, "brown_bear", 8 * BattleSim.TILE, 11 * BattleSim.TILE)[0]
	var boar: BattleSim.Fighter = sim.spawn(1, "wild_boar", 8 * BattleSim.TILE, 9 * BattleSim.TILE)[0]
	field._process(1.0 / 60.0)
	return {"field": field, "bear": bear, "boar": boar}


func test_hits_show_when_the_strike_lands() -> void:
	var made := _field()
	var field: BattleField = made.field
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	var target := field.view_for_uid(boar.uid)
	var hit := {"type": "hit", "from": bear.uid, "to": boar.uid, "x": boar.x, "y": boar.y, "fx": bear.x, "fy": bear.y,
		"amount": 100, "dealt": 100, "ranged": false}
	field.add_events([hit])
	var windup := field.view_for_uid(bear.uid).windup_seconds()
	check(windup > 0.1, "the bear winds up first (%.2f s)" % windup)
	check(target.flash == 0.0 and target.pending_damage == 100, "nothing shows on the boar yet, and its bar holds")
	var waited := 0.0
	while target.flash == 0.0 and waited < 2.0:
		field._process(1.0 / 60.0)
		waited += 1.0 / 60.0
	check(absf(waited - windup) < 0.05, "it lands on the strike (%.2f s for a %.2f s wind-up)" % [waited, windup])
	check_eq(target.pending_damage, 0, "and the bar drops then")
	field.free()


func test_the_yetis_pound_rings_out_in_ice() -> void:
	# The pound: a layered ice blast (core, glow, shockwave, shards, cracks)
	# over the frost patch it leaves; a frozen animal gets a smaller one.
	var made := _field()
	var field: BattleField = made.field
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	field.add_events([
		{"type": "pound", "uid": bear.uid, "x": bear.x, "y": bear.y, "radius": 2000},
		{"type": "frost", "uid": bear.uid, "x": bear.x, "y": bear.y, "radius": 2200, "seconds": 5.0},
	])
	field._process(1.0 / 60.0)
	var blasts: Array = field.fx.effects.filter(func(f: Dictionary) -> bool: return f.kind == "ice_blast")
	check_eq(blasts.size(), 1, "one ice blast")
	if blasts.size() == 1:
		var blast: Dictionary = blasts[0]
		check(int(blast.get("shards", 0)) >= 6 and int(blast.get("cracks", 0)) >= 3, "with ice shards and frost cracks (%d, %d)" % [int(blast.get("shards", 0)), int(blast.get("cracks", 0))])
		check(float(blast.radius) > 2000.0 * field._scale(), "reaching past the pound's radius")
		check(blast.has("dark") and blast.has("core"), "in the ice colors")
	check(not field.fx.effects.filter(func(f: Dictionary) -> bool: return f.kind == "frost_patch").is_empty(), "the frost patch stays behind")
	check(field._trauma > 0.0, "and the field shakes")
	for i in 80:
		field._process(1.0 / 60.0)
	check(field.fx.effects.filter(func(f: Dictionary) -> bool: return f.kind == "ice_blast").is_empty(), "the blast melts away within a second and a half")
	field.add_events([{"type": "freeze", "uid": boar.uid, "x": boar.x, "y": boar.y}])
	field._process(1.0 / 60.0)
	var small: Array = field.fx.effects.filter(func(f: Dictionary) -> bool: return f.kind == "ice_blast")
	check(small.size() == 1 and float(small[0].radius) < 2000.0 * field._scale(), "a frozen animal gets a smaller burst")
	field.free()


func test_a_knockout_waits_for_its_hit() -> void:
	var made := _field()
	var field: BattleField = made.field
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	var target := field.view_for_uid(boar.uid)
	boar.alive = false
	field.add_events([
		{"type": "hit", "from": bear.uid, "to": boar.uid, "x": boar.x, "y": boar.y, "fx": bear.x, "fy": bear.y, "amount": 900, "dealt": 900, "ranged": false},
		{"type": "death", "uid": boar.uid, "kind": "unit", "team": 1, "x": boar.x, "y": boar.y},
	])
	field._process(1.0 / 60.0)
	check(target.defeat < 0.0, "no poof before the blow lands")
	for i in 60:
		field._process(1.0 / 60.0)
	check(target.defeat >= 0.0, "then it's knocked out")
	check(field.view_for_uid(bear.uid)._smug_until > field.now(), "and the bear looks smug")
	field.free()


func test_the_last_knockout_gets_a_close_up() -> void:
	var made := _field()
	var field: BattleField = made.field
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	boar.alive = false
	field.add_events([
		{"type": "hit", "from": bear.uid, "to": boar.uid, "x": boar.x, "y": boar.y, "fx": bear.x, "fy": bear.y, "amount": 900, "dealt": 900, "ranged": false},
		{"type": "death", "uid": boar.uid, "kind": "unit", "team": 1, "x": boar.x, "y": boar.y},
	])
	var wait := field.finish_fight(0)
	check(wait > 0.5, "the score waits for the slow-motion knockout (%.2f s)" % wait)
	check(field.is_celebrating(), "the camera pushes in on it")
	check(field.view_for_uid(bear.uid).is_celebrating(field.now() + 5.0) == false, "the winner's celebration doesn't last forever")
	field.free()


## Slow frames (a phone hitching while pictures load, or a slow browser)
## must not make an animal's bounce blow up: it stays its own shape.
func test_slow_frames_keep_animals_in_shape() -> void:
	var made := _field()
	var field: BattleField = made.field
	var view := field.view_for_uid(made.boar.uid)
	for frame_seconds in [1.0 / 9.0, 0.2, 0.35]:
		view.hurt(Vector2(0, 1), true)
		for i in 40:
			field._process(frame_seconds)
			check(absf(view.squash) < 1.0, "%.0f frames a second: its squash stays small (%.2f)" % [1.0 / frame_seconds, view.squash])
			check(view.body.scale.y < 3.0 and view.body.scale.x > 0.2, "%.0f frames a second: no strips or lines (%.2f x %.2f)" % [1.0 / frame_seconds, view.body.scale.x, view.body.scale.y])
	field.free()


## Every attack style's ability moments have an element look (feel.json
## "elements").
func test_every_attack_style_has_an_element_look() -> void:
	var elements: Dictionary = GameData.feel.get("elements", {})
	var by_style: Dictionary = elements.get("style_elements", {})
	for id in GameData.styles:
		if not GameData.styles[id] is Dictionary:
			continue  # the file's note
		var kind := String(GameData.styles[id].get("kind", ""))
		check(by_style.has(kind), "%s's %s has an element" % [id, kind])
		var el: Dictionary = elements.get(String(by_style.get(kind, "")), {})
		check(el.has("core") and el.has("glow") and el.has("dark") and el.has("bits"), "%s's element has its colors and bits" % kind)


## An impact bursts in layers (a blast: core, glow, ring, the element's
## bits) and leaves a fade on the ground; a Mythic's big one has two rings,
## more bits and shakes the field.
func test_an_impact_bursts_in_layers_and_leaves_a_mark() -> void:
	var made := _field()
	var field: BattleField = made.field
	var small: Dictionary = field._blast("fire", Vector2(300, 400), 60.0, false)
	check_eq(String(small.get("kind", "")), "blast", "a blast")
	check(small.has("core") and small.has("dark") and String(small.get("bits", "")) == "flame", "in fire's look: core, dark edge, flames")
	check_eq(int(small.get("rings", 0)), 1, "one shockwave ring")
	var big: Dictionary = field._blast("water", Vector2(300, 500), 80.0, true)
	check(int(big.get("rings", 0)) >= 2 and int(big.get("count", 0)) > int(small.get("count", 0)), "a Mythic's big one: two rings and more bits")
	check(field._trauma > 0.0, "and it shakes the field")
	check(not field.fx.effects.filter(func(f: Dictionary) -> bool: return f.kind == "linger").is_empty(), "the fade stays on the ground")
	for i in 130:
		field._process(1.0 / 60.0)
	check(field.fx.effects.filter(func(f: Dictionary) -> bool: return f.kind == "blast").is_empty(), "the bursts are gone within two seconds")
	field.free()


## A blow from `from` landing on `to` now (the field's _land), `amount`
## of damage, struck with an attack of `style` ("": the attacker's own).
func _land(field: BattleField, from: BattleSim.Fighter, to: BattleSim.Fighter, amount: int, style := "") -> void:
	var e := {"type": "hit", "from": from.uid, "to": to.uid, "x": to.x, "y": to.y, "fx": from.x, "fy": from.y,
		"amount": amount, "dealt": amount, "ranged": false}
	var hit := {"at": field.now(), "e": e, "target": field.view_for_uid(to.uid), "attacker": field.view_for_uid(from.uid),
		"after": [], "sim_at": field.now(), "read": true, "max_hp": to.max_hp}
	if style != "":
		hit.style = style
	field._land(hit)


func _cells(field: BattleField) -> Array:
	return field.fx.impacts.map(func(im): return String(im.cell))


## Each attack style shows its own kind of impact (feel.json "impacts"):
## claws rake, jaws bite, heavy blows burst with dust on the ground, thrown
## things land as a twinkle and puffs, spit splats, anything else a pow.
func test_each_attack_style_gets_its_own_impact() -> void:
	var want := {"swipe": "claw", "rake": "claw", "dive": "claw", "bite": "bite", "pounce_bite": "bite",
		"stomp": "heavy", "slam": "heavy", "charge": "heavy", "pound": "heavy", "handstand": "heavy",
		"throw": "shot", "lob": "shot", "spit": "splat", "fire_blast": "fire", "no_such_style": "pow"}
	for style in want:
		check_eq(BattleField.impact_look_for(style), want[style], "a %s" % style)
	# Every animal's attacks have a look, and every look a picture (but a
	# breath of fire, which is its own: fx/flames.gd, test_flames.gd).
	var cells: Dictionary = GameData.feel.get("impacts", {}).get("cells", {})
	for id in GameData.cards:
		if not UnitSprites.has(id):
			continue
		for anim in ["attack", "attack2"]:
			var look := BattleField.impact_look_for(UnitSprites.attack_style(id, anim))
			var own_fire := look == "fire" and String(cells.get(look, "?")) == ""
			check(cells.has(look) and (own_fire or FxLayer.impact_texture(String(cells.get(look, ""))) != null), "%s's %s has a picture (%s)" % [id, anim, look])
	check(FxLayer.impact_texture("puff") != null, "and the dust puff")
	# In a fight: the Bear's swipe rakes, a stomp bursts with dust at the
	# target's feet, a throw twinkles, a spit splats.
	var made := _field()
	var field: BattleField = made.field
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	field.fx.particles.clear()  # (the two hopping in)
	_land(field, bear, boar, 1)
	check_eq(_cells(field), ["claw"], "the Bear's swipe: a claw, and nothing else")
	field.fx.impacts.clear()
	_land(field, bear, boar, 1, "stomp")
	var cells_now := _cells(field)
	var puffs := cells_now.count("puff")
	check(cells_now.has("pow") and puffs >= 3 and puffs <= 5, "a stomp: a pow and 3 to 5 dust puffs (%s)" % [cells_now])
	var feet := field.view_for_uid(boar.uid).position
	for im in field.fx.impacts:
		if im.cell == "puff":
			check(absf((im.at as Vector2).y - feet.y) < 6.0, "its puffs on the ground at the feet")
	field.fx.impacts.clear()
	_land(field, bear, boar, 1, "throw")
	cells_now = _cells(field)
	check(cells_now.has("twinkle") and cells_now.has("puff") and not cells_now.has("pow"), "a throw: a twinkle and puffs (%s)" % [cells_now])
	field.fx.impacts.clear()
	_land(field, bear, boar, 1, "spit")
	check_eq(_cells(field), ["splat"], "a spit: a splat")
	# None of it is the old see-through drawing: no glow, flash, rings,
	# arcs or slashes, no particles.
	check(field.fx.effects.is_empty(), "no see-through effects (%d)" % field.fx.effects.size())
	check(field.fx.particles.is_empty(), "no sparks or blobs (%d)" % field.fx.particles.size())
	field.free()


## An impact shows on the contact frame, pops (0.7, 1.12, 1.0), holds, then
## shrinks and fades: about 150 ms on the screen at the fights' speed.
func test_an_impact_pops_holds_and_fades_in_a_blink() -> void:
	var made := _field()
	var field: BattleField = made.field
	_land(field, made.bear, made.boar, 1)
	check_eq(field.fx.impacts.size(), 1, "one picture")
	if field.fx.impacts.size() != 1:
		field.free()
		return
	var im: Dictionary = field.fx.impacts[0]
	var step := 1.0 / 60.0 * BattleField.fight_speed()  # one frame of the screen
	var looks := []
	for i in 60:
		field.fx._process_fx(step)
		var look := FxLayer.impact_look(im)
		if not field.fx.impacts.any(func(x): return is_same(x, im)) or look.y <= 0.01:
			break
		looks.append(look)
	var scales := looks.map(func(l: Vector2) -> String: return "%.2f" % l.x)
	check(looks.size() >= 5, "it shows for a few frames (%d)" % looks.size())
	if looks.size() >= 5:
		check(absf(looks[0].x - 0.7) < 0.01 and looks[0].y == 1.0, "on the contact frame: at 0.7, solid (%s)" % [scales])
		check(absf(looks[1].x - 1.12) < 0.02, "the next frame: overshoots to 1.12")
		check(absf(looks[2].x - 1.0) < 0.01 and absf(looks[3].x - 1.0) < 0.01 and looks[3].y == 1.0, "then holds two frames at full size")
		check(looks[4].y < 1.0 and looks[-1].x < looks[3].x, "then shrinks and fades")
	var ms := looks.size() * 1000.0 / 60.0
	check(ms >= 130.0 and ms <= 170.0, "gone in about 150 ms of screen time (%.0f ms, %d frames)" % [ms, looks.size()])
	field.free()


## The picture sits on the target, on its side toward the attacker, over
## it: never on the striker, even standing right up against it.
func test_an_impact_sits_on_the_target_toward_the_attacker() -> void:
	var made := _field()
	var field: BattleField = made.field
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	var striker := field.view_for_uid(bear.uid)
	var target := field.view_for_uid(boar.uid)
	for gap in [2.0, 1.0, 0.4, 0.1]:
		bear.y = boar.y + int(gap * BattleSim.TILE)
		field._process(1.0 / 60.0)
		field.fx.impacts.clear()
		_land(field, bear, boar, 1)
		if field.fx.impacts.is_empty():
			check(false, "an impact at %.1f tiles" % gap)
			continue
		var spot: Vector2 = field.fx.impacts[0].at
		var middle := target.middle()
		var from := striker.middle()
		check(spot.distance_to(middle) < spot.distance_to(from), "%.1f tiles apart: nearer the target than the striker" % gap)
		if from.distance_to(middle) > 4.0:
			check((spot - middle).dot(from - middle) > 0.0, "%.1f tiles apart: on the target's side toward the striker" % gap)
	# Far apart: right at the target's surface (most of the way to its edge).
	bear.y = boar.y + 3 * BattleSim.TILE
	field._process(1.0 / 60.0)
	field.fx.impacts.clear()
	_land(field, bear, boar, 1)
	var off: float = (field.fx.impacts[0].at as Vector2).distance_to(target.middle())
	var half := field.height_on_screen(target) * 0.5
	check(off > half * 0.5 and off <= half, "out at its surface (%.1f of %.1f pixels)" % [off, half])
	field.free()


## A busy spot (a dozen animals, twenty blows): each blow is one picture,
## drawn in a batch per kind of picture, with no see-through layers and no
## particles; and never more than the cap on screen.
func test_a_busy_spot_draws_little() -> void:
	var made := _field()
	var field: BattleField = made.field
	var sim: BattleSim = field.sim
	var fighters: Array = [made.bear, made.boar]
	for i in 5:
		fighters.append(sim.spawn(0, "brown_bear", (7 + i % 3) * BattleSim.TILE, 11 * BattleSim.TILE)[0])
		fighters.append(sim.spawn(1, "wild_boar", (7 + i % 3) * BattleSim.TILE, 10 * BattleSim.TILE)[0])
	field._process(1.0 / 60.0)
	field.fx.particles.clear()
	var styles := ["", "bite", "stomp", "throw", "spit"]
	for i in 20:
		var a: BattleSim.Fighter = fighters[(i * 2) % fighters.size()]
		var b: BattleSim.Fighter = fighters[(i * 2 + 1) % fighters.size()]
		# Every other one strong, so the busy spot doesn't quiet them all.
		_land(field, a, b, b.max_hp / 3 if i % 2 == 0 else 1, styles[i % styles.size()])
	var most := Feel.count("impacts", "max_on_screen", 24)
	check(not field.fx.impacts.is_empty() and field.fx.impacts.size() <= most, "some pictures, at most %d (%d)" % [most, field.fx.impacts.size()])
	check(field.fx.impact_batches() <= FxLayer.IMPACT_CELLS.size(), "drawn in a batch per kind of picture (%d batches for %d pictures)" % [field.fx.impact_batches(), field.fx.impacts.size()])
	var see_through := field.fx.effects.filter(func(f): return String(f.kind) in ["blast", "ring", "flash", "linger", "sweep", "slash", "chomp", "dust", "feathers"])
	check(see_through.is_empty(), "no glow, flash, rings, stains, arcs or slashes (%d)" % see_through.size())
	check(field.fx.particles.is_empty(), "no sparks or coloured blobs (%d)" % field.fx.particles.size())
	field.fx.crowded = true
	for i in 40:
		_land(field, fighters[i % fighters.size()], fighters[(i + 1) % fighters.size()], 900, "stomp")
	check(field.fx.impacts.size() <= Feel.count("impacts", "max_when_crowded", 14), "a crowded fight keeps fewer (%d)" % field.fx.impacts.size())
	field.free()


## Heavy blows shake the field along the blow, in a straight line with
## their strength and never under a pixel; ordinary hits don't shake it.
func test_heavy_blows_shake_along_the_blow() -> void:
	var made := _field()
	var field: BattleField = made.field
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	_land(field, bear, boar, 1)
	check(field._blow == 0.0 and field._trauma == 0.0, "an ordinary hit doesn't shake")
	_land(field, bear, boar, boar.max_hp)
	check(field._blow > 0.0, "a big hit shakes")
	var along := Vector2(boar.x - bear.x, (boar.y - bear.y) * 0.6).normalized()  # the blow, on the screen
	check(field._blow_dir.distance_to(along) < 0.01, "along the blow (%s, %s)" % [field._blow_dir, along])
	var kick := field._shake_offset(0.0)
	check(kick.dot(along) >= Feel.num("combat", "shake_min_pixels", 1.0) - 0.001, "at least a pixel (%.2f)" % kick.dot(along))
	field._blow = 0.2
	field._blow_age = 0.0
	var one := field._shake_offset(0.0).dot(along)
	field._blow = 0.4
	field._blow_age = 0.0
	var two := field._shake_offset(0.0).dot(along)
	check(absf(two - 2.0 * one) < 0.01, "twice the strength, twice as far (%.2f, %.2f)" % [one, two])
	field._blow = 0.0
	field._trauma = 0.05  # a rumble under a pixel doesn't show
	check(field._shake_offset(0.0) == Vector2.ZERO, "a rumble under a pixel stays still")
	field.free()


## A damage number pops over the hurt animal's head, never on its body,
## big and bold; health bars reuse their boxes.
func test_numbers_pop_over_the_head() -> void:
	var made := _field()
	var field: BattleField = made.field
	var boar: BattleSim.Fighter = made.boar
	field.fx.numbers.clear()
	_land(field, made.bear, boar, boar.max_hp / 2)
	check_eq(field.fx.numbers.size(), 1, "a strong hit gets a number")
	if not field.fx.numbers.is_empty():
		var target := field.view_for_uid(boar.uid)
		var top := target.position.y + target.head().y
		check(float(field.fx.numbers[0].at.y) < top - 10.0, "over its head (%.0f, its head's top at %.0f)" % [float(field.fx.numbers[0].at.y), top])
	check(Feel.num("combat", "number_big_size", 0.0) >= 20.0, "big enough to read")
	var box := field.fx._box(FxLayer.Bar.OWN, 0.62, 5)
	check(box == field.fx._box(FxLayer.Bar.OWN, 0.6, 5), "a bar's box is made once and reused")
	check(field.fx._boxes.keys().all(func(k): return k is int), "found by a number, not by text")
	field.free()
