class_name FrameGovernor
## Keeps a fight smooth on a slower phone. It times every frame by the
## clock, and when too many of the last few ran long (the phone can't draw
## this much 60 times a second), has the 3D animals drawn at fewer pixels:
## a little softer, a lot cheaper (model_stage.gd draws them at scale() of
## its usual size). From its lean step on, the loose parts' springs stop
## too (lean()). When frames have fitted for a while it tries the next step
## back up; a step it has to leave again straight away proved too much, and
## it doesn't try that one again for a good while, so the picture doesn't
## flip back and forth.
##
## One for the whole game (a phone that's slow in one fight is slow in the
## next). Never in a recording or the tests' fixed clock (active()). Only
## how it's drawn: the fight itself is the same on every phone.
## Numbers: feel.json "smooth".

## Which of steps it is on (0: full quality).
static var level := 0
## How many times it has changed step (for the tests and the fps counter).
static var changes := 0
static var _frame := -1
static var _last_usec := 0
static var _clock := 0.0
static var _seen := 0
static var _slow := 0
static var _calm := 0.0
static var _raised_at := -1000.0
## The best step it may try for now, and until when.
static var _best := 0
static var _best_until := 0.0


static func _cfg() -> Dictionary:
	return GameData.feel.get("smooth", {})


## The steps: the share of the 3D layer's usual pixels along each side.
static func steps() -> Array:
	var list: Array = _cfg().get("steps", [1.0])
	return list if not list.is_empty() else [1.0]


## How much of its usual size the 3D layer is drawn at (1: all of it).
static func scale() -> float:
	return clampf(float(steps()[mini(level, steps().size() - 1)]), 0.25, 1.0)


## True from the step where the extras go too (springs on tails and ears).
static func lean() -> bool:
	return level >= int(_cfg().get("lean_from_step", 99))


## True where it may act: switched on, on a real screen, not recording
## (a recording's frames take as long as they take).
static func active() -> bool:
	return bool(_cfg().get("enabled", false)) and DisplayServer.get_name() != "headless" and not OS.has_feature("movie")


## Once a frame (any number of callers): times the frame just gone.
static func tick() -> void:
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return
	var now := Time.get_ticks_usec()
	var gap := frame - _frame
	_frame = frame
	var took := (now - _last_usec) / 1000000.0
	_last_usec = now
	# (Only frames one after another: a gap means nothing was being drawn.)
	if gap == 1 and active():
		feed(took)


## One frame took `seconds`. Frames slower than slow_factor times a 60th of
## a second (target_fps) count as slow; one longer than stall_seconds is a
## stall (a tab switch, a load), not slowness, and starts the count afresh.
static func feed(seconds: float) -> void:
	var c := _cfg()
	if seconds > float(c.get("stall_seconds", 0.25)) or seconds <= 0.0:
		_seen = 0
		_slow = 0
		return
	_clock += seconds
	_seen += 1
	if seconds > float(c.get("slow_factor", 1.2)) / maxf(1.0, float(c.get("target_fps", 60.0))):
		_slow += 1
	if _seen < int(c.get("window_frames", 40)):
		return
	var share := float(_slow) / float(_seen)
	_seen = 0
	_slow = 0
	if _clock >= _best_until:
		_best = 0
	if share >= float(c.get("slow_share", 0.5)):
		_calm = 0.0
		if level < steps().size() - 1:
			# Straight after a step up: that step is too much for now.
			if _clock - _raised_at <= float(c.get("trial_seconds", 5.0)):
				_best = level + 1
				_best_until = _clock + float(c.get("retry_seconds", 45.0))
			level += 1
			changes += 1
	elif share <= float(c.get("calm_share", 0.1)):
		_calm += 1.0
		if level > _best and _calm * float(c.get("window_frames", 40)) / maxf(1.0, float(c.get("target_fps", 60.0))) >= float(c.get("raise_after_seconds", 8.0)):
			level -= 1
			changes += 1
			_raised_at = _clock
			_calm = 0.0
	else:
		_calm = 0.0


## Back to full quality with nothing remembered (the tests).
static func reset() -> void:
	level = 0
	changes = 0
	_clock = 0.0
	_seen = 0
	_slow = 0
	_calm = 0.0
	_raised_at = -1000.0
	_best = 0
	_best_until = 0.0
