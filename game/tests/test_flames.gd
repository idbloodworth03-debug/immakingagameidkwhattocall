extends TestCase
## The fights' fire (scripts/fx/flames.gd, feel.json "flames"): the Dragon's
## burning line catches behind a rolling front, burns as tongues of flame
## and goes out leaving scorched ground; its breath is a jet from its mouth;
## its ordinary attack is a breath of fire that bursts on its target.

var _made: Array = []


func cleanup() -> void:
	for node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()


func _flames() -> Flames:
	var flames := Flames.new()
	_made.append(flames)
	return flames


## A field built by hand with a Dragon (yours, below) and a boar above it.
func _field() -> Dictionary:
	var field := BattleField.new()
	field.size = Vector2(720, 1080)
	field.use_models = false
	_made.append(field)
	field._ready()
	var sim := BattleSim.new([{}, {}], 1)
	field.sim = sim
	field.blend = 1.0
	var dragon: BattleSim.Fighter = sim.spawn(0, "dragon", 8 * BattleSim.TILE, 11 * BattleSim.TILE)[0]
	var boar: BattleSim.Fighter = sim.spawn(1, "wild_boar", 8 * BattleSim.TILE, 9 * BattleSim.TILE)[0]
	for i in 90:
		field._process(1.0 / 60.0)
	return {"field": field, "dragon": dragon, "boar": boar}


func test_every_number_the_fire_reads_is_in_the_data() -> void:
	var cfg: Dictionary = GameData.feel.get("flames", {})
	var code := FileAccess.get_file_as_string("res://scripts/fx/flames.gd")
	var finder := RegEx.new()
	finder.compile("Feel\\.(?:num|count)\\(C, \"([a-z_0-9]+)\"")
	var missing: Array = []
	for found in finder.search_all(code):
		if not cfg.has(found.get_string(1)) and not missing.has(found.get_string(1)):
			missing.append(found.get_string(1))
	check_eq(missing, [], "feel.json flames has every number flames.gd reads")
	for band in ["rim", "outer", "mid", "inner", "core"]:
		check(cfg.has(band + "_color"), "the %s band's color is in the data" % band)


func test_a_line_catches_behind_its_front_and_not_all_at_once() -> void:
	var flames := _flames()
	var line := flames.line(Vector2(100, 400), Vector2(500, 400), 30.0, 3.0)
	check(line.tongues.size() >= 6, "a line of fire is many tongues of flame")
	check_eq(flames.build()[1].size() % 4, 0, "every flame is a quad")
	var reveal := float(line.reveal)
	flames.step(reveal * 0.25)
	var lit_early := 0
	for t: Dictionary in line.tongues:
		if float(t.lit) >= 0.0:
			lit_early += 1
	check(lit_early > 0 and lit_early < line.tongues.size(), "part of the way along, only the tongues behind the front have caught (%d of %d)" % [lit_early, line.tongues.size()])
	flames.step(reveal)
	var lit := 0
	for t: Dictionary in line.tongues:
		if float(t.lit) >= 0.0:
			lit += 1
	check_eq(lit, line.tongues.size(), "once the front is through, the whole line burns")


func test_a_line_burns_goes_out_and_leaves_scorched_ground_for_a_while() -> void:
	var flames := _flames()
	var line := flames.line(Vector2(100, 400), Vector2(500, 400), 30.0, 3.0)
	for i in 90:
		flames.step(1.0 / 60.0)
	var burning := 0
	for t: Dictionary in line.tongues:
		if Flames.heat_of(line, t) > 0.5:
			burning += 1
	check(burning >= line.tongues.size() - 1, "half way through, the line burns along its whole length")
	for i in 100:
		flames.step(1.0 / 60.0)
	var left := 0
	for t: Dictionary in line.tongues:
		if Flames.heat_of(line, t) > 0.0:
			left += 1
	check_eq(left, 0, "when its time is up every tongue is out")
	check_eq(flames.lines.size(), 1, "the scorched ground stays a while after the fire is out")
	for i in int(Feel.num("flames", "scorch_seconds", 1.6) * 60.0) + 10:
		flames.step(1.0 / 60.0)
	check_eq(flames.lines.size(), 0, "and then fades away")
	check(not flames.burning(), "with nothing left to draw")


func test_the_breath_comes_from_the_mouth_and_stops_when_the_breather_is_gone() -> void:
	var flames := _flames()
	var mouth := Vector2(80, 200)
	var here := [true]
	flames.where = func(_key: Variant) -> Array:
		return [mouth, mouth + Vector2(0, 120), true] if here[0] else []
	var line := flames.line(Vector2(100, 400), Vector2(500, 400), 30.0, 3.0, 7)
	for i in 20:
		flames.step(1.0 / 60.0)
	check(float(line.jet.power) > 0.9, "the breather on its run breathes at full blast")
	check((line.jet.from as Vector2).distance_to(mouth) < 0.01, "the jet leaves its mouth")
	check((line.jet.to as Vector2).y > mouth.y, "and lands on the ground under and ahead of it")
	check(Flames.jet_quads(line.jet.from, line.jet.to, 30.0, 0.3, 1.0, 0.0).size() > 1, "a jet is a cone with puffs of fire streaming down it")
	here[0] = false
	for i in 40:
		flames.step(1.0 / 60.0)
	check(float(line.jet.power) < 0.05, "no breather, no breath (the line burns on by itself)")
	var burning := 0
	for t: Dictionary in line.tongues:
		if Flames.heat_of(line, t) > 0.5:
			burning += 1
	check(burning > 0, "the line burns on")


func test_a_gout_waits_its_turn_then_bursts_where_it_lands() -> void:
	var flames := _flames()
	flames.where = func(_key: Variant) -> Array:
		return [Vector2(100, 100), Vector2(100, 200), false]
	var gout := flames.gout(1, Vector2(300, 300), 60.0, 0.3, 0.2)
	flames.step(0.1)
	check_eq(flames.balls.size(), 0, "nothing bursts before the breath starts")
	check(float(gout.power) <= 0.0, "and no fire shows yet")
	for i in 12:
		flames.step(1.0 / 60.0)
	check(float(gout.power) > 0.5, "then the breath pours out")
	check(flames.balls.size() >= 1, "and bursts into balls of fire where it lands")
	check((flames.balls[0].at as Vector2).distance_to(Vector2(300, 300)) < 1.0, "on its target")
	for i in 60:
		flames.step(1.0 / 60.0)
	check(not flames.burning(), "a breath is over in a moment")


func test_flames_that_overlap_are_drawn_as_one_fire() -> void:
	var one := [PackedInt32Array(), PackedVector2Array(), PackedColorArray(), PackedVector2Array()]
	var quad := [Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10), 0.0, 0.5, 1.0]
	Flames._melt(one, [quad])
	check_eq(one[1].size(), 4, "a flame alone is drawn once")
	var two := [PackedInt32Array(), PackedVector2Array(), PackedColorArray(), PackedVector2Array()]
	Flames._melt(two, [quad, quad])
	check_eq(two[1].size(), 4 * 2 * 5, "two that overlap are drawn band by band (whole, then each band in)")
	check_eq((two[2][0] as Color).b, 0.0, "all of them whole first")
	check_eq((two[2][8] as Color).b, 0.25, "then all of them without their rim, so one rim goes round the lot")


func test_the_dragons_run_lights_a_line_of_flames_on_the_field() -> void:
	var made := _field()
	var field: BattleField = made.field
	var dragon: BattleSim.Fighter = made.dragon
	field.add_events([{"type": "fire_line", "uid": dragon.uid, "x1": 8000, "y1": 10000, "x2": 8000, "y2": 4000, "seconds": 3.0, "width": 600}])
	check_eq(field.flames.lines.size(), 1, "the run lights one burning line")
	var line: Dictionary = field.flames.lines[0]
	check_eq(line.by, field.view_for_uid(dragon.uid).key, "lit by the Dragon's breath")
	check(field.fx.effects.all(func(e: Dictionary) -> bool: return String(e.get("kind", "")) != "fire_line"), "the old flat bar of fire is gone")
	for i in 30:
		field._process(1.0 / 60.0)
	check(float(line.age) > 0.3, "the field keeps it burning at the fights' pace")


func test_the_dragons_attack_is_a_breath_of_fire_on_its_target() -> void:
	check_eq(UnitSprites.attack_style("dragon"), "fire_blast", "the Dragon's attack is its fire breath")
	check_eq(BattleField.impact_look_for("fire_blast"), "fire", "which lands as fire")
	var impacts: Dictionary = GameData.feel.get("impacts", {})
	check_eq(String(impacts.cells.get("fire", "?")), "", "with no picture stuck on it: the fire is its own")
	check(Sound.SFX_NAMES.has(String(impacts.sounds.get("fire", ""))), "and its own sound")
	check(ResourceLoader.exists("res://audio/sfx/%s.wav" % String(impacts.sounds.get("fire", ""))), "that is in the game")
	var made := _field()
	var field: BattleField = made.field
	var dragon: BattleSim.Fighter = made.dragon
	var boar: BattleSim.Fighter = made.boar
	field.add_events([{"type": "hit", "from": dragon.uid, "to": boar.uid, "x": boar.x, "y": boar.y,
		"fx": dragon.x, "fy": dragon.y, "amount": 200, "dealt": 200, "ranged": false}])
	check_eq(field.flames.gouts.size(), 1, "a hit of the Dragon's sends a breath of fire at its target")
	var gout: Dictionary = field.flames.gouts[0]
	var target := field.view_for_uid(boar.uid)
	check((gout.to as Vector2).distance_to(target.middle()) < 1.0, "aimed at the middle of it")
	var seen_fire := false
	for i in 60:
		field._process(1.0 / 60.0)
		seen_fire = seen_fire or not field.flames.balls.is_empty()
	check(seen_fire, "and it bursts there as the hit lands")
	check(field.fx.impacts.all(func(im: Dictionary) -> bool: return String(im.cell) != ""), "no empty impact picture is drawn for it")


func test_a_fire_breather_turns_to_breathe_at_a_target_behind_it() -> void:
	var made := _field()
	var field: BattleField = made.field
	var dragon: BattleSim.Fighter = made.dragon
	var boar: BattleSim.Fighter = made.boar
	var view := field.view_for_uid(dragon.uid)
	check(view._breathes, "the Dragon is a fire-breather")
	check(not field.view_for_uid(boar.uid)._breathes, "a boar is not")
	# The fight has it facing up the field; its target is straight behind it.
	field.add_events([{"type": "hit", "from": dragon.uid, "to": boar.uid, "x": dragon.x + 2000, "y": dragon.y,
		"fx": dragon.x, "fy": dragon.y, "amount": 200, "dealt": 200, "ranged": false}])
	var before := view.facing
	for i in 10:
		field._process(1.0 / 60.0)
	var turned := absf(wrapf(view.facing - before, -180.0, 180.0))
	check(turned > 45.0, "it swings round toward its target while it winds up (%.0f degrees)" % turned)
	for i in 120:
		field._process(1.0 / 60.0)
	check(absf(wrapf(view.facing - before, -180.0, 180.0)) < 5.0, "and back to how the fight has it once the breath is over")


func test_the_showcase_starts_each_little_fight_with_no_fire_left_burning() -> void:
	var made := _field()
	var field: BattleField = made.field
	field.flames.line(Vector2(100, 400), Vector2(500, 400), 30.0, 3.0)
	field.flames.gout(1, Vector2(300, 300), 60.0, 0.3)
	field.flames.ball(Vector2(300, 300), 40.0, 0.4)
	field.flames.clear()
	check(not field.flames.burning(), "cleared, nothing burns")
	check_eq(field.flames.build()[1].size(), 0, "and nothing is drawn")
	var code := FileAccess.get_file_as_string("res://scripts/ui/style_showcase.gd")
	check(code.contains("field.flames.clear()"), "the attack styles' showcase clears the fire when it sets up its next fight")
