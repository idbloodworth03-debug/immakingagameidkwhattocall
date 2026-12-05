class_name LoopbackLink
extends FriendLink
## Two links joined in memory, for tests: what one sends, the other
## receives, as JSON text (so numbers come out as they would over the
## wire), `delay` polls later (or a random number of polls up to it, with a
## seed), still in order.

var other: WeakRef = null
var delay := 0
var rng: RandomNumberGenerator = null
var _inbox: Array = []  # [the poll it arrives on, its text]
var _polls := 0


## Two links joined to each other, open. Keep both: each holds the other
## only weakly.
static func pair(delay_polls := 0, seed_value := -1) -> Array:
	var a := LoopbackLink.new()
	var b := LoopbackLink.new()
	a.other = weakref(b)
	b.other = weakref(a)
	for i in 2:
		var l: LoopbackLink = [a, b][i]
		l.state = "open"
		l.delay = delay_polls
		if seed_value >= 0:
			l.rng = RandomNumberGenerator.new()
			l.rng.seed = seed_value * 2 + i
	return [a, b]


func send(message: Dictionary) -> void:
	if state != "open":
		return
	var o: LoopbackLink = other.get_ref() if other != null else null
	if o == null or o.state != "open":
		return
	var wait := delay if rng == null else rng.randi_range(0, delay)
	var at := o._polls + wait
	if not o._inbox.is_empty():
		at = maxi(at, int(o._inbox.back()[0]))
	o._inbox.append([at, JSON.stringify(message)])


func poll() -> Array:
	_polls += 1
	var out := []
	while not _inbox.is_empty() and int(_inbox[0][0]) <= _polls:
		out.append(JSON.parse_string(String(_inbox.pop_front()[1])))
	return out


func close() -> void:
	if state == "closed":
		return
	state = "closed"
	var o: LoopbackLink = other.get_ref() if other != null else null
	if o != null and o.state != "closed":
		o.state = "closed"
		o.problem = "Your friend left"
