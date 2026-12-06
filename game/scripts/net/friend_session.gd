class_name FriendSession
extends RefCounted
## Setting up a match against a friend, from the moment the phones are
## connected to the first pick: both say hello (who they are, their deck and
## card levels, which build of the game they run), then the host picks the
## seed. Carried from the friend screen to the match (`current`).
##
## Both phones must run the same build: the fights are worked out on each
## phone, so the same rules and numbers have to be on both.

## The session the match screen picks up (null: a match against a rival).
static var current: FriendSession = null

var link: FriendLink
var host := false
## What this phone tells the friend, and what the friend told it (as it came
## over the line): "name", "icon", "banner", "level" (Ranger level),
## "trophies", "deck" (the cards they pick from), "levels" (card id ->
## level), "build", "protocol".
var mine: Dictionary = {}
var theirs: Dictionary = {}
var seed_value := -1
## The kind of Draft Duel: "classic" or "turns" (Pick It). The host's
## choice, sent with the start.
var mode := "classic"
## The arena the match is played in (its ground, Terrain): the host's, sent
## with the start.
var arena_id := ""
## Why it can't go on, in words for the screen ("" while all is well).
var problem := ""
## What arrived after the start (the friend's first moves), for the match.
var leftover: Array = []
var _hello_sent := false


func _init(line: FriendLink, hosting: bool, about_me: Dictionary, play_mode := "classic") -> void:
	link = line
	host = hosting
	mode = "turns" if play_mode == "turns" else "classic"
	arena_id = String(GameData.get_arena(Profile.arena_index()).get("id", ""))
	# (Through JSON and back, as the friend will see it: both phones then set
	# up the match from exactly the same numbers.)
	mine = JSON.parse_string(JSON.stringify(about_me))


## This player, for the friend: their name, icon, banner and Ranger level,
## their deck and card levels, and this build.
static func about_me() -> Dictionary:
	var deck: Array = DraftMatch.with_enough(Profile.get_deck() + Profile.owned_tools())
	return {
		"protocol": int(GameData.online.get("protocol", 1)), "build": BuildInfo.text(),
		"name": Profile.get_player_name(), "icon": String(Profile.data.get("icon", "")),
		"banner": String(Profile.data.get("banner", "")), "level": int(Profile.ranger_info().get("level", 1)),
		"trophies": int(Profile.data.get("trophies", 0)), "deck": deck, "levels": Profile.card_levels(),
	}


## Keeps the setup going: call it every frame until is_ready() or there's a
## problem.
func poll() -> void:
	if problem != "":
		return
	if not link.is_open():
		link.poll()
		if link.state == "closed":
			problem = link.problem if link.problem != "" else "Lost the connection"
		return
	if not _hello_sent:
		_hello_sent = true
		var hello := mine.duplicate()
		hello["t"] = "hello"
		link.send(hello)
	for m in link.poll():
		if is_ready():
			leftover.append(m)
		elif m is Dictionary:
			_hear(m)
	if link.state == "closed" and problem == "":
		problem = link.problem if link.problem != "" else "Lost the connection"


func is_ready() -> bool:
	return problem == "" and seed_value >= 0 and not theirs.is_empty()


## This phone's team: the host plays team 0.
func team() -> int:
	return 0 if host else 1


## The match, the same on both phones: the host's deck and levels as team 0.
func make_match() -> DraftMatch:
	var sides := [mine, theirs] if host else [theirs, mine]
	var setup := {
		"levels": [_levels(sides[0]), _levels(sides[1])],
		"pools": [_deck(sides[0]), _deck(sides[1])],
		"banned": [],
		"mode": mode,
		"arena": arena_id,
	}
	return DraftMatch.new(seed_value, setup)


func _hear(m: Dictionary) -> void:
	match String(m.get("t", "")):
		"hello":
			theirs = m.duplicate()
			theirs.erase("t")
			if int(theirs.get("protocol", 0)) != int(mine.get("protocol", 1)) or String(theirs.get("build", "")) != String(mine.get("build", "")):
				problem = "You and your friend have different versions of the game (%s and %s). Both close the game and open it again to update." % [String(mine.get("build", "?")), String(theirs.get("build", "?"))]
				return
			if host:
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				seed_value = rng.randi_range(1, 2000000000)
				link.send({"t": "start", "seed": seed_value, "mode": mode, "arena": arena_id})
		"start":
			if not host:
				seed_value = int(m.get("seed", -1))
				mode = "turns" if String(m.get("mode", "classic")) == "turns" else "classic"
				var arena := String(m.get("arena", ""))
				arena_id = arena if GameData.arena_index_by_id.has(arena) else ""


## Card levels as whole numbers (they come over the line as JSON numbers).
static func _levels(side: Dictionary) -> Dictionary:
	var out := {}
	var levels: Variant = side.get("levels", {})
	if levels is Dictionary:
		for id in levels:
			out[String(id)] = int(levels[id])
	return out


static func _deck(side: Dictionary) -> Array:
	var out := []
	var deck: Variant = side.get("deck", [])
	if deck is Array:
		for id in deck:
			out.append(String(id))
	return out
