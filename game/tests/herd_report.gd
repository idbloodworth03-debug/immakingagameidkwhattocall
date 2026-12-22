extends Node
## What having more of a class is worth at a herd size: two random herds of
## SIZE different cards each (drawn as often as Draft Duel offers each
## rarity) fight, FIGHTS times, every card at its starting level, one group
## each. For each class, the fights one herd had more cards of it than the
## other: how often that herd won (50% = no better to have more of it).
## And the share of fights the loser spent a second or more with animals
## left but none that could reach an enemy (ground animals under fliers).
## SIZE=3 is round 1 of a match (picks_per_round), 6 round 2 and so on: a
## class can be fair in big herds and decide the small ones.
##
## From the repository root:
##   godot --headless --path game res://tests/herd_report.tscn
## SIZE=n,n... cards a herd (default 3,6,9); FIGHTS=n a size (default 400);
## RUN=n draws other fights; TRY="..." tries other numbers for this run only
## (try_numbers.gd); OUT=file saves the report.
const FIGHTS := 400

func _ready() -> void:
	var trying := TryNumbers.apply(OS.get_environment("TRY"))
	var lines := []
	if trying != "":
		lines.append(trying)
	var ids: Array = GameData.card_order.filter(func(id): return not GameData.is_tool(id))
	var weights: Array[float] = []
	var total := 0.0
	for id in ids:
		total += float(GameData.draft_rules.get("rarity_weights", {}).get(GameData.cards[id].rarity, 1))
		weights.append(total)
	var levels := {}
	for id in ids:
		levels[id] = GameData.start_level(GameData.cards[id].rarity)
	var fights := int(OS.get_environment("FIGHTS")) if OS.get_environment("FIGHTS") != "" else FIGHTS
	var sizes := OS.get_environment("SIZE") if OS.get_environment("SIZE") != "" else "3,6,9"
	for size_text in sizes.split(",", false):
		var size := maxi(1, size_text.to_int())
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 * size + int(OS.get_environment("RUN")) * 1000003
		var more_fights := {}
		var more_wins := {}
		var stuck_fights := 0
		var seconds := 0.0
		for i in fights:
			var herds := [[], []]
			var counts := [{}, {}]
			for team in 2:
				var have := {}
				while herds[team].size() < size:
					var roll := rng.randf() * total
					var id := String(ids[-1])
					for k in weights.size():
						if roll < weights[k]:
							id = String(ids[k])
							break
					if have.has(id):
						continue
					have[id] = true
					herds[team].append({"id": id, "stars": 1})
					var cls := GameData.class_of(id)
					counts[team][cls] = int(counts[team].get(cls, 0)) + 1
			var m := DraftMatch.new(rng.randi(), {"levels": [levels, levels]})
			m.herds = herds
			m.picks_left = [0, 0]
			m.picks_made = [[], []]
			m.set_ready(0)
			m.set_ready(1)
			var stuck := [0, 0]
			var guard := 0
			while m.phase == "fight" and guard < 5000:
				m.step()
				guard += 1
				for team in 2:
					if m.sim.none_can_reach(team):
						stuck[team] += 1
			seconds += float(m.fight_tick) / m.sim.tps
			var winner := int(m.last_round.winner)
			if winner < 0:
				continue
			if stuck[1 - winner] >= m.sim.tps:
				stuck_fights += 1
			for cls in GameData.class_order:
				var lead := int(counts[0].get(cls, 0)) - int(counts[1].get(cls, 0))
				if lead != 0:
					more_fights[cls] = int(more_fights.get(cls, 0)) + 1
					if winner == (0 if lead > 0 else 1):
						more_wins[cls] = int(more_wins.get(cls, 0)) + 1
		lines.append("Herds of %d cards: %d fights, %.1f s a fight; in %d%% the loser was left with nothing that could reach an enemy" % [
			size, fights, seconds / fights, roundi(100.0 * stuck_fights / fights)])
		for cls in GameData.class_order:
			lines.append("  more %-15s %4d fights, that herd won %d%%" % [cls, int(more_fights.get(cls, 0)),
				roundi(100.0 * int(more_wins.get(cls, 0)) / maxf(1.0, float(more_fights.get(cls, 0))))])
		print("\n".join(lines.slice(-6)))
	if OS.get_environment("OUT") != "":
		var f := FileAccess.open(OS.get_environment("OUT"), FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
	get_tree().quit()
