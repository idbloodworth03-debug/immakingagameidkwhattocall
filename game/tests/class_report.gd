extends Node
## How the classes do against each other as armies: for every pair of
## classes, armies of CARDS cards of one class (drawn from that class's
## animals as often as Draft Duel offers each rarity, every card at its
## starting level) fight armies of the other, FIGHTS times, sides swapped
## half the time. Prints each class's win rate against each other class, and
## how long the fights take. The counters should show: Tank Destroyers beat
## Tanks, Ranged beat Air, Air beats Tank Destroyers. For tuning, not a
## verdict.
##
## From the repository root:
##   godot --headless --path game res://tests/class_report.tscn
## FIGHTS (default 30), CARDS (default 4); ARENA=<id> fights on that
## arena's ground (terrain.json); OUT=file saves the report. ONLY=class,class
## fights just the pairs with one of those classes in them (a quick look at
## one class while tuning it; the others' averages are then of those pairs).
## TRY="..." tries out other numbers for this run only (try_numbers.gd).
## DETAIL=1 also prints every fight: the armies, who won, how long it took
## and how much of each army was left (herd value, in power points).

func _ready() -> void:
	var fights := int(OS.get_environment("FIGHTS")) if OS.get_environment("FIGHTS") != "" else 30
	var cards := int(OS.get_environment("CARDS")) if OS.get_environment("CARDS") != "" else 4
	var arena := OS.get_environment("ARENA")
	var trying := TryNumbers.apply(OS.get_environment("TRY"))
	var by_class := {}
	for id in GameData.card_order:
		if not GameData.is_tool(id):
			var cls := GameData.class_of(id)
			if not by_class.has(cls):
				by_class[cls] = []
			by_class[cls].append(id)
	var levels := {}
	for id in GameData.card_order:
		levels[id] = GameData.start_level(GameData.cards[id].rarity)
	var weights: Dictionary = GameData.draft_rules.get("rarity_weights", {})
	var pick := func(cls: String, rng: RandomNumberGenerator) -> String:
		var ids: Array = by_class[cls]
		var total := 0.0
		for id in ids:
			total += float(weights.get(GameData.cards[id].rarity, 1))
		var roll := rng.randf() * total
		for id in ids:
			roll -= float(weights.get(GameData.cards[id].rarity, 1))
			if roll <= 0.0:
				return id
		return ids[-1]
	var classes: Array = GameData.class_order
	var only := OS.get_environment("ONLY").split(",", false)
	var rate := {}
	var seconds := 0.0
	var count := 0
	for i in classes.size():
		for j in range(i + 1, classes.size()):
			var a: String = classes[i]
			var b: String = classes[j]
			if not only.is_empty() and not only.has(a) and not only.has(b):
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(a + b)
			var won := 0.0
			for n in fights:
				var armies := [[], []]
				for side in 2:
					var cls: String = [a, b][side]
					for k in cards:
						var id: String = pick.call(cls, rng)
						var found := false
						for entry in armies[side]:
							if entry.id == id:
								entry.squads += 1
								found = true
						if not found:
							armies[side].append({"id": id, "stars": 1, "squads": 1})
				var m := DraftMatch.new(rng.randi(), {"levels": [levels, levels], "arena": arena})
				var swap := n % 2 == 1
				m.herds = [armies[1], armies[0]] if swap else armies
				m.picks_left = [0, 0]
				m.picks_made = [[], []]
				m.set_ready(0)
				m.set_ready(1)
				var guard := 0
				while m.phase == "fight" and guard < 5000:
					m.step()
					guard += 1
				seconds += float(m.fight_tick) / m.sim.tps
				count += 1
				var w := int(m.last_round.winner)
				var a_side := 1 if swap else 0
				if OS.get_environment("DETAIL") != "":
					var names := func(army: Array) -> String:
						return ", ".join(army.map(func(entry): return "%s x%d" % [entry.id, entry.squads]))
					print("%s [%s] vs %s [%s]: %s in %.1f s, left %.1f vs %.1f" % [
						a, names.call(armies[0]), b, names.call(armies[1]),
						"draw" if w < 0 else (a if w == a_side else b), float(m.fight_tick) / m.sim.tps,
						m.sim.herd_value(a_side) / 1000.0, m.sim.herd_value(1 - a_side) / 1000.0])
				won += 1.0 if w == a_side else (0.5 if w < 0 else 0.0)
			rate["%s/%s" % [a, b]] = won / fights
			rate["%s/%s" % [b, a]] = 1.0 - won / fights
	var lines := ["Class report%s: %d fights a pair, %d cards an army, %.1f s a fight on average" % [
		" on " + arena if arena != "" else "", fights, cards, seconds / maxf(1, count)]]
	if trying != "":
		lines.append(trying)
	var head := "%-16s" % "wins vs"
	for b in classes:
		head += "%-10s" % String(b).substr(0, 9)
	lines.append(head)
	for a in classes:
		var row := "%-16s" % a
		var sum := 0.0
		var fought := 0
		for b in classes:
			if a == b or not rate.has("%s/%s" % [a, b]):
				row += "%-10s" % "-"
			else:
				row += "%-10s" % ("%d%%" % roundi(100.0 * float(rate["%s/%s" % [a, b]])))
				sum += float(rate["%s/%s" % [a, b]])
				fought += 1
		row += "  average %d%%" % roundi(100.0 * sum / maxi(1, fought))
		lines.append(row)
	for line in lines:
		print(line)
	if OS.get_environment("OUT") != "":
		var f := FileAccess.open(OS.get_environment("OUT"), FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
	get_tree().quit()
