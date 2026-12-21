extends TestCase
## The weight of a fight (feel.json "combat" model_rock_* and hit_pause_*,
## "movement" lean_*, "trails", "springs", "shots"): a hit 3D animal rocks
## away from the blow about its feet and settles; a strong blow holds the
## two animals in it for a few frames, never the field; a strike's fast
## limbs leave a ribbon in the air; tails and ears ride on springs; a shot
## trails a soft streak and stretches along its flight.

var _made: Array = []


func _host() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_child(tree.root.get_child_count() - 1)


func cleanup() -> void:
	for node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()


## A field built by hand with a bear (yours, below) squaring up to a boar
## (above it), and a second boar far off to the side. `modeled`: their views
## count as 3D models. `staged`: the field is in the tree with real models
## on a ModelStage (bones to follow).
func _field(staged := false) -> Dictionary:
	var field := BattleField.new()
	field.size = Vector2(720, 1080)
	field.use_models = staged
	_made.append(field)
	if staged:
		_host().add_child(field)
	else:
		field._ready()
	var sim := BattleSim.new([{}, {}], 1)
	field.sim = sim
	field.blend = 1.0
	var bear: BattleSim.Fighter = sim.spawn(0, "brown_bear", 8 * BattleSim.TILE, 11 * BattleSim.TILE)[0]
	var boar: BattleSim.Fighter = sim.spawn(1, "wild_boar", 8 * BattleSim.TILE, 9 * BattleSim.TILE)[0]
	var far: BattleSim.Fighter = sim.spawn(1, "wild_boar", 3 * BattleSim.TILE, 4 * BattleSim.TILE)[0]
	field._process(1.0 / 60.0)
	if not staged:
		for uid in [bear.uid, boar.uid, far.uid]:
			field.view_for_uid(uid).modeled = true
	# Past the views' pop-in.
	for i in 90:
		field._process(1.0 / 60.0)
	return {"field": field, "bear": bear, "boar": boar, "far": far}


func _hit(made: Dictionary, amount: int, ranged := false) -> void:
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	made.field.add_events([{"type": "hit", "from": bear.uid, "to": boar.uid, "x": boar.x, "y": boar.y,
		"fx": bear.x, "fy": bear.y, "amount": amount, "dealt": amount, "ranged": ranged}])


func test_a_hit_model_rocks_away_from_the_blow_and_settles() -> void:
	var made := _field()
	var field: BattleField = made.field
	var boar := field.view_for_uid(made.boar.uid)
	check(boar.m_tilt.length() < 0.2, "it stands straight before the blow (%.2f degrees)" % boar.m_tilt.length())
	_hit(made, 10)
	var most := Vector2.ZERO
	for i in 150:
		field._process(1.0 / 60.0)
		if boar.m_tilt.length() > most.length():
			most = boar.m_tilt
	var limit := Feel.num("combat", "model_rock_max_degrees", 20.0) + Feel.num("movement", "lean_max_degrees", 7.0)
	check(most.length() > 1.0, "the boar rocks when the blow lands (%.1f degrees at the most)" % most.length())
	check(most.length() <= limit + 0.01, "never past its limit (%.1f of %.1f)" % [most.length(), limit])
	# The bear is below it on the screen: the blow goes up the screen.
	check(most.normalized().dot(Vector2.UP) > 0.8, "away from the blow (%.2f, %.2f)" % [most.x, most.y])
	check(boar.m_tilt.length() < 0.5, "and comes back upright (%.2f degrees left)" % boar.m_tilt.length())
	check_eq(boar.m_rot, 0.0, "with no turn in the screen's plane")
	field.free()


func test_a_harder_blow_rocks_it_further() -> void:
	var peaks := []
	for amount in [10, 100000]:
		var made := _field()
		var field: BattleField = made.field
		var boar := field.view_for_uid(made.boar.uid)
		_hit(made, amount)
		var most := 0.0
		for i in 150:
			field._process(1.0 / 60.0)
			most = maxf(most, boar.m_tilt.length())
		peaks.append(most)
		field.free()
	check(peaks[1] > peaks[0] * 1.3, "a big hit rocks it further than a small one (%.1f against %.1f degrees)" % [peaks[1], peaks[0]])


func test_a_rocked_model_is_no_taller_on_the_screen() -> void:
	var made := _field()
	var field: BattleField = made.field
	var boar := field.view_for_uid(made.boar.uid)
	var room := 1.0 + Feel.num("acting", "model_stretch_max", 0.05)
	# Tipped back (away from the camera) it would show more of its height:
	# its own height gives way so it stays inside its size on the screen.
	boar.rock = Vector2(0, -Feel.num("combat", "model_rock_max_degrees", 20.0))
	boar.rock_v = Vector2.ZERO
	field._process(1.0 / 60.0)
	var back := deg_to_rad(maxf(0.0, -boar.m_tilt.y))
	var shown := boar.m_scale.y * (cos(back) + sin(back) * ModelStage.back_gain())
	check(back > 0.1, "it is tipped back (%.1f degrees)" % rad_to_deg(back))
	check(shown <= room + 0.001, "and shows no more than its height (%.3f of %.3f)" % [shown, room])
	field.free()


func test_a_big_blow_holds_the_two_animals_and_nobody_else() -> void:
	var made := _field()
	var field: BattleField = made.field
	var bear := field.view_for_uid(made.bear.uid)
	var boar := field.view_for_uid(made.boar.uid)
	var far := field.view_for_uid(made.far.uid)
	_hit(made, 100000)
	var held := {bear: 0, boar: 0, far: 0}
	var frozen := 0
	var lagged := 0.0
	for i in 150:
		field._process(1.0 / 60.0)
		for v: UnitView in held:
			if v.paused(field.now()):
				held[v] += 1
		lagged = maxf(lagged, boar._lag)
		if field.is_frozen():
			frozen += 1
	# (A step here is 1/60 of the field's second; the pause is in frames of
	# screen time, which run fight_speed times as fast.)
	var frames: Array = GameData.feel.combat.hit_pause_frames
	var want := FxLayer.frames(float(frames[2])) * 60.0
	check_eq(field.hit_pauses, 1, "one beat for the blow")
	check(absf(held[boar] - want) <= 1.5, "the boar holds for about %.1f steps (%d)" % [want, held[boar]])
	check(absf(held[bear] - want) <= 1.5, "and the bear that struck it with it (%d)" % held[bear])
	check_eq(held[far], 0, "an animal that isn't in it carries on")
	check_eq(frozen, 0, "and the field never stops")
	check(lagged > 0.0, "the held animal falls behind the fight's clock while it holds (%.3f s)" % lagged)
	check(boar._lag < 0.001, "and has caught up again after it (%.3f s behind)" % boar._lag)
	field.free()


func test_an_ordinary_hit_holds_nobody() -> void:
	var made := _field()
	var field: BattleField = made.field
	var boar := field.view_for_uid(made.boar.uid)
	_hit(made, 10)
	var held := 0
	for i in 150:
		field._process(1.0 / 60.0)
		if boar.paused(field.now()):
			held += 1
	check_eq(int((GameData.feel.combat.hit_pause_frames as Array)[0]), 0, "ordinary hits have no pause in the data")
	check_eq(held, 0, "so the boar never holds")
	check_eq(field.hit_pauses, 0, "and no beat is counted")
	field.free()


func test_a_shot_holds_its_target_but_not_the_shooter() -> void:
	var made := _field()
	var field: BattleField = made.field
	var bear := field.view_for_uid(made.bear.uid)
	var boar := field.view_for_uid(made.boar.uid)
	_hit(made, 100000, true)
	var held := {bear: 0, boar: 0}
	for i in 240:
		field._process(1.0 / 60.0)
		for v: UnitView in held:
			if v.paused(field.now()):
				held[v] += 1
	check(held[boar] > 0, "the animal the shot lands on holds (%d frames)" % held[boar])
	check_eq(held[bear], 0, "the shooter, far away, doesn't")
	field.free()


func test_a_held_animal_is_not_held_again_at_once() -> void:
	var made := _field()
	var field: BattleField = made.field
	var boar := field.view_for_uid(made.boar.uid)
	check(boar.hit_pause(0.1), "a first hold takes")
	check(not boar.hit_pause(0.1), "a second on top of it doesn't")
	for i in 20:
		field._process(1.0 / 60.0)
	check(not boar.paused(field.now()), "it has let go")
	check(not boar.hit_pause(0.1), "nor one right after it (hit_pause_cooldown)")
	for i in 60:
		field._process(1.0 / 60.0)
	check(boar.hit_pause(0.1), "but a while later one does")
	field.free()


func test_a_big_blow_punches_the_camera_in_and_lets_go() -> void:
	var made := _field()
	var field: BattleField = made.field
	_hit(made, 100000)
	var most := 0.0
	for i in 150:
		field._process(1.0 / 60.0)
		most = maxf(most, field._punch)
	check(most > 0.5, "the camera punches in on a big blow")
	check_eq(field._punch, 0.0, "and is back where it was soon after")
	check(Feel.num("combat", "punch_zoom", 0.0) <= 0.03, "by a hair (punch_zoom %.3f): a nudge, not a lurch" % Feel.num("combat", "punch_zoom", 0.0))
	field.free()


func test_a_strike_leaves_a_ribbon_and_standing_leaves_none() -> void:
	if not ModelStage.has_model("brown_bear"):
		return
	var made := _field(true)
	var field: BattleField = made.field
	var bear := field.view_for_uid(made.bear.uid)
	check(bear.modeled, "the bear is drawn as a 3D model")
	var key: Variant = field._views.find_key(bear)
	check(not field._stage.tips(key).is_empty(), "its limbs' ends are known (%d)" % field._stage.tips(key).size())
	var idle := 0.0
	for i in 30:
		field._process(1.0 / 60.0)
		idle = maxf(idle, field._trails.strength_of(key))
	check_eq(idle, 0.0, "standing, it leaves nothing in the air")
	_hit(made, 10)
	var best := 0.0
	var swung := false
	for i in 150:
		field._process(1.0 / 60.0)
		swung = swung or bear.m_anim in UnitView.ATTACK_ANIMS
		best = maxf(best, field._trails.strength_of(key))
	check(swung, "the bear swings")
	check(best > 0.3, "and its swipe leaves a ribbon (%.2f at its brightest)" % best)
	check_eq(field._trails.strength_of(key), 0.0, "which is gone again once the swing is over")
	field.free()


func test_tails_and_ears_are_on_springs_in_a_fight_only() -> void:
	if not ModelStage.has_model("lion") or not Feel.on("springs", "enabled", false):
		return
	var lion := ModelStage.new_model("lion", 1.0, true)
	check(lion.springs != null, "a lion in a fight has springs")
	if lion.springs != null:
		check(lion.springs.setting_count >= 3, "for its tail and both ears (%d parts)" % lion.springs.setting_count)
	lion.pivot.free()
	var shown := ModelStage.new_model("lion", 1.0)
	check(shown.springs == null, "one on a card or in the viewer keeps its plain animation")
	shown.pivot.free()
	for id: String in GameData.feel.springs.skip:
		if not ModelStage.has_model(id):
			continue
		var m := ModelStage.new_model(id, 1.0, true)
		check(m.springs == null, "%s has none (its tail is its body)" % id)
		m.pivot.free()


func test_a_streak_is_wide_at_its_head_and_closes_to_a_point() -> void:
	var path := PackedVector2Array()
	for i in 6:
		path.append(Vector2(i * 10.0, 0.0))
	var built := Ribbon.build(path, 8.0, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0), 0.5, 1.0)
	var indices: PackedInt32Array = built[0]
	var points: PackedVector2Array = built[1]
	var colors: PackedColorArray = built[2]
	check_eq(points.size(), 24, "four points across at each of its six steps")
	check_eq(indices.size(), 5 * 18, "six triangles between each pair")
	check(points[0].distance_to(points[3]) < 0.001, "its old end is a point")
	check(absf(points[20].distance_to(points[23]) - 8.0) < 0.001, "its head is as wide as asked (%.1f)" % points[20].distance_to(points[23]))
	check_eq(colors[20].a, 0.0, "its edges are clear")
	check(absf(colors[21].a - 0.8) < 0.001, "its middle is full strength at the head")
	check_eq(colors[1].a, 0.0, "and faded out at the old end")
	check((Ribbon.build(PackedVector2Array([Vector2.ZERO]), 8.0, Color.WHITE, Color.WHITE)[0] as PackedInt32Array).is_empty(), "one point makes no streak")


func test_a_fast_ball_stretches_along_its_flight_up_to_a_limit() -> void:
	var limit := 1.0 + Feel.num("shots", "smear_max", 0.45)
	var frame := FxLayer.frames(1.0)
	var slow := ShotLooks.smear([[Vector2.ZERO, 0.0], [Vector2(0.1, 0), frame]], Vector2(0.2, 0), frame * 2.0, 8.0)
	var fast := ShotLooks.smear([[Vector2.ZERO, 0.0], [Vector2(10, 0), frame]], Vector2(20, 0), frame * 2.0, 8.0)
	var wild := ShotLooks.smear([[Vector2.ZERO, 0.0], [Vector2(400, 0), frame]], Vector2(800, 0), frame * 2.0, 8.0)
	check(slow < 1.02, "a slow ball stays round (%.3f)" % slow)
	check(fast > slow + 0.1, "a fast one is drawn longer (%.2f)" % fast)
	check(absf(wild - limit) < 0.001, "never past smear_max (%.2f of %.2f)" % [wild, limit])
	check_eq(ShotLooks.smear([], Vector2.ZERO, 0.0, 8.0), 1.0, "one just thrown is round")


func test_a_balls_tail_keeps_the_same_time_at_any_frame_rate() -> void:
	var look := ShotLooks.look_for({})
	var keep := FxLayer.frames(float(look.get("trail", 6)))
	for fps: float in [30.0, 120.0]:
		var trail: Array = []
		var steps := int(fps)
		for i in steps:
			ShotLooks.tail_step(look, trail, Vector2(300.0 * i / steps, 0.0), i / fps)
		var kept: float = (steps - 1) / fps - float(trail[1][1])
		check(kept <= keep + 0.001, "at %d frames a second it keeps %.3f s of tail (%.3f allowed)" % [int(fps), kept, keep])
		check(trail.size() >= 2, "and always has a tail to draw (%d points)" % trail.size())


## Frames of `seconds` each, `count` of them, fed to the governor.
func _frames(seconds: float, count: int) -> void:
	for i in count:
		FrameGovernor.feed(seconds)


func test_slow_frames_step_the_3d_layer_down_and_calm_ones_bring_it_back() -> void:
	var c: Dictionary = GameData.feel.smooth
	var steps: Array = c.steps
	var window := int(c.window_frames)
	FrameGovernor.reset()
	check_eq(FrameGovernor.scale(), 1.0, "it starts at full quality")
	_frames(1.0 / 60.0, window * 30)
	check_eq(FrameGovernor.level, 0, "frames that fit leave it there")
	# A phone managing 40 frames a second at full quality.
	_frames(1.0 / 40.0, window)
	check_eq(FrameGovernor.level, 1, "a window of slow frames steps it down once")
	check(FrameGovernor.scale() < 1.0, "the 3D layer is drawn at fewer pixels (%.2f)" % FrameGovernor.scale())
	# Fewer pixels help it (45 a second now), but not enough yet.
	_frames(1.0 / 45.0, window * 20)
	check_eq(FrameGovernor.level, steps.size() - 1, "and on down while they stay slow, to its last step")
	check_eq(FrameGovernor.scale(), float(steps[-1]), "never under it")
	check(FrameGovernor.lean(), "by then the extras have gone too")
	# Frames fit again: back up a step at a time, each after a calm while.
	var raise := int(ceil(float(c.raise_after_seconds) * 60.0 / window)) * window
	_frames(1.0 / 60.0, raise - window)
	check_eq(FrameGovernor.level, steps.size() - 1, "not before frames have fitted for raise_after_seconds")
	_frames(1.0 / 60.0, window)
	check_eq(FrameGovernor.level, steps.size() - 2, "then one step back up")
	_frames(1.0 / 60.0, raise * steps.size())
	check_eq(FrameGovernor.level, 0, "and all the way with time")
	FrameGovernor.reset()


func test_a_step_that_proved_too_much_is_left_alone_for_a_while() -> void:
	var c: Dictionary = GameData.feel.smooth
	var window := int(c.window_frames)
	var raise := int(ceil(float(c.raise_after_seconds) * 60.0 / window)) * window
	FrameGovernor.reset()
	_frames(1.0 / 40.0, window)
	check_eq(FrameGovernor.level, 1, "stepped down")
	_frames(1.0 / 60.0, raise)
	check_eq(FrameGovernor.level, 0, "tried full quality again")
	_frames(1.0 / 40.0, window)
	check_eq(FrameGovernor.level, 1, "which was too much: down again")
	check(not FrameGovernor.lean(), "(fewer pixels help this phone: it hasn't given up on them)")
	var changes := FrameGovernor.changes
	_frames(1.0 / 60.0, raise * 2)
	check_eq(FrameGovernor.changes, changes, "and it doesn't flip straight back (retry_seconds)")
	_frames(1.0 / 60.0, int(float(c.retry_seconds) * 60.0) + raise)
	check_eq(FrameGovernor.level, 0, "but tries again later")
	FrameGovernor.reset()


func test_a_stall_or_a_stray_long_frame_changes_nothing() -> void:
	var c: Dictionary = GameData.feel.smooth
	var window := int(c.window_frames)
	FrameGovernor.reset()
	# A tab switch: one frame of two seconds.
	_frames(1.0 / 60.0, window / 2)
	FrameGovernor.feed(2.0)
	_frames(1.0 / 60.0, window * 2)
	# A few long frames among many good ones (a hitch, not a slow phone).
	for i in window * 4:
		FrameGovernor.feed(1.0 / 30.0 if i % 10 == 0 else 1.0 / 60.0)
	check_eq(FrameGovernor.level, 0, "full quality still")
	check_eq(FrameGovernor.changes, 0, "it never moved")
	check(not FrameGovernor.active(), "and it never acts on the tests' own clock or in a recording")
	FrameGovernor.reset()


func test_the_fields_shake_is_a_smooth_wobble_not_a_new_spot_each_frame() -> void:
	var made := _field()
	var field: BattleField = made.field
	var px := Feel.num("combat", "shake_pixels", 10.0)
	field.shake(1.0)
	var last := field._shake_offset(0.0)
	var furthest := 0.0
	var biggest_step := 0.0
	for i in 240:
		field._trauma = 1.0  # (held at full strength, to look at its path)
		var at := field._shake_offset(1.0 / 480.0)
		furthest = maxf(furthest, maxf(absf(at.x), absf(at.y)))
		biggest_step = maxf(biggest_step, at.distance_to(last))
		last = at
	check(furthest > px * 0.5, "a full shake swings the field (%.1f px of %.1f)" % [furthest, px])
	check(furthest <= px + 0.01, "never past shake_pixels")
	check(biggest_step < px * 0.5, "and moves a little at a time: the same path at any frame rate (%.2f px in a 480th of a second)" % biggest_step)
	field.free()


func test_after_a_few_swings_only_the_fast_limbs_are_followed() -> void:
	if not ModelStage.has_model("brown_bear"):
		return
	var made := _field(true)
	var field: BattleField = made.field
	var bear := field.view_for_uid(made.bear.uid)
	var key: Variant = field._views.find_key(bear)
	var all := field._stage.tips(key).size()
	var learn := Feel.count("trails", "learn_frames", 90)
	var kinds := {}
	for swing in 12:
		_hit(made, 10)
		for i in 100:
			field._process(1.0 / 60.0)
			if bear.m_anim in UnitView.ATTACK_ANIMS:
				kinds[bear.id + "/" + bear.m_anim] = true
	var learned := 0
	for kind: String in kinds:
		var known: Dictionary = SwingTrails._learned.get(kind, {})
		if int(known.get("seen", 0)) < learn:
			continue
		learned += 1
		var keep: PackedInt32Array = known.keep
		check(keep.size() >= 1, "%s: its fast limbs are known (%d of %d ends)" % [kind, keep.size(), all])
		check(keep.size() <= Feel.count("trails", "per_animal", 2) + 1, "%s: only a few are followed from then on (%d)" % [kind, keep.size()])
	check(learned >= 1, "a dozen swings are enough to learn a swing by (%d kinds seen)" % kinds.size())
	# And a swing after that still leaves its ribbon.
	_hit(made, 10)
	var best := 0.0
	for i in 100:
		field._process(1.0 / 60.0)
		best = maxf(best, field._trails.strength_of(key))
	check(best > 0.3, "a later swing still leaves a ribbon (%.2f)" % best)
	field.free()


func test_a_phone_that_fewer_pixels_dont_help_gets_its_picture_back() -> void:
	var c: Dictionary = GameData.feel.smooth
	var window := int(c.window_frames)
	FrameGovernor.reset()
	# Held to 30 frames a second whatever is drawn (a battery saver, or the
	# game's own code being the slow part).
	_frames(1.0 / 30.0, window)
	check_eq(FrameGovernor.level, 1, "slow frames step it down")
	_frames(1.0 / 30.0, window)
	check_eq(FrameGovernor.level, 0, "no faster for it: back to full quality")
	check_eq(FrameGovernor.scale(), 1.0, "the picture is whole again")
	check(FrameGovernor.lean(), "with only the extras off")
	var changes := FrameGovernor.changes
	_frames(1.0 / 30.0, window * 30)
	check_eq(FrameGovernor.changes, changes, "and it leaves the picture alone after that")
	_frames(1.0 / 30.0, int(float(c.give_up_seconds) * 30.0))
	check(FrameGovernor.changes > changes, "until much later (give_up_seconds), when it looks again")
	FrameGovernor.reset()
