extends TestCase
## How an animal drawn as a 3D model plays in a fight (scripts/fx/unit_view.gd,
## feel.json combat model_*): its own clip carries its swing, so the sprite's
## 2D pull, lunge, stretch and lean never go on top of it; a hit gives it a
## warm glow and a small squash, never a white cut-out; nothing freezes the
## whole field for a hit.


## A field built by hand, with a bear and a boar squaring up; `modeled`:
## their views are drawn as 3D models (no ModelStage needed to lay them out).
func _field(modeled: bool) -> Dictionary:
	var field := BattleField.new()
	field.size = Vector2(720, 1080)
	field._ready()
	var sim := BattleSim.new([{}, {}], 1)
	field.sim = sim
	field.blend = 1.0
	var bear: BattleSim.Fighter = sim.spawn(0, "brown_bear", 8 * BattleSim.TILE, 11 * BattleSim.TILE)[0]
	var boar: BattleSim.Fighter = sim.spawn(1, "wild_boar", 8 * BattleSim.TILE, 9 * BattleSim.TILE)[0]
	field._process(1.0 / 60.0)
	for uid in [bear.uid, boar.uid]:
		field.view_for_uid(uid).modeled = modeled
	# Past the views' pop-in.
	for i in 90:
		field._process(1.0 / 60.0)
	return {"field": field, "bear": bear, "boar": boar}


func _hit(made: Dictionary, amount: int) -> void:
	var bear: BattleSim.Fighter = made.bear
	var boar: BattleSim.Fighter = made.boar
	made.field.add_events([{"type": "hit", "from": bear.uid, "to": boar.uid, "x": boar.x, "y": boar.y,
		"fx": bear.x, "fy": bear.y, "amount": amount, "dealt": amount, "ranged": false}])


func test_a_models_swing_gets_no_2d_layer_on_top() -> void:
	var made := _field(true)
	var field: BattleField = made.field
	var bear := field.view_for_uid(made.bear.uid)
	_hit(made, 10)
	var worst_step := 0.0
	var worst_scale := 0.0
	var worst_rot := 0.0
	var last_offset := bear.m_offset
	var swung := false
	for i in 120:
		field._process(1.0 / 60.0)
		if bear.m_anim in UnitView.ATTACK_ANIMS:
			swung = true
		worst_step = maxf(worst_step, bear.m_offset.distance_to(last_offset))
		worst_scale = maxf(worst_scale, maxf(absf(bear.m_scale.x - 1.0), absf(bear.m_scale.y - 1.0)))
		worst_rot = maxf(worst_rot, absf(bear.m_rot))
		last_offset = bear.m_offset
	check(swung, "the bear swings")
	check(worst_step < 1.0, "its model is never shoved on the screen by the swing (%.2f px at most a frame)" % worst_step)
	check(worst_scale < 0.03, "nor squashed or stretched by it (%.3f at most)" % worst_scale)
	check(worst_rot < 0.01, "nor tilted in the screen's plane (%.2f degrees)" % worst_rot)
	field.free()


func test_a_hit_model_glows_warm_and_squashes_a_little() -> void:
	var made := _field(true)
	var field: BattleField = made.field
	var boar := field.view_for_uid(made.boar.uid)
	_hit(made, 10)
	var flash := 0.0
	var lowest := 1.0
	for i in 120:
		field._process(1.0 / 60.0)
		flash = maxf(flash, boar.m_flash)
		lowest = minf(lowest, boar.m_scale.y)
	check(flash > 0.0, "the boar flashes when the blow lands (%.2f)" % flash)
	check(flash <= Feel.num("combat", "model_flash_big", 0.6) + 0.001, "never more than a big hit's glow, never white (%.2f)" % flash)
	check(lowest >= 0.9, "a small squash, not a flattening (%.2f of its height at the lowest)" % lowest)
	check_eq(boar.m_rot, 0.0, "and no flinch in the screen's plane")
	field.free()


func test_a_sprite_still_gets_the_whole_2d_act() -> void:
	var made := _field(false)
	var field: BattleField = made.field
	var boar := field.view_for_uid(made.boar.uid)
	_hit(made, 10)
	var flash := 0.0
	for i in 120:
		field._process(1.0 / 60.0)
		flash = maxf(flash, boar.flash)
	check(flash > 0.8, "a sprite still flashes white when hit (%.2f)" % flash)
	field.free()


func test_no_hit_freezes_the_whole_field() -> void:
	var made := _field(true)
	var field: BattleField = made.field
	# A blow worth far more than big_hit_pct of the boar's health.
	_hit(made, 100000)
	var frozen := 0
	for i in 120:
		field._process(1.0 / 60.0)
		if field.is_frozen():
			frozen += 1
	check_eq(frozen, 0, "the fight never stops for a hit")
	field.free()
