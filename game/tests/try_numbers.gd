class_name TryNumbers
extends RefCounted
## Tries out balance numbers in a report without touching the data files:
## the reports (class_report, power_report, draft_report, herd_report) read
## the TRY environment variable and change the loaded data for that run
## only. Several changes are separated by ";":
##   classes.<class>.<key>=<value>     a class's own number or word
##                                     (classes.json "classes":
##                                     air.low_seconds, air.low_back=true,
##                                     tank.targets=ground_low...)
##   counters.<from>><to>=<percent>    extra damage from one class to
##                                     another (0 takes it away)
##   squads.<class>.<key>=<number>     what a card of that class carries
##                                     (hp_pct, damage_pct)
##   tune.<card>=<percent>             a card's whole group (groups.tune)
##   card.<card>.<stat>=<number>       a card's own stat (hp, damage,
##                                     hit_speed)
##   scale.<card>=<factor>             a card's health and bite times this
##   style.<card>.<key>=<number>       a number of a card's attack style
##   bot.needs=0                       the computer drafts without looking
##                                     at classes (draft_rules.json bot
##                                     needs emptied)
##   bot.<key>=<number>                another of the computer's numbers
## For example:
##   TRY="classes.air.low_seconds=0.8;counters.tank_destroyer>air=-40"

## A number, true, false or else the word itself.
static func _value(text: String) -> Variant:
	if text == "true" or text == "false":
		return text == "true"
	return float(text) if text.is_valid_float() else text


## Applies the changes in `spec` (TRY's format) and returns one line saying
## what was changed ("" for none).
static func apply(spec: String) -> String:
	var done := []
	for part in spec.split(";", false):
		var bits := part.strip_edges().split("=")
		if bits.size() != 2:
			push_error("TRY: can't read \"%s\"" % part)
			continue
		var path := bits[0].split(".")
		var value := float(bits[1])
		match path[0]:
			"classes":
				GameData.classes[path[1]][path[2]] = _value(bits[1])
			"counters":
				var pair := path[1].split(">")
				var found := false
				var counters: Array = GameData.class_rules.counters
				for counter in counters:
					if counter.from == pair[0] and counter.to == pair[1]:
						counter.pct = int(value)
						found = true
				if not found:
					counters.append({"from": pair[0], "to": pair[1], "pct": int(value)})
			"squads":
				GameData.class_rules.squads[path[1]][path[2]] = value
			"tune":
				GameData.class_rules.groups.tune[path[1]] = int(value)
			"card":
				GameData.cards[path[1]].stats[path[2]] = value
			"scale":
				var stats: Dictionary = GameData.cards[path[1]].stats
				stats.hp = roundi(float(stats.hp) * value)
				stats.damage = roundi(float(stats.damage) * value)
			"style":
				GameData.styles[path[1]][path[2]] = value
			"bot":
				if path[1] == "needs":
					GameData.draft_rules.bot.needs = {}
				else:
					GameData.draft_rules.bot[path[1]] = value
			_:
				push_error("TRY: nothing called \"%s\"" % path[0])
				continue
		done.append(part.strip_edges())
	return "" if done.is_empty() else "Trying: " + "; ".join(done)
