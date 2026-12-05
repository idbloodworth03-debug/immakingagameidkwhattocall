extends TestCase
## Playing a friend (scripts/net/): two phones, each running its own copy
## of the match and hearing the other's moves late and at odd moments, play
## exactly the same match.


## Two phones joined by a line that holds each message back up to `delay`
## polls. Each phone's computer player plays its own team on it, at its own
## pace (`pace`: the share of frames it gets to act on), each side with
## TOOLS to use in its fights (a fight move that goes off a moment after
## it's pressed). Plays to the end and returns both phones' matches and
## FriendMatches.
const TOOLS := [["net", "air_horn"], ["medkit", "signal_flare"]]


func _play(seed_value: int, delay: int, pace: Array, levels := [{}, {}]) -> Dictionary:
	borrow_tools()
	var links := LoopbackLink.pair(delay, seed_value)
	var setup := {"levels": levels}
	var duels := [DraftMatch.new(seed_value, setup), DraftMatch.new(seed_value, setup)]
	for duel: DraftMatch in duels:
		duel.tools = TOOLS.duplicate(true)
	var friends := [FriendMatch.new(duels[0], 0, links[0]), FriendMatch.new(duels[1], 1, links[1])]
	var bots := [DraftBot.new(duels[0], 0, seed_value * 3, 0.8), DraftBot.new(duels[1], 1, seed_value * 5, 0.8)]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# Each phone's tools used: [round, the fight tick it went off on, team, tool].
	var used := [[], []]
	var read := [0, 0]
	var frames := 0
	while frames < 200000 and not (duels[0].phase == "over" and duels[1].phase == "over"):
		frames += 1
		for p in 2:
			var duel: DraftMatch = duels[p]
			var friend: FriendMatch = friends[p]
			friend.poll(1.0 / 60.0)
			if rng.randf() > float(pace[p]):
				continue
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
						for e in duel.events.slice(read[p]):
							if e.type == "tool":
								used[p].append([duel.round_number, duel.fight_tick, int(e.team), String(e.id)])
						read[p] = duel.events.size()
				"round_over":
					if rng.randf() < 0.05:
						duel.next_round()
	# (Whatever is still on its way arrives.)
	for _i in delay + 2:
		for p in 2:
			friends[p].poll(1.0 / 60.0)
	return {"duels": duels, "friends": friends, "links": links, "frames": frames, "used": used}


func _tools_used(duel: DraftMatch, team: int) -> int:
	return duel.events.filter(func(e): return e.type == "tool" and int(e.team) == team).size()


func test_two_phones_play_the_same_match() -> void:
	for case in [[11, 0, [1.0, 1.0]], [12, 4, [1.0, 0.6]], [13, 9, [0.5, 1.0]]]:
		var got := _play(case[0], case[1], case[2])
		var a: DraftMatch = got.duels[0]
		var b: DraftMatch = got.duels[1]
		var label := "seed %d, delay %d" % [case[0], case[1]]
		check_eq(a.phase, "over", label + ": the host's match ends")
		check_eq(b.phase, "over", label + ": the friend's match ends")
		check_eq(b.wins, a.wins, label + ": the same score on both phones")
		check_eq(b.match_winner(), a.match_winner(), label + ": the same winner")
		check_eq(FriendMatch.fingerprint(b), FriendMatch.fingerprint(a), label + ": the same field at the end")
		for p in 2:
			var friend: FriendMatch = got.friends[p]
			check(not friend.out_of_sync, label + ": phone %d never out of step" % p)
			check_eq(friend.fights_checked(), a.round_number, label + ": every fight checked on phone %d" % p)
		for team in 2:
			check(_tools_used(a, team) > 0, label + ": team %d used its tools" % team)
			check_eq(_tools_used(b, team), _tools_used(a, team), label + ": team %d's tools on both phones" % team)


## A tool goes off input_delay_ticks after it's pressed, at the same tick
## on both phones.
func test_a_tool_goes_off_at_the_same_tick() -> void:
	var got := _play(21, 5, [1.0, 0.7])
	check(not got.used[0].is_empty(), "tools were used")
	check_eq(got.used[1], got.used[0], "each on the same round and tick on both phones")
	check_eq(got.duels[1].sim.tick, got.duels[0].sim.tick, "the same number of fight ticks")


## The armies come out the same whatever order the two players' picks are
## made in (each phone hears the other's at its own moment).
func test_order_of_picks_does_not_matter() -> void:
	var one := DraftMatch.new(31)
	var two := DraftMatch.new(31)
	var starters := [["brown_bear", "lion", "gray_squirrel"], ["giant_panda", "wild_boar", "raccoon"]]
	var slot := func(m: DraftMatch, team: int, id: String) -> int:
		for i in m.offers[team].size():
			if m.offers[team][i].id == id:
				return i
		return -1
	# One: the host picks everything first. Two: turn about, the friend first.
	for team in 2:
		for id in starters[team]:
			one.pick(team, slot.call(one, team, id))
	for i in 3:
		for team in [1, 0]:
			two.pick(team, slot.call(two, team, starters[team][i]))
	for m in [one, two]:
		m.set_ready(0)
		m.set_ready(1)
		while m.phase == "fight":
			m.step()
	check_eq(two.wins, one.wins, "the same result")
	check_eq(FriendMatch.fingerprint(two), FriendMatch.fingerprint(one), "the same fight")


## The friend's picks for a round that hasn't started on this phone wait
## for it.
func test_moves_for_a_later_round_wait() -> void:
	var links := LoopbackLink.pair()
	var duel := DraftMatch.new(41)
	var friend := FriendMatch.new(duel, 0, links[0])
	var other: LoopbackLink = links[1]
	other.send({"t": "move", "r": 2, "k": "ready", "a": []})
	friend.poll(0.1)
	check(not duel.ready[1], "round 2's move waits while round 1 is picked")
	check(not friend.out_of_sync, "and that's fine")


func test_a_move_that_cannot_be_made_is_noticed() -> void:
	var links := LoopbackLink.pair()
	var duel := DraftMatch.new(42)
	var friend := FriendMatch.new(duel, 0, links[0])
	(links[1] as LoopbackLink).send({"t": "move", "r": 1, "k": "ready", "a": []})
	friend.poll(0.1)
	check(friend.out_of_sync, "the friend can't be ready with picks left: out of step")


func test_leaving_tells_the_friend() -> void:
	var links := LoopbackLink.pair()
	var friends := [FriendMatch.new(DraftMatch.new(43), 0, links[0]), FriendMatch.new(DraftMatch.new(43), 1, links[1])]
	friends[1].leave()
	friends[0].poll(0.1)
	check(friends[0].left, "the host hears the friend has gone")


func test_a_quiet_friend_has_left() -> void:
	var links := LoopbackLink.pair()
	var friend := FriendMatch.new(DraftMatch.new(44), 0, links[0])
	for _i in 20:
		friend.poll(1.0)
	check(friend.left, "nothing heard for a while: gone")


# --- Setting up ----------------------------------------------------------------

func _about(name: String, deck: Array, build := "v1.5.1") -> Dictionary:
	return {"protocol": 1, "build": build, "name": name, "icon": "", "trophies": 0, "deck": deck,
		"levels": {deck[0]: 3}}


func test_both_phones_set_up_the_same_match() -> void:
	var links := LoopbackLink.pair(2, 51)
	var host := FriendSession.new(links[0], true, _about("Host", DraftMatch.with_enough(["brown_bear", "lion"])))
	var guest := FriendSession.new(links[1], false, _about("Guest", DraftMatch.with_enough(["giant_panda", "raccoon"])))
	for _i in 50:
		host.poll()
		guest.poll()
	check(host.is_ready() and guest.is_ready(), "both set up")
	check_eq(guest.seed_value, host.seed_value, "the same seed")
	check_eq(String(host.theirs.name), "Guest", "the host knows the friend")
	check_eq(String(guest.theirs.name), "Host", "and the friend the host")
	check_eq(host.team(), 0, "the host plays team 0")
	check_eq(guest.team(), 1, "the friend team 1")
	var a := host.make_match()
	var b := guest.make_match()
	check_eq(b.offers, a.offers, "the same offers on both phones")
	check_eq(b.pools, a.pools, "the same decks")
	check(a.pools[0].has("brown_bear") and a.pools[1].has("giant_panda"), "each side picks from its own deck")
	check_eq(a.sim.level_of(0, "brown_bear"), 3, "the host's levels for team 0")


func test_different_builds_cannot_play() -> void:
	var links := LoopbackLink.pair()
	var host := FriendSession.new(links[0], true, _about("Host", DraftMatch.with_enough([]), "v1.5.1"))
	var guest := FriendSession.new(links[1], false, _about("Guest", DraftMatch.with_enough([]), "v1.5.2"))
	for _i in 10:
		host.poll()
		guest.poll()
	check(host.problem != "", "the host is told")
	check(guest.problem != "", "and so is the friend")
	check(not host.is_ready(), "no match")


## The host's first moves can arrive with the start: they're kept for the
## match.
func test_first_moves_with_the_start_are_kept() -> void:
	var links := LoopbackLink.pair(0)
	var host := FriendSession.new(links[0], true, _about("Host", DraftMatch.with_enough([])))
	var guest := FriendSession.new(links[1], false, _about("Guest", DraftMatch.with_enough([])))
	host.poll()
	guest.poll()
	host.poll()  # hears hello, sends the start
	var host_match := FriendMatch.new(host.make_match(), 0, links[0], host.leftover)
	host_match.duel.pick(0, 0)
	guest.poll()
	check(guest.is_ready(), "set up")
	var guest_match := FriendMatch.new(guest.make_match(), 1, links[1], guest.leftover)
	guest_match.poll(0.0)
	check_eq(guest_match.duel.herds[0].size(), 1, "the host's first pick made it")


# --- Seen from either side ---------------------------------------------------------

func _host_node() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_child(tree.root.get_child_count() - 1)


## The friend who joined plays side 1 and sees the field turned half round:
## their own army at the bottom, as in any match. Taps land where they're
## made, and the arena itself isn't turned.
func test_the_friend_who_joined_sees_their_army_at_the_bottom() -> void:
	var duel := DraftMatch.new(61)
	for team in 2:
		for _i in 3:
			DraftBot.new(duel, team, 61 + team, 0.8).pick()
	duel.set_ready(0)
	duel.set_ready(1)
	var field := BattleField.new()
	field.sim = duel.sim
	field.size = Vector2(720, 1100)
	_host_node().add_child(field)
	var bottom_team := {}
	var corners := {}
	for home in 2:
		BattleField.home_team = home
		var ys := [0.0, 0.0]
		for team in 2:
			var units := duel.sim.units(team)
			for f: BattleSim.Fighter in units:
				ys[team] += field.to_screen(f.x, f.y).y / units.size()
		bottom_team[home] = 0 if ys[0] > ys[1] else 1
		var spot := Vector2(1234, 5678)
		var back := field.screen_to_field(field.to_screen(spot.x, spot.y))
		check(back.distance_to(spot) < 0.01, "side %d: a point comes back where it was" % home)
		var tapped := field.to_field(field.to_screen(spot.x, spot.y))
		check_eq(tapped, Vector2i(spot), "side %d: a tap lands where it's made" % home)
		corners[home] = [field.view_to_screen(0, 0), field.to_screen(0, 0)]
		check_eq(BattleField.team_color(home), BattleField.own_color(), "side %d's own army in the player's color" % home)
	BattleField.home_team = 0
	check_eq(bottom_team[0], 0, "the host's army at the bottom on the host's phone")
	check_eq(bottom_team[1], 1, "the friend's army at the bottom on the friend's phone")
	check_eq(corners[1][0], corners[0][0], "the arena drawn the same way up on both")
	check(corners[1][1].distance_to(corners[0][1]) > 100.0, "the fight's corner turned round")
	field.free()
