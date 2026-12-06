extends TestCase
## Each arena's ground (terrain.json, scripts/battle/terrain.gd): slow and
## fast patches, cover against shots, and rocks walkers go round, the same
## for both sides and the same on every phone.

const T := BattleSim.TILE


## A match in `arena` laid out with these armies ("id*groups" each), ready
## to fight.
func _armies(arena: String, a: Array, b: Array, seed_value := 1) -> DraftMatch:
	var m := DraftMatch.new(seed_value, {"arena": arena})
	for team in 2:
		var herd := []
		for spec in [a, b][team]:
			var parts := String(spec).split("*")
			herd.append({"id": parts[0], "stars": 1, "squads": int(parts[1]) if parts.size() > 1 else 1})
		m.herds[team] = herd
		m.picks_left[team] = 0
		m.picks_made[team] = []
	m._lay_out_herds()
	m.set_ready(0)
	m.set_ready(1)
	return m


func test_every_arena_has_ground_and_it_reads_right() -> void:
	var looks: Dictionary = GameData.terrain.get("looks", {})
	var kinds: Dictionary = GameData.terrain.get("kinds", {})
	for look_id in looks:
		check(kinds.has(String(looks[look_id].get("kind", ""))), "%s is a kind of ground" % look_id)
	for arena in GameData.arenas:
		var layout: Dictionary = GameData.terrain.get("arenas", {}).get(arena.id, {})
		check(not layout.get("patches", []).is_empty(), "%s has ground of its own" % arena.id)
		check(Terrain.tip(arena.id) != "", "%s says what its ground does" % arena.id)
		for cls in Terrain.favors(arena.id):
			check(GameData.classes.has(cls), "%s favors a real class (%s)" % [arena.id, cls])
		for entry in layout.get("patches", []):
			check(looks.has(String(entry.get("look", ""))), "%s: %s is a look" % [arena.id, entry.get("look", "")])
			if String(looks.get(String(entry.get("look", "")), {}).get("kind", "")) == "block":
				check(entry.has("r"), "%s: a rock is a circle" % arena.id)


## Every patch off the middle has a twin turned half way round, so both
## sides meet the same ground.
func test_both_sides_meet_the_same_ground() -> void:
	for arena in GameData.arenas:
		var terrain := Terrain.make(arena.id, 12 * T, 16 * T)
		for x in range(T / 2, 12 * T, T):
			for y in range(T / 2, 16 * T, T):
				var twin := Vector2i(12 * T - x, 16 * T - y)
				check_eq(terrain.walk_pct(x, y), terrain.walk_pct(twin.x, twin.y), "%s: the same pace at (%d, %d) and its twin" % [arena.id, x, y])
				check_eq(terrain.shot_pct(x, y), terrain.shot_pct(twin.x, twin.y), "%s: the same cover at (%d, %d) and its twin" % [arena.id, x, y])
				check_eq(terrain.blocked(x, y, 0), terrain.blocked(twin.x, twin.y, 0), "%s: a rock at (%d, %d) and its twin" % [arena.id, x, y])


## The armies always line up clear of the rocks, however big they are (the
## ground keeps its size when the field grows).
func test_armies_line_up_clear_of_the_rocks() -> void:
	var big_a := ["asian_elephant*2", "brown_bear*2", "wild_boar*3", "lion*2", "gray_squirrel*3", "peregrine_falcon*2", "tiger"]
	var big_b := ["black_rhino*2", "snapping_turtle*2", "wolf_pack*3", "honey_badger*2", "striped_skunk*3", "barn_owl*2"]
	for arena in GameData.arenas:
		for armies in [[["brown_bear", "wild_boar", "gray_squirrel"], ["snapping_turtle", "wolf_pack", "striped_skunk"]], [big_a, big_b]]:
			var m := _armies(arena.id, armies[0], armies[1])
			for f: BattleSim.Fighter in m.sim.units(0) + m.sim.units(1):
				if BattleSim.walks(f):
					check(not m.sim.terrain.blocked(f.x, f.y, 0), "%s: a %s lines up clear of the rocks" % [arena.id, f.card.id])


func test_walkers_wade_slowly_and_run_on_ice() -> void:
	var marsh := Terrain.make("misty_marsh", 12 * T, 16 * T)
	check_eq(marsh.walk_pct(6 * T, 8 * T), 55, "the river slows walkers")
	check_eq(marsh.walk_pct(6 * T, 12 * T), 100, "the bank doesn't")
	var tundra := Terrain.make("frozen_tundra", 12 * T, 16 * T)
	check_eq(tundra.walk_pct(6 * T, 8 * T), 140, "the ice speeds walkers up")
	# The same bear, the same steps, through the river and on the bank.
	var m := _armies("misty_marsh", ["brown_bear"], ["snapping_turtle"])
	var bear: BattleSim.Fighter = m.sim.units(0)[0]
	bear.x = 6 * T
	bear.y = 8 * T + T / 2
	m.sim.move_toward_point(bear, Vector2i(6 * T, 0), 100)
	var in_river := 8 * T + T / 2 - bear.y
	bear.y = 13 * T
	m.sim.move_toward_point(bear, Vector2i(6 * T, 0), 100)
	check_eq(in_river, 55, "a step in the river is 55% of a step")
	check_eq(13 * T - bear.y, 100, "a step on the bank is a whole step")
	# A flier pays it no mind.
	var falcons := _armies("misty_marsh", ["peregrine_falcon"], ["snapping_turtle"])
	var falcon: BattleSim.Fighter = falcons.sim.units(0)[0]
	falcon.x = 6 * T
	falcon.y = 8 * T
	falcons.sim.move_toward_point(falcon, Vector2i(6 * T, 0), 100)
	check_eq(8 * T - falcon.y, 100, "a falcon flies over the river at its own pace")


## An army marches at the pace of the ground under its front rank.
func test_an_army_wades_the_river_at_its_front_ranks_pace() -> void:
	var dry := _armies("", ["brown_bear", "wild_boar"], ["snapping_turtle", "wolf_pack"])
	var wet := _armies("misty_marsh", ["brown_bear", "wild_boar"], ["snapping_turtle", "wolf_pack"])
	for m in [dry, wet]:
		for f: BattleSim.Fighter in m.sim.units(0):
			if f.memory.rank == m.sim.army.front_rank[0]:
				f.y = m.sim.middle + T / 2
	dry.sim.army.before_tick(dry.sim)
	wet.sim.army.before_tick(wet.sim)
	check(wet.sim.army.moved_now[0] < dry.sim.army.moved_now[0], "the army slows while its front wades (%d, dry %d)" % [wet.sim.army.moved_now[0], dry.sim.army.moved_now[0]])


## The damage one blow of a `who` does to a `target` standing at row `y`
## (field units) in `arena`: a fresh match each time, so the same luck.
func _one_hit(arena: String, who: String, y: int, target := "wild_boar") -> int:
	var m := _armies(arena, [who], [target])
	var attacker: BattleSim.Fighter = m.sim.units(0)[0]
	var bear: BattleSim.Fighter = m.sim.units(1)[0]
	bear.x = 6 * T
	bear.y = y
	var hp := bear.hp
	m.sim.attack(attacker, bear)
	return hp - bear.hp


func test_a_shot_into_cover_does_half() -> void:
	var prairie := Terrain.make("prairie_fields", 12 * T, 16 * T)
	check_eq(prairie.shot_pct(6 * T, 8 * T), 50, "the middle of the prairie is tall grass")
	check_eq(prairie.shot_pct(6 * T, 13 * T), 100, "the ends aren't")
	for shooter in ["striped_skunk", "gray_squirrel"]:
		var f := _armies("", [shooter], ["wild_boar"]).sim.units(0)[0] as BattleSim.Fighter
		check(f.attack_range > BattleSim.SHOT_REACH, "a %s shoots" % shooter)
		var in_grass := _one_hit("prairie_fields", shooter, 8 * T)
		var in_open := _one_hit("prairie_fields", shooter, 13 * T)
		# (Within rounding: a squirrel's pinecones are small.)
		check(in_grass > 0 and absi(in_grass * 2 - in_open) <= 3, "a %s's shot into the grass does half (%d, out of it %d)" % [shooter, in_grass, in_open])
	# A bite is a bite, grass or not.
	check_eq(_one_hit("prairie_fields", "wild_boar", 8 * T), _one_hit("prairie_fields", "wild_boar", 13 * T), "a bite in the grass does as much as out of it")


## A walker heading through a rock goes round it and gets where it's going;
## it never stands in it.
func test_walkers_go_round_rocks() -> void:
	var m := _armies("whispering_woods", ["brown_bear"], ["snapping_turtle"])
	var sim := m.sim
	var rock: Terrain.Patch = sim.terrain.blocks[0]
	var bear: BattleSim.Fighter = sim.units(0)[0]
	for side in [-1, 0, 1]:
		bear.x = rock.x + side * T / 4
		bear.y = rock.y + rock.r + 2 * T
		var goal := Vector2i(rock.x, rock.y - rock.r - 2 * T)
		var inside := 0
		for i in 400:
			sim.move_toward_point(bear, goal, bear.speed)
			sim.terrain.push_out(bear)
			if sim.terrain.blocked(bear.x, bear.y, 0):
				inside += 1
			if BattleSim.dist_to_point(bear, goal.x, goal.y) < T / 10:
				break
		check_eq(inside, 0, "the bear never stood in the rock (from %d)" % side)
		check(BattleSim.dist_to_point(bear, goal.x, goal.y) < T / 10, "it got round the rock (from %d; %d away)" % [side, BattleSim.dist_to_point(bear, goal.x, goal.y)])
	# A goal in the rock: it waits at its edge, not in it.
	bear.x = rock.x
	bear.y = rock.y + rock.r + 2 * T
	for i in 200:
		sim.move_toward_point(bear, Vector2i(rock.x, rock.y), bear.speed)
	check(not sim.terrain.blocked(bear.x, bear.y, 0), "heading for the rock's middle, it stops at its edge")
	# A falcon flies over it.
	var f := _armies("whispering_woods", ["peregrine_falcon"], ["snapping_turtle"])
	var bird: BattleSim.Fighter = f.sim.units(0)[0]
	bird.x = rock.x
	bird.y = rock.y + rock.r + T
	for i in 200:
		f.sim.move_toward_point(bird, Vector2i(rock.x, rock.y), bird.speed)
	check(f.sim.terrain.blocked(bird.x, bird.y, 0), "a falcon flies right over the rock")


## A rock against the field's side is gone round on the field's side of it.
func test_a_rock_against_the_side_is_gone_round_inside() -> void:
	var m := _armies("red_rock_canyon", ["brown_bear"], ["snapping_turtle"])
	var sim := m.sim
	var rock: Terrain.Patch = sim.terrain.blocks[0]
	var bear: BattleSim.Fighter = sim.units(0)[0]
	var toward := 1 if rock.y > sim.middle else -1
	bear.x = maxi(bear.radius, rock.x + T / 2)
	bear.y = rock.y + toward * (rock.r + 2 * T)
	var goal := Vector2i(bear.x, rock.y - toward * (rock.r + 2 * T))
	for i in 600:
		sim.move_toward_point(bear, goal, bear.speed)
		sim.terrain.push_out(bear)
		bear.x = clampi(bear.x, bear.radius, sim.width - bear.radius)
		if BattleSim.dist_to_point(bear, goal.x, goal.y) < T / 10:
			break
	check(BattleSim.dist_to_point(bear, goal.x, goal.y) < T / 10, "it got round the canyon rock (%d away)" % BattleSim.dist_to_point(bear, goal.x, goal.y))


## Whole fights on every arena's ground: they play out the same every time
## (both phones agree), and the armies get to each other.
func test_fights_on_every_arena_play_out_the_same_and_finish() -> void:
	var a := ["brown_bear", "wild_boar*2", "lion", "gray_squirrel*2", "peregrine_falcon", "tiger"]
	var b := ["snapping_turtle", "wolf_pack*2", "honey_badger", "striped_skunk*2", "barn_owl"]
	for arena in GameData.arenas:
		var sums := []
		var ends := []
		for run in 2:
			var m := _armies(arena.id, a, b, 7)
			while m.phase == "fight":
				m.step()
			sums.append(m.sim.checksum())
			ends.append(m.fight_tick)
		check_eq(sums[0], sums[1], "%s: the same fight twice comes out the same" % arena.id)
		check(int(ends[0]) < int(GameData.draft_rules.fight_seconds) * 20, "%s: somebody won before the bell (%d ticks)" % [arena.id, ends[0]])


# --- Seeing it ----------------------------------------------------------------

## Every patch has its look: a ground painted in colors of its own, or its
## pictures (art/terrain), and props scattered over it stay on it.
func test_every_patch_is_drawn() -> void:
	for arena in GameData.arenas:
		var terrain := Terrain.make(arena.id, 12 * T, 16 * T)
		var view := TerrainView.new(null)
		view._lay_out(terrain)
		for p: Terrain.Patch in terrain.patches:
			if p.ground != "":
				var style := TerrainView.ground_style(arena.id, p.ground)
				check(style.has("fill"), "%s: %s is painted" % [arena.id, p.look])
			else:
				check(not TerrainView.prop_art(p.props).is_empty(), "%s: %s has its pictures (%s)" % [arena.id, p.look, p.props])
		check(not view._pieces.is_empty(), "%s: props stand on its ground" % arena.id)
		for piece in view._pieces:
			var at: Vector2 = piece[3]
			var on := false
			for p: Terrain.Patch in terrain.patches:
				on = on or p.contains(roundi(at.x), roundi(at.y))
			check(on, "%s: a prop at %s stands on its patch" % [arena.id, at])
		view.free()


## A rock is drawn as big as the rock walkers go round.
func test_a_rock_is_drawn_as_big_as_it_blocks() -> void:
	var terrain := Terrain.make("red_rock_canyon", 12 * T, 16 * T)
	var view := TerrainView.new(null)
	view._lay_out(terrain)
	var art := TerrainView.prop_art("red_rock")
	for b: Terrain.Patch in terrain.blocks:
		var found := false
		for piece in view._pieces:
			if (piece[3] as Vector2).is_equal_approx(Vector2(b.x, b.y)):
				found = true
				# Its footprint (the picture's radius at its size) is the rock's.
				var radius := -1.0
				for v in art.variants:
					if Rect2(float(v.rect[0]), float(v.rect[1]), float(v.rect[2]), float(v.rect[3])) == piece[1]:
						radius = float(v.radius)
				check(radius > 0.0, "a rock's picture is one of its variants")
				var tiles := radius * float(piece[4]) * float(art.per_tile)
				check(absf(tiles - float(b.r) / T) < 0.01, "the rock is drawn %.2f tiles across its middle, as big as it blocks (%.2f)" % [tiles, float(b.r) / T])
		check(found, "the rock at (%d, %d) is drawn" % [b.x, b.y])
	view.free()


## Walkers in water or snow ripple; on ice or a path they don't.
func test_walkers_ripple_in_water_and_snow() -> void:
	var marsh := Terrain.make("misty_marsh", 12 * T, 16 * T)
	check(TerrainView.wade_color(marsh, 6 * T, 8 * T).a > 0.0, "a walker in the river ripples")
	check_eq(TerrainView.wade_color(marsh, 6 * T, 13 * T).a, 0.0, "on dry ground it doesn't")
	var tundra := Terrain.make("frozen_tundra", 12 * T, 16 * T)
	check_eq(TerrainView.wade_color(tundra, 6 * T, 8 * T).a, 0.0, "on the ice it doesn't")


## Holding a patch of ground tells what it does.
func test_holding_the_ground_says_what_it_does() -> void:
	for look_id in GameData.terrain.get("looks", {}):
		var about := Terrain.about(look_id)
		check(String(about.name) != "" and String(about.says) != "", "%s has a name and says what it does" % look_id)
	var pop := InfoPop.make_terrain("river")
	check_eq(pop.terrain, "river", "the popup is about the river")
	check(pop.size.y > 0.0, "it has room")
	pop.free()
	var marsh := Terrain.make("misty_marsh", 12 * T, 16 * T)
	check_eq(marsh.patch_at(6 * T, 8 * T).look, "river", "the middle of the marsh is its river")
	check(marsh.patch_at(6 * T, 13 * T) == null, "by the army it's plain grass")


# --- The computer plays the ground ---------------------------------------------

## A rival's deck leans to the classes its arena's ground favors: fliers
## and shooters over the marsh's river, fighters in the prairie's grass.
func test_rivals_build_their_decks_for_the_ground() -> void:
	var animals: Array = GameData.card_order.filter(func(id): return not GameData.is_tool(id))
	var count := func(arena: String, classes: Array) -> int:
		var n := 0
		for i in 60:
			var rng := RandomNumberGenerator.new()
			rng.seed = 100 + i
			for id in DraftBot.build_deck(animals, {}, rng, 0.5, 8, arena):
				if classes.has(GameData.class_of(id)):
					n += 1
		return n
	check(count.call("misty_marsh", ["air", "ranged"]) > count.call("", ["air", "ranged"]), "more fliers and shooters for the marsh")
	check(count.call("prairie_fields", ["ranged"]) < count.call("", ["ranged"]), "fewer shooters for the prairie's tall grass")


## Picking, the computer wants what the ground favors more.
func test_the_computer_picks_for_the_ground() -> void:
	var plain := DraftBot.new(DraftMatch.new(1, {}), 1, 1, 1.0)
	var marsh := DraftBot.new(DraftMatch.new(1, {"arena": "misty_marsh"}), 1, 1, 1.0)
	check(marsh._class_need("air") > plain._class_need("air"), "fliers are worth more over the marsh's river")
	check(marsh._class_need("tank") == plain._class_need("tank"), "the marsh favors no Tanks")


## The terrain is drawn exactly where the field puts things, from either
## side (the friend who joined sees the field turned).
func test_the_terrain_lines_up_with_the_field() -> void:
	var field := BattleField.new()
	field.size = Vector2(720, 1100)
	field.sim = _armies("misty_marsh", ["brown_bear"], ["wolf_pack"]).sim
	for side in 2:
		BattleField.home_team = side
		var xf := field.field_to_screen()
		for p in [Vector2(0, 0), Vector2(3000, 5000), Vector2(11000, 15500)]:
			check(xf * p == field.to_screen(p.x, p.y) or (xf * p).distance_to(field.to_screen(p.x, p.y)) < 0.01,
					"side %d: %s on screen alike" % [side, p])
	BattleField.home_team = 0
	field.free()
