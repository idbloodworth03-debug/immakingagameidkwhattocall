class_name FriendMatch
extends RefCounted
## A Draft Duel against a friend on another phone. Both phones run the same
## DraftMatch from the same seed (FriendSession sets it up), with the host as
## team 0, and send each other only their own moves (over a FriendLink):
##
## - Picking: a move (pick, star, reinforce, undo, ready) is made at once on
##   the phone that made it, and on the other as soon as it arrives. The
##   armies come out the same whatever order the two players' moves arrive
##   in (DraftMatch numbers its units afresh each time they line up).
## - Fighting: the War Horn (or a tool) goes off input_delay_ticks fight
##   ticks after it's pressed (online.json), at that same tick on both
##   phones. Each phone tells the other how far its moves are sent ("at":
##   every move up to that tick has gone), and never steps past what it has
##   heard from the other. So neither runs more than input_delay_ticks ahead,
##   and both play exactly the same fight.
## - After each fight both phones swap a fingerprint of the field; if they
##   ever differ, `out_of_sync` (it shouldn't happen).
##
## The screen makes moves on the DraftMatch as usual (DraftMatch tells this
## of them), calls poll() every frame and steps the fight with step() while
## can_step(). Messages: a Dictionary with "t" (what it is) and, for the
## match's own, "r" (the round).

var duel: DraftMatch
var link: FriendLink
## The team this phone plays (0: the host), and the friend's.
var me := 0
var them := 1
## How many fight ticks after it's pressed a fight move goes off.
var delay := 6
## The friend has left, or the line dropped.
var left := false
## The friend left after their match was over (nothing more to come).
var friend_finished := false
## The two phones' fights came out differently.
var out_of_sync := false

## The friend's picking moves, waiting for their round: {"r", "k", "a"}.
var _queued: Array = []
## Fight moves to make, by round: {"s": tick, "team", "k", "a"}.
var _due := {}
## By round: the last tick the friend's moves are all sent up to.
var _their_at := {}
## By round: the last tick this phone has said its moves are sent up to.
var _told := {}
## By round: [this phone's fingerprint, the friend's] once each is known.
var _sums := {}
## Moves made on the friend's behalf (or due ones) aren't sent back.
var _replaying := false
## This phone's fight moves pressed but not gone off yet ("rally", "tool<n>").
var _pending := {}
var _quiet := 0.0
var _ping_left := 0.0


func _init(draft: DraftMatch, team: int, line: FriendLink, heard_already: Array = []) -> void:
	duel = draft
	me = team
	them = 1 - team
	link = line
	delay = maxi(1, int(GameData.online.get("input_delay_ticks", 6)))
	duel.watch(self)
	for m in heard_already:
		_hear(m)
	_catch_up()


# --- Called by DraftMatch ----------------------------------------------------

## True for this phone's own fight moves: they go off a few ticks later.
func holds(team: int) -> bool:
	return team == me and not _replaying


## A move this phone made: off it goes to the friend.
func moved(team: int, kind: String, args: Array) -> void:
	if team != me or _replaying:
		return
	link.send({"t": "move", "r": duel.round_number, "k": kind, "a": args})


## A fight move this phone made: it goes off `delay` ticks from now, on
## both phones.
func later(team: int, kind: String, args: Array) -> bool:
	var key := _key(kind, args)
	if _pending.has(key):
		return false
	_pending[key] = true
	var at := duel.fight_tick + delay
	_due_now(duel.round_number).append({"s": at, "team": team, "k": kind, "a": args})
	link.send({"t": "act", "r": duel.round_number, "s": at, "k": kind, "a": args})
	return true


# --- Called by the screen ----------------------------------------------------

## Hears the friend and keeps the line going. Call it every frame.
func poll(delta: float) -> void:
	_ping_left -= delta
	if _ping_left <= 0.0 and link.is_open():
		_ping_left = float(GameData.online.get("ping_seconds", 1.0))
		link.send({"t": "ping"})
	var heard := link.poll()
	_quiet = 0.0 if not heard.is_empty() else _quiet + delta
	for m in heard:
		_hear(m)
	if link.state == "closed" or _quiet > float(GameData.online.get("quiet_seconds", 12.0)):
		left = true
	_catch_up()


## True while the fight can take its next step (the friend's moves for it
## have all arrived).
func can_step() -> bool:
	return duel.phase == "fight" and int(_their_at.get(duel.round_number, delay - 1)) >= duel.fight_tick


## The fight is waiting for the friend's phone.
func waiting() -> bool:
	return duel.phase == "fight" and not can_step()


## One fight tick: the moves due at it (team 0's first), then the step.
func step() -> void:
	if not can_step():
		return
	var round_now := duel.round_number
	var now: Array = _due_now(round_now).filter(func(d): return int(d.s) == duel.fight_tick)
	now.sort_custom(func(a, b): return int(a.team) < int(b.team))
	_replaying = true
	for d in now:
		_make(int(d.team), String(d.k), d.a)
		if int(d.team) == me:
			_pending.erase(_key(String(d.k), d.a))
	_replaying = false
	duel.step()
	if duel.phase != "fight":
		_fight_over(round_now)
	_tell_at()


## This phone pressed it and it hasn't gone off yet ("rally", or "tool" with
## its index).
func is_pending(kind: String, index := 0) -> bool:
	return _pending.has(_key(kind, [index]))


## Leaving the match: tells the friend (and whether this phone's match was
## over), and hangs up.
func leave() -> void:
	if link.is_open():
		link.send({"t": "bye", "done": duel.is_over()})
	link.close()
	duel.watch(null)
	left = true


## How many fights both phones have checked against each other (and found
## the same).
func fights_checked() -> int:
	var n := 0
	for r in _sums:
		var pair: Array = _sums[r]
		if pair[0] != null and pair[1] != null and pair[0] == pair[1]:
			n += 1
	return n


## A fingerprint of the match as it stands: the score, the clock and every
## animal still standing.
static func fingerprint(draft: DraftMatch) -> int:
	var parts := [draft.round_number, draft.wins, draft.sim.tick, draft.wiped_at]
	for f: BattleSim.Fighter in draft.sim.fighters:
		if f.alive:
			parts.append([f.uid, f.team, f.card.id, f.hp, f.x, f.y])
	return str(parts).hash()


# --- Inside ------------------------------------------------------------------

func _hear(m: Variant) -> void:
	if not m is Dictionary:
		return
	match String(m.get("t", "")):
		"move":
			_queued.append(m)
		"act":
			_due_now(int(m.get("r", 0))).append({"s": int(m.get("s", 0)), "team": them, "k": String(m.get("k", "")), "a": m.get("a", [])})
		"at":
			var r := int(m.get("r", 0))
			_their_at[r] = maxi(int(_their_at.get(r, -1)), int(m.get("f", -1)))
		"sum":
			_sum(int(m.get("r", 0)), 1, int(m.get("h", 0)))
		"bye":
			left = true
			friend_finished = bool(m.get("done", false))


## The friend's picking moves for this round's picking (later rounds' wait).
func _catch_up() -> void:
	while not _queued.is_empty():
		var m: Dictionary = _queued[0]
		var r := int(m.get("r", 0))
		if r > duel.round_number or (r == duel.round_number and duel.phase != "pick"):
			break
		_queued.pop_front()
		if r < duel.round_number:
			out_of_sync = true  # (too late for its round: can't happen in order)
			continue
		_replaying = true
		var made := _make(them, String(m.get("k", "")), m.get("a", []))
		_replaying = false
		if not made:
			out_of_sync = true


func _make(team: int, kind: String, args: Variant) -> bool:
	var a: Array = args if args is Array else []
	var n := func(i: int) -> int: return int(a[i]) if i < a.size() else -1
	match kind:
		"pick":
			return duel.pick(team, n.call(0), n.call(1), a.size() > 2 and bool(a[2]))
		"star":
			return duel.star(team, n.call(0))
		"reinforce":
			return duel.reinforce(team, n.call(0))
		"undo":
			return duel.undo(team)
		"ready":
			return duel.set_ready(team)
		"rally":
			return duel.rally(team, n.call(0), n.call(1))
		"tool":
			return duel.use_tool(team, n.call(0), n.call(1), n.call(2))
	return false


func _tell_at() -> void:
	if duel.phase != "fight":
		return
	var r := duel.round_number
	var at := duel.fight_tick + delay - 1
	if at > int(_told.get(r, -1)):
		_told[r] = at
		link.send({"t": "at", "r": r, "f": at})


func _fight_over(round_now: int) -> void:
	_pending.clear()
	var mine := fingerprint(duel)
	link.send({"t": "sum", "r": round_now, "h": mine})
	_sum(round_now, 0, mine)


func _sum(round_now: int, side: int, value: int) -> void:
	var pair: Array = _sums.get(round_now, [null, null])
	pair[side] = value
	_sums[round_now] = pair
	if pair[0] != null and pair[1] != null and pair[0] != pair[1]:
		out_of_sync = true


func _due_now(round_now: int) -> Array:
	if not _due.has(round_now):
		_due[round_now] = []
	return _due[round_now]


static func _key(kind: String, args: Variant) -> String:
	if kind == "tool":
		return "tool%d" % (int(args[0]) if args is Array and not args.is_empty() else 0)
	return kind
