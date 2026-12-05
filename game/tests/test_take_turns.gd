extends TestCase
## Take Turns (DraftMatch mode "turns", draft_rules.json "turns"): both
## players pick from one shared row, one pick at a time, and an animal one
## takes is theirs for the match: never offered to the other again. No ban
## phase, no taking picks back, and the fight starts by itself.


func _animals() -> Array:
	return GameData.card_order.filter(func(id): return not GameData.is_tool(id))


## A Take Turns match between two different decks of 8.
func _match(seed_value: int) -> DraftMatch:
	var animals := _animals()
	var decks := [animals.slice(0, 8), animals.slice(8, 16)]
	return DraftMatch.new(seed_value, {"mode": "turns", "pools": [DraftMatch.with_enough(decks[0]), DraftMatch.with_enough(decks[1])]})


## The first offer `team` can take right now.
func _first_open(m: DraftMatch, team: int) -> int:
	for slot in m.offers[team].size():
		if m.can_pick(team, slot) == "":
			return slot
	return -1


## Plays `m` to the end, the computer picking for both, and notes each
## round's row as it was dealt and what had been taken by then.
func _play_out(m: DraftMatch, seed_value: int) -> Array:
	var bots := [DraftBot.new(m, 0, seed_value, 0.8), DraftBot.new(m, 1, seed_value + 1, 0.3)]
	var rounds := []
	var seen := 0
	var guard := 0
	while m.phase != "over" and guard < 100000:
		guard += 1
		match m.phase:
			"pick":
				if m.round_number != seen:
					seen = m.round_number
					rounds.append({"row": m.offers[0].map(func(o): return String(o.id)), "taken": m.claimed.duplicate(),
						"first": m.first_picker, "turn": m.turn})
				check(m.turn == 0 or m.turn == 1, "someone's turn while picking")
				bots[m.turn].pick()
			"fight":
				m.step()
			"round_over":
				m.next_round()
	check_eq(m.phase, "over", "the match ends")
	return rounds


func test_both_players_pick_from_one_row() -> void:
	var m := _match(3)
	var rules: Dictionary = GameData.draft_rules.turns
	check_eq(m.offers[0].size(), int(rules.row_first), "round 1's row")
	check(is_same(m.offers[0], m.offers[1]), "the same row for both")
	check(m.shared_pool.size() >= int(rules.pool_min), "a big enough pool")
	check(m.offers[0].all(func(o): return not GameData.is_tool(o.id)), "animals only")


## Both decks the same (two new players): the pool is topped up, so there's
## still plenty to go round.
func test_the_same_decks_still_make_a_full_pool() -> void:
	var deck := DraftMatch.with_enough([])
	var m := DraftMatch.new(4, {"mode": "turns", "pools": [deck, deck]})
	check_eq(m.shared_pool.size(), int(GameData.draft_rules.turns.pool_min), "topped up to pool_min")


func test_picks_go_in_turn() -> void:
	var m := _match(5)
	var order: Array = GameData.draft_rules.turns.order.map(func(n): return int(n))
	var first := m.first_picker
	var turns := []
	for _i in int(m.rules.picks_per_round) * 2:
		var who := m.turn
		turns.append(0 if who == first else 1)
		check(m.can_pick(1 - who, _first_open(m, who)) != "", "the other player waits")
		check(m.pick(who, _first_open(m, who)), "the player whose turn it is picks")
	check_eq(turns, order, "snake order: first, second, second, first, first, second")


func test_what_one_takes_the_other_cannot() -> void:
	var m := _match(6)
	var who := m.turn
	var slot := _first_open(m, who)
	var id := String(m.offers[0][slot].id)
	m.pick(who, slot)
	check_eq(int(m.claimed[id]), who, "it belongs to who took it")
	check_eq(int(m.offers[1 - who][slot].get("by", -1)), who, "marked on the other's row too")
	check(m.can_pick(1 - who, slot) != "", "the other can't take it")
	check(not m.pick(1 - who, slot), "even if they try")


func test_a_taken_animal_never_comes_back_for_the_other() -> void:
	for seed_value in [11, 12, 13]:
		var m := _match(seed_value)
		var rounds := _play_out(m, seed_value)
		for r in rounds.size():
			var dealt: Dictionary = rounds[r]
			for id in dealt.row:
				check(not dealt.taken.has(id), "seed %d round %d: %s was taken already, not dealt again" % [seed_value, r + 1, id])
		var mine: Array = m.herds[0].map(func(e): return String(e.id))
		var theirs: Array = m.herds[1].map(func(e): return String(e.id))
		for id in mine:
			check(not theirs.has(id), "seed %d: %s in only one army" % [seed_value, id])
			check_eq(int(m.claimed.get(id, -1)), 0, "and it's the one who took it")
		for id in theirs:
			check_eq(int(m.claimed.get(id, -1)), 1, "seed %d: %s taken by side 1" % [seed_value, id])


func test_first_pick_swaps_each_round() -> void:
	var m := _match(21)
	var rounds := _play_out(m, 21)
	check(rounds.size() >= 4, "several rounds")
	for r in rounds.size():
		check_eq(int(rounds[r].first), (int(rounds[0].first) + r) % 2, "round %d's first picker" % (r + 1))
		check_eq(int(rounds[r].turn), int(rounds[r].first), "who picks first has the first turn")


func test_the_fight_starts_by_itself_and_picks_stay() -> void:
	var m := _match(31)
	var who := m.turn
	m.pick(who, _first_open(m, who))
	check(not m.undo(who), "no taking a pick back")
	check(not m.set_ready(who), "no Ready button")
	while m.phase == "pick":
		m.pick(m.turn, _first_open(m, m.turn))
	check_eq(m.phase, "fight", "the last pick starts the fight")
	check_eq(m.ready, [true, true], "both ready")
	check_eq(m.turn, -1, "nobody's turn")
	check_eq(m.herds[0].size() + m.herds[1].size(), int(m.rules.picks_per_round) * 2, "every pick made")


## Classic Draft Duel is as it was: each picks from their own options, at
## the same time.
func test_classic_has_no_turns() -> void:
	var animals := _animals()
	var m := DraftMatch.new(41, {"pools": [DraftMatch.with_enough(animals.slice(0, 8)), DraftMatch.with_enough(animals.slice(8, 16))]})
	check(not m.taking_turns(), "classic")
	check(not is_same(m.offers[0], m.offers[1]), "each their own options")
	check(m.can_pick(0, 0) == "" and m.can_pick(1, 0) == "", "both pick at once")


## Two phones playing Take Turns against each other stay in step.
func test_two_phones_take_turns_the_same() -> void:
	for case in [[51, 0], [52, 6]]:
		var seed_value: int = case[0]
		var links := LoopbackLink.pair(case[1], seed_value)
		var setup := {"mode": "turns"}
		var duels := [DraftMatch.new(seed_value, setup), DraftMatch.new(seed_value, setup)]
		var friends := [FriendMatch.new(duels[0], 0, links[0]), FriendMatch.new(duels[1], 1, links[1])]
		var bots := [DraftBot.new(duels[0], 0, seed_value * 3, 0.8), DraftBot.new(duels[1], 1, seed_value * 5, 0.8)]
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var frames := 0
		while frames < 200000 and not (duels[0].phase == "over" and duels[1].phase == "over"):
			frames += 1
			for p in 2:
				var duel: DraftMatch = duels[p]
				var friend: FriendMatch = friends[p]
				friend.poll(1.0 / 60.0)
				match duel.phase:
					"pick":
						if rng.randf() < 0.3:
							bots[p].pick()
					"fight":
						for _i in 3:
							if not friend.can_step():
								break
							bots[p].update()
							friend.step()
					"round_over":
						if rng.randf() < 0.05:
							duel.next_round()
		var label := "seed %d, delay %d" % case
		check_eq(duels[0].phase, "over", label + ": over on the host's phone")
		check_eq(duels[1].phase, "over", label + ": and on the friend's")
		check_eq(duels[1].wins, duels[0].wins, label + ": the same score")
		check_eq(duels[1].claimed, duels[0].claimed, label + ": the same animals taken by the same players")
		check_eq(FriendMatch.fingerprint(duels[1]), FriendMatch.fingerprint(duels[0]), label + ": the same field at the end")
		for p in 2:
			check(not friends[p].out_of_sync, label + ": phone %d in step" % p)
