extends TestCase
## Battle engine tests. Each builds a fight, puts animals on the field with
## spawn() and runs ticks.

const T := BattleSim.TILE


func _sim(seed_value := 1, levels: Array = [{}, {}]) -> BattleSim:
	return BattleSim.new(levels, seed_value)


func _run(sim: BattleSim, seconds: float) -> void:
	for i in roundi(seconds * sim.tps):
		sim.step()


func _ready_now(made: Array) -> Array:
	for f in made:
		f.deploy_ticks = 0
	return made


func test_open_field_and_halves() -> void:
	var sim := _sim()
	check_eq(sim.fighters.size(), 0, "an empty field to start")
	check_eq(sim.width, 16 * T, "16 tiles wide")
	check_eq(sim.height, 20 * T, "20 tiles long")
	check(sim.on_own_half(0, 15 * T) and not sim.on_own_half(0, 5 * T), "team 0 has the near half")
	check(sim.on_own_half(1, 5 * T) and not sim.on_own_half(1, 15 * T), "team 1 has the far half")
	sim.set_size(1.5)
	check_eq(sim.width, 24 * T, "a bigger field for big herds")
	check_eq(sim.height, 30 * T, "the same shape")
	check_eq(sim.middle, 15 * T, "the middle line moves with it")


func test_nothing_to_fight_means_standing_still() -> void:
	var sim := _sim()
	var foxes: Array = _ready_now(sim.spawn(0, "red_fox", 8 * T, 15 * T))
	# (The group first gives each other a little room.)
	_run(sim, 2)
	var stood: Array = foxes.map(func(f): return Vector2i(f.x, f.y))
	_run(sim, 3)
	check_eq(foxes.map(func(f): return Vector2i(f.x, f.y)), stood, "no enemies, no walking: the whole group stays where it stands")


func test_animals_find_the_nearest_enemy_and_fight() -> void:
	var sim := _sim()
	var bear: BattleSim.Fighter = _ready_now(sim.spawn(0, "brown_bear", 8 * T, 15 * T))[0]
	var near: Array = _ready_now(sim.spawn(1, "gray_squirrel", 3 * T, 6 * T))
	_ready_now(sim.spawn(1, "raccoon", 15 * T, 1 * T))
	# The bear is made tough enough to see it through.
	bear.max_hp *= 20
	bear.hp = bear.max_hp
	_run(sim, 0.2)
	check(bear.target != null and bear.target.card.id == "gray_squirrel", "the bear goes for the closer squirrels")
	var guard := 0
	while near.any(func(f): return f.alive) and bear.alive and guard < 60 * sim.tps:
		sim.step()
		guard += 1
	check(not near.any(func(f): return f.alive), "and beats them")
	sim.step()
	check(bear.target != null and bear.target.card.id == "raccoon", "then goes after the raccoons")


func test_ground_animals_cant_reach_flyers() -> void:
	var sim := _sim()
	var bear: BattleSim.Fighter = sim.spawn(0, "brown_bear", 8 * T, 15 * T)[0]
	var squirrel: BattleSim.Fighter = sim.spawn(0, "gray_squirrel", 6 * T, 15 * T)[0]
	var falcon: BattleSim.Fighter = sim.spawn(1, "peregrine_falcon", 8 * T, 5 * T)[0]
	check(falcon.is_flying(), "the falcon flies")
	check(not sim.can_target(bear, falcon), "a bear can't reach it")
	check(sim.can_target(squirrel, falcon), "a squirrel's acorns can")


func test_everyone_stays_on_the_field() -> void:
	var sim := _sim(9)
	for i in 3:
		sim.spawn(0, "wild_boar", (3 + 5 * i) * T, 18 * T)
		sim.spawn(1, "hippopotamus", (3 + 5 * i) * T, 2 * T)
	for i in 30 * sim.tps:
		sim.step()
		for f in sim.fighters:
			if f.x < 0 or f.x > sim.width or f.y < 0 or f.y > sim.height:
				check(false, "%s left the field at (%d, %d)" % [f.card.id, f.x, f.y])
				return
	check(true, "nobody left the field")


func test_levels_make_animals_stronger() -> void:
	var start := GameData.start_level("common")
	var sim := _sim(1, [{"red_fox": start + 4}, {}])
	var strong: BattleSim.Fighter = sim.spawn(0, "red_fox", 4 * T, 15 * T)[0]
	var normal: BattleSim.Fighter = sim.spawn(1, "red_fox", 4 * T, 5 * T)[0]
	check_eq(sim.level_of(1, "red_fox"), start, "unlisted cards fight at their starting level")
	check(strong.max_hp > normal.max_hp and strong.damage > normal.damage, "four levels up: more health, harder bites")


func test_herd_value_counts_health_left() -> void:
	var sim := _sim()
	var bears: Array = sim.spawn(0, "brown_bear", 8 * T, 15 * T)
	var cost := int(GameData.get_card("brown_bear").cost)
	check(absi(sim.herd_value(0) - cost * 1000) <= bears.size(), "a fresh group of bears counts its card's whole cost (%d)" % sim.herd_value(0))
	for bear: BattleSim.Fighter in bears:
		bear.hp = bear.max_hp / 2
	check(absi(sim.herd_value(0) - cost * 500) <= cost * 5, "half its health, half its value (%d of %d, give or take rounding)" % [sim.herd_value(0), cost * 500])
	bears[0].hp = 0
	bears[0].alive = false
	check(sim.herd_value(0) < cost * 500, "one of them down: less still (%d)" % sim.herd_value(0))
	check_eq(sim.herd_value(1), 0, "an empty herd is worth nothing")


func test_same_seed_same_fight() -> void:
	var results := []
	for run in 2:
		var sim := _sim(77)
		for id in ["wolf_pack", "red_fox", "gray_squirrel"]:
			sim.spawn(0, id, 8 * T, 14 * T)
		for id in ["brown_bear", "harbor_seal", "peregrine_falcon"]:
			sim.spawn(1, id, 8 * T, 6 * T)
		_run(sim, 30)
		results.append(sim.checksum())
	check_eq(results[0], results[1], "identical fights from identical starts")


func test_a_clone_plays_out_the_same() -> void:
	var sim := _sim(5)
	sim.spawn(0, "lion", 6 * T, 14 * T)
	sim.spawn(0, "wild_boar", 10 * T, 14 * T)
	sim.spawn(1, "tiger", 8 * T, 6 * T)
	_run(sim, 2)
	var copy := sim.clone()
	_run(sim, 10)
	_run(copy, 10)
	check_eq(copy.checksum(), sim.checksum(), "the copy matches the original")


func test_clear_units_empties_the_field() -> void:
	var sim := _sim()
	sim.spawn(0, "wolf_pack", 8 * T, 15 * T)
	sim.make_bait(1, 8 * T, 5 * T, 100, 100, 3 * T)
	sim.clear_units()
	check_eq(sim.fighters.size(), 0, "nothing left")


# --- Classes and traits ----------------------------------------------------

func test_every_animal_has_a_class() -> void:
	var later: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/animals_later.json"))
	for card in GameData.cards.values().filter(func(c): return c.kind == "animal") + Array(later):
		check(GameData.classes.has(card.get("class", "")), "%s has a class" % card.id)
		check((card.get("class", "") == "specialist") == GameData.traits.has(card.get("trait", "")), "%s: Specialists, and only they, have a trait" % card.id)


func test_air_up_high_is_hit_only_by_ranged_and_air() -> void:
	var sim := _sim()
	var falcon: BattleSim.Fighter = sim.spawn(1, "peregrine_falcon", 8 * T, 5 * T)[0]
	var tank: BattleSim.Fighter = sim.spawn(0, "brown_bear", 8 * T, 15 * T)[0]
	var destroyer: BattleSim.Fighter = sim.spawn(0, "lion", 6 * T, 15 * T)[0]
	var ranged: BattleSim.Fighter = sim.spawn(0, "raccoon", 4 * T, 15 * T)[0]
	var air: BattleSim.Fighter = sim.spawn(0, "california_condor", 10 * T, 15 * T)[0]
	check(falcon.is_flying() and air.is_flying(), "Air flies")
	check(not sim.can_target(tank, falcon) and not sim.can_target(destroyer, falcon), "Tanks and Tank Destroyers can't reach it")
	check(sim.can_target(ranged, falcon) and sim.can_target(air, falcon), "Ranged and Air can")
	check(ranged.attack_range >= roundi(float(GameData.class_info("ranged").range) * T), "Ranged reach far, even a Raccoon")


## A flier comes down to strike an animal on the ground and is low for a
## moment after (classes.json air low_seconds): Tank Destroyers catch it
## then; Tanks and Specialists still can't.
func test_a_flier_is_low_after_striking_at_the_ground() -> void:
	var sim := _sim()
	var owl: BattleSim.Fighter = sim.spawn(1, "barn_owl", 8 * T, 9 * T)[0]
	var bear: BattleSim.Fighter = sim.spawn(0, "brown_bear", 8 * T, 10 * T)[0]
	var lion: BattleSim.Fighter = sim.spawn(0, "lion", 7 * T, 10 * T)[0]
	var seal: BattleSim.Fighter = sim.spawn(0, "harbor_seal", 9 * T, 10 * T)[0]
	var condor: BattleSim.Fighter = sim.spawn(0, "california_condor", 10 * T, 10 * T)[0]
	check_eq(lion.targets, "ground_low", "Tank Destroyers catch low fliers")
	check_eq(owl.low_ticks, roundi(float(GameData.class_info("air").low_seconds) * sim.tps), "how long a flier stays low is its class's low_seconds")
	check(owl.low_ticks > 0, "which is some time")
	check(not sim.low(owl) and not sim.can_target(lion, owl), "up high, a lion can't reach an owl")
	sim.attack(owl, condor)
	check(not sim.low(owl), "striking another flier doesn't bring it down")
	sim.attack(owl, bear)
	check(sim.low(owl), "striking a bear does")
	check(owl.is_flying(), "(it still flies: over rocks and other animals)")
	check(sim.can_target(lion, owl), "now the lion can catch it")
	check(not sim.can_target(bear, owl), "a Tank still can't")
	check(not sim.can_target(seal, owl), "nor a Specialist")
	sim.tick += owl.low_ticks - 1
	check(sim.low(owl) and sim.can_target(lion, owl), "until the moment has passed")
	sim.tick += 1
	check(not sim.low(owl) and not sim.can_target(lion, owl), "then it's back up, out of reach")


## So a flier fighting Tank Destroyers gets bitten back, and one fighting
## Tanks doesn't.
func test_tank_destroyers_bite_back_at_fliers() -> void:
	for id in ["lion", "brown_bear"]:
		var sim := _sim()
		var owl: BattleSim.Fighter = _ready_now(sim.spawn(1, "barn_owl", 8 * T, 8 * T))[0]
		var other: BattleSim.Fighter = _ready_now(sim.spawn(0, id, 8 * T, 11 * T))[0]
		var guard := 0
		while owl.alive and other.alive and guard < 12 * sim.tps:
			sim.step()
			guard += 1
		check(other.hp < other.max_hp, "the owl strikes the %s" % id)
		if id == "lion":
			check(owl.hp < owl.max_hp, "and the lion bites back")
		else:
			check_eq(owl.hp, owl.max_hp, "and the bear can't touch it")


## The biggest flier (classes.json air low_back: the Dragon) flies low
## enough for the animal it strikes to hit back, whatever its class.
func test_what_the_biggest_flier_strikes_can_hit_back() -> void:
	var sim := _sim()
	var dragon: BattleSim.Fighter = sim.spawn(1, "dragon", 8 * T, 9 * T)[0]
	var owl: BattleSim.Fighter = sim.spawn(1, "barn_owl", 6 * T, 9 * T)[0]
	var bear: BattleSim.Fighter = sim.spawn(0, "brown_bear", 8 * T, 10 * T)[0]
	var seal: BattleSim.Fighter = sim.spawn(0, "harbor_seal", 9 * T, 10 * T)[0]
	check(dragon.low_back and not owl.low_back, "only the biggest fliers")
	check(not sim.can_target(bear, dragon), "up high, a bear can't reach a dragon")
	sim.attack(dragon, bear)
	check(sim.can_target(bear, dragon), "the bear it struck can hit back")
	check(not sim.can_target(seal, dragon), "a Specialist it didn't strike can't")
	sim.attack(dragon, seal)
	check(sim.can_target(seal, dragon) and not sim.can_target(bear, dragon), "it's the last one it struck")
	sim.tick += dragon.low_ticks
	check(not sim.can_target(seal, dragon), "until it's back up")
	sim.attack(owl, bear)
	check(sim.low(owl) and not sim.can_target(bear, owl), "a small flier's prey still can't")


## So bears fighting a Dragon aren't helpless: they hurt it.
func test_a_tank_hits_back_at_the_dragon() -> void:
	var sim := _sim()
	var dragons: Array = _ready_now(sim.spawn(1, "dragon", 8 * T, 8 * T))
	var bears: Array = _ready_now(sim.spawn(0, "brown_bear", 8 * T, 11 * T))
	var guard := 0
	while guard < 15 * sim.tps and dragons.any(func(d): return d.alive) and bears.any(func(b): return b.alive):
		sim.step()
		guard += 1
	check(bears.any(func(b): return b.hp < b.max_hp), "the dragon burns the bears")
	check(dragons.any(func(d): return d.hp < d.max_hp), "and a bear hits back")


## A side is stuck when it has animals left but none that can reach an
## enemy (the reports count the fights that end that way).
func test_a_side_with_nothing_that_can_reach() -> void:
	var sim := _sim()
	sim.spawn(1, "barn_owl", 8 * T, 6 * T)
	sim.spawn(0, "brown_bear", 8 * T, 12 * T)
	check(sim.none_can_reach(0), "bears under owls can't reach a thing")
	check(not sim.none_can_reach(1), "the owls can")
	sim.spawn(0, "gray_squirrel", 6 * T, 12 * T)
	check(not sim.none_can_reach(0), "with a squirrel they can")



func test_tank_destroyers_hit_tanks_hard() -> void:
	var sim := _sim()
	var lion: BattleSim.Fighter = sim.spawn(0, "lion", 8 * T, 15 * T)[0]
	var bear: BattleSim.Fighter = sim.spawn(1, "brown_bear", 8 * T, 5 * T)[0]
	var boar: BattleSim.Fighter = sim.spawn(1, "wild_boar", 6 * T, 5 * T)[0]
	var bonus := BattleAbilities.counter_pct("tank_destroyer", "tank")
	check(bonus > 0, "a counter bonus in classes.json")
	check_eq(BattleAbilities.outgoing_damage(sim, lion, bear, 100), 100 + bonus, "extra damage to a Tank")
	check_eq(BattleAbilities.outgoing_damage(sim, lion, boar, 100), 100, "none to another Tank Destroyer")


func test_tanks_are_armored_against_all_but_tank_destroyers() -> void:
	var sim := _sim()
	var bear: BattleSim.Fighter = sim.spawn(1, "brown_bear", 8 * T, 5 * T)[0]
	for id in ["gray_squirrel", "peregrine_falcon", "red_fox", "snapping_turtle"]:
		var f: BattleSim.Fighter = sim.spawn(0, id, 8 * T, 15 * T)[0]
		check(BattleAbilities.outgoing_damage(sim, f, bear, 100) < 100, "%s does less to a Tank" % id)
	var lion: BattleSim.Fighter = sim.spawn(0, "lion", 8 * T, 15 * T)[0]
	check(BattleAbilities.outgoing_damage(sim, lion, bear, 100) > 100, "a Tank Destroyer cuts right through")


func test_tank_destroyers_go_for_tanks() -> void:
	var sim := _sim()
	var lion: BattleSim.Fighter = _ready_now(sim.spawn(0, "lion", 8 * T, 13 * T))[0]
	_ready_now(sim.spawn(1, "wild_boar", 8 * T, 9 * T))
	_ready_now(sim.spawn(1, "brown_bear", 10 * T, 7 * T))
	_run(sim, 0.1)
	check(lion.target != null and lion.target.card.id == "brown_bear", "a Tank in reach comes first, even if something's closer")


func test_ranged_go_for_air() -> void:
	var sim := _sim()
	var squirrel: BattleSim.Fighter = _ready_now(sim.spawn(0, "gray_squirrel", 8 * T, 14 * T))[0]
	_ready_now(sim.spawn(1, "brown_bear", 8 * T, 10 * T))
	_ready_now(sim.spawn(1, "peregrine_falcon", 11 * T, 9 * T))
	_run(sim, 0.1)
	check(squirrel.target != null and squirrel.target.card.id == "peregrine_falcon", "Air in reach comes first")


# Who animals go for, and when they switch: tests/test_targeting.gd.


func test_burrowers_pop_up_behind_the_enemy() -> void:
	var sim := _sim()
	var fox: BattleSim.Fighter = _ready_now(sim.spawn(0, "red_fox", 4 * T, 12 * T))[0]
	var bear: BattleSim.Fighter = _ready_now(sim.spawn(1, "brown_bear", 4 * T, 8 * T))[0]
	var squirrel: BattleSim.Fighter = _ready_now(sim.spawn(1, "gray_squirrel", 10 * T, 3 * T))[0]
	bear.stun = 9999
	squirrel.stun = 9999
	check(not sim.can_target(bear, fox), "underground, it can't be hit")
	var emerged := false
	for i in 20 * sim.tps:
		sim.step()
		if not fox.memory.get("burrowing", true):
			emerged = true
			break
	check(emerged, "it comes up")
	check(fox.y < 5 * T, "behind the enemy's last row (at %.1f tiles)" % (fox.y / float(T)))


func test_splash_stun_and_slow() -> void:
	var sim := _sim()
	var seal: BattleSim.Fighter = sim.spawn(0, "harbor_seal", 8 * T, 12 * T)[0]
	var target: BattleSim.Fighter = sim.spawn(1, "brown_bear", 8 * T, 10 * T)[0]
	var beside: BattleSim.Fighter = sim.spawn(1, "wild_boar", 9 * T, 10 * T)[0]
	# The plain traits (these three have styles of their own that take their
	# place: tests/test_styles.gd), for a Specialist without one.
	seal.style_kind = ""
	var before := beside.hp
	BattleAbilities.after_hit(sim, seal, target, 100)
	check(beside.hp < before, "Splash hits the one beside it too")
	var gorilla: BattleSim.Fighter = sim.spawn(0, "mountain_gorilla", 6 * T, 12 * T)[0]
	gorilla.style_kind = ""
	for i in int(GameData.traits.stun.every):
		BattleAbilities.after_hit(sim, gorilla, target, 10)
	check(target.stun > 0, "Stun: every few hits freeze the target")
	var panda: BattleSim.Fighter = sim.spawn(0, "red_panda", 4 * T, 12 * T)[0]
	panda.style_kind = ""
	BattleAbilities.after_hit(sim, panda, beside, 10)
	check(beside.slow > 0 and beside.slow_pct == int(GameData.traits.slow.pct), "Slow slows")


## Every card brings a group of its animal: a bunch of small ones, a few
## big ones (classes.json "groups"), sharing the card's health between them.
func test_a_card_brings_its_group() -> void:
	var sim := _sim()
	var squirrels: Array = sim.spawn(0, "gray_squirrel", 4 * T, 15 * T)
	var wolves: Array = sim.spawn(0, "wolf_pack", 8 * T, 15 * T)
	var bears: Array = sim.spawn(1, "brown_bear", 8 * T, 5 * T)
	var elephants: Array = sim.spawn(1, "asian_elephant", 4 * T, 5 * T)
	check_eq([squirrels.size(), wolves.size(), bears.size(), elephants.size()], [6, 4, 3, 2], "small animals come as a bunch, big ones as a few")
	for id in GameData.card_order:
		check(BattleSim.group_size(GameData.get_card(id)) >= 2, "every card brings a group: %s" % id)
	# The group shares what its class's squad carries: a Tank's 150% of the
	# card's health, however many they are (times the card's own tuning
	# percent in classes.json "groups", where it has one).
	var pandas: Array = sim.spawn(1, "giant_panda", 10 * T, 5 * T)
	var tank: Dictionary = GameData.class_rules.squads.tank
	var whole := int(tank.hp_pct) * int(tank.units)
	var tune: Dictionary = GameData.class_rules.groups.get("tune", {})
	for group: Array in [pandas, elephants, bears]:
		var id: String = group[0].card.id
		var percent := int(tune.get(id, 100))
		var one := BattleSim.new([{}, {}], 1).spawn_units(0, id, 1, 0, 0)[0] as BattleSim.Fighter
		var total := 0
		for f: BattleSim.Fighter in group:
			total += f.max_hp
		var expected := one.max_hp * whole * percent / 10000
		check(absi(total - expected) <= group.size(), "%d %ss share a Tank's health between them (%d of %d, tuned %d%%)" % [group.size(), id, total, expected, percent])


# --- Ranger tools ----------------------------------------------------------

## (Ranger tools are switched off for now: what they do is still tested.)
func _use(sim: BattleSim, tool_id: String, x: int, y: int) -> void:
	borrow_tools()
	var card := GameData.get_card(tool_id)
	ToolEffects.use(sim, 0, card, GameData.start_level(card.rarity), x, y)


func test_net_stuns() -> void:
	var sim := _sim()
	var bear: BattleSim.Fighter = sim.spawn_units(1, "brown_bear", 1, 8 * T, 6 * T)[0]
	_use(sim, "net", 8 * T, 6 * T)
	check(bear.stun > 0, "stuck in the net")
	check(bear.hp < bear.max_hp, "and slightly hurt")


func test_air_horn_damages_and_knocks_back() -> void:
	var sim := _sim()
	var rat: BattleSim.Fighter = sim.spawn_units(1, "gray_squirrel", 1, 8 * T, 6 * T)[0]
	var bear: BattleSim.Fighter = sim.spawn_units(1, "brown_bear", 1, 8 * T + 800, 6 * T)[0]
	var ally: BattleSim.Fighter = sim.spawn_units(0, "brown_bear", 1, 8 * T - 800, 6 * T)[0]
	rat.hp = 1  # nearly beaten: the blast finishes it off
	_use(sim, "air_horn", 8 * T, 6 * T)
	check(not rat.alive, "a nearly beaten squirrel can't take the blast")
	check(bear.hp < bear.max_hp and bear.x > 8 * T + 800, "the bear is hurt and pushed back")
	check_eq(ally.hp, ally.max_hp, "your own animals aren't hurt")


func test_medkit_heals_allies() -> void:
	var sim := _sim()
	var bear: BattleSim.Fighter = sim.spawn_units(0, "brown_bear", 1, 8 * T, 15 * T)[0]
	bear.hp = 100
	_use(sim, "medkit", 8 * T, 15 * T)
	var heal := int(GameData.get_card("medkit").stats.heal)
	check_eq(bear.hp, 100 + heal, "healed by the Medkit's amount")


func test_food_bait_lures_enemies() -> void:
	var sim := _sim()
	var boars: Array = _ready_now(sim.spawn(1, "wild_boar", 4 * T, 8 * T))
	_ready_now(sim.spawn(0, "red_fox", 12 * T, 16 * T))
	_use(sim, "food_bait", 5 * T, 10 * T)
	# (A squad can finish the snack quickly: watch for it the whole time.)
	var lured := false
	for i in sim.tps:
		sim.step()
		lured = lured or boars.any(func(b): return b.alive and b.target != null and b.target.kind == "bait")
	check(lured, "the boars go for the snack")


func test_tranq_dart_puts_the_closest_to_sleep() -> void:
	var sim := _sim()
	var near: BattleSim.Fighter = sim.spawn_units(1, "brown_bear", 1, 8 * T, 6 * T)[0]
	var far: BattleSim.Fighter = sim.spawn_units(1, "black_rhino", 1, 12 * T, 6 * T)[0]
	_use(sim, "tranq_dart", 8 * T, 6 * T)
	check(near.stun > 0, "closest is asleep")
	check_eq(far.stun, 0, "only one target")
