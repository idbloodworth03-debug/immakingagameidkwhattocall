class_name PeerLink
extends FriendLink
## The real line between two phones (web only): WebRTC, straight from one
## browser to the other. To find each other, both first meet on a free
## public PeerJS signaling server (online.json "signal_url"): the host
## waits there under its code (id_prefix + the code), the joiner sends it an
## offer, and the two swap what WebRTC needs to connect (the offer and
## answer, and the ways each can be reached, with STUN servers ("ice_servers")
## to find a way through home routers). Once connected the signaling server
## is left: messages go phone to phone, as JSON text on one ordered,
## reliable data channel.
##
## The signaling server's protocol (PeerJS): connect to
## <signal_url>?key=&id=&token=; it answers OPEN (or ID-TAKEN, ERROR);
## send it {"type": "HEARTBEAT"} every few seconds; OFFER, ANSWER and
## CANDIDATE with a "dst" id go to that peer, arriving with "src" set (or
## EXPIRE comes back if nobody has that id). The public server only passes
## them on in the shape the PeerJS library itself sends (it hangs up on any
## other): an offer or answer as {"sdp": {"type", "sdp"}, "type": "data",
## "connectionId", ...}, a candidate as {"candidate": {"candidate", "sdpMid",
## "sdpMLineIndex"}, "type": "data", "connectionId"}.

## The code the host shows and the joiner types in.
var code := ""
var hosting := false
## Why it closed or failed, for the screen: "" (fine), "taken" (that code is
## in use: pick another), "no_game" (nobody is hosting that code), "failed".
var problem_kind := ""

var _settings: Dictionary
var _ws := WebSocketPeer.new()
var _rtc: WebRTCPeerConnection = null
var _channel: WebRTCDataChannel = null
var _my_id := ""
var _friend_id := ""
var _signal_open := false
var _remote_set := false
var _candidates: Array = []  # the friend's, until its description is in
var _heartbeat_left := 0.0
var _connect_left := -1.0  # counting down once there's a friend to reach
var _last_ms := 0
## This connection's name on the signaling server (PeerJS's "connectionId").
var _connection_id := ""


## A new code: code_digits digits, not starting with 0.
static func new_code() -> String:
	var digits := maxi(3, int(GameData.online.get("code_digits", 4)))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var text := str(rng.randi_range(1, 9))
	for _i in digits - 1:
		text += str(rng.randi_range(0, 9))
	return text


## Waits under `code` for a friend to join.
static func host(game_code: String) -> PeerLink:
	return PeerLink.new(game_code, true)


## Joins the friend hosting `code`.
static func join(game_code: String) -> PeerLink:
	return PeerLink.new(game_code, false)


func _init(game_code: String, as_host: bool) -> void:
	_settings = GameData.online
	code = game_code
	hosting = as_host
	var prefix := String(_settings.get("id_prefix", "denduel-"))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_my_id = prefix + code if hosting else "%sj%08x" % [prefix, rng.randi()]
	_connection_id = "dc_%08x" % rng.randi()
	var token := "%08x%08x" % [rng.randi(), rng.randi()]
	var url := "%s?key=%s&id=%s&token=%s&version=1.5.4" % [_signal_url(), String(_settings.get("signal_key", "peerjs")), _my_id, token]
	_last_ms = Time.get_ticks_msec()
	if _ws.connect_to_url(url) != OK:
		_fail("failed", "Couldn't reach the game server. Check your internet connection.")


## The signaling server: online.json's, or for testing (dev tools on) the
## page's own ?signal= (e.g. a local PeerJS server).
func _signal_url() -> String:
	if OS.has_feature("web") and (OS.is_debug_build() or GameData.testing.get("show_dev_tools", false)):
		var given: Variant = JavaScriptBridge.eval("(new URLSearchParams(window.location.search)).get('signal') || ''", true)
		if given is String and String(given) != "":
			return String(given)
	return String(_settings.get("signal_url", "wss://0.peerjs.com/peerjs"))


func send(message: Dictionary) -> void:
	if state == "open" and _channel != null and _channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
		_channel.put_packet(JSON.stringify(message).to_utf8_buffer())


func poll() -> Array:
	var now := Time.get_ticks_msec()
	var delta := (now - _last_ms) / 1000.0
	_last_ms = now
	var out := []
	if state == "closed":
		return out
	_poll_signal(delta)
	if _rtc != null:
		_rtc.poll()
		var rtc_state := _rtc.get_connection_state()
		if rtc_state == WebRTCPeerConnection.STATE_FAILED or (state == "open" and rtc_state == WebRTCPeerConnection.STATE_CLOSED):
			_fail("failed", "Lost the connection to your friend." if state == "open" else "Couldn't connect to your friend's phone. Try again, or try on another wifi.")
			return out
	if _channel != null:
		var ready := _channel.get_ready_state()
		if state == "connecting" and ready == WebRTCDataChannel.STATE_OPEN:
			state = "open"
			_connect_left = -1.0
			# (Connected: the signaling server isn't needed any more.)
			_ws.close()
		elif state == "open" and ready == WebRTCDataChannel.STATE_CLOSED:
			_fail("failed", "Your friend left.")
			return out
		while _channel.get_available_packet_count() > 0:
			var text := _channel.get_packet().get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				out.append(parsed)
	if _connect_left >= 0.0 and state == "connecting":
		_connect_left -= delta
		if _connect_left < 0.0:
			_fail("failed", "Couldn't connect to your friend's phone. Try again, or try on another wifi.")
	return out


func close() -> void:
	if state == "closed":
		return
	state = "closed"
	if _channel != null:
		_channel.close()
	if _rtc != null:
		_rtc.close()
	_ws.close()


## Still waiting for a friend to join (the host, before anyone has).
func waiting_for_friend() -> bool:
	return hosting and state == "connecting" and _friend_id == ""


# --- The signaling server -----------------------------------------------------

func _poll_signal(delta: float) -> void:
	_ws.poll()
	var ws_state := _ws.get_ready_state()
	if ws_state == WebSocketPeer.STATE_CLOSED:
		if state == "connecting" and problem == "":
			_fail("failed", "Couldn't reach the game server. Check your internet connection.")
		return
	if ws_state != WebSocketPeer.STATE_OPEN:
		return
	_heartbeat_left -= delta
	if _heartbeat_left <= 0.0:
		_heartbeat_left = float(_settings.get("heartbeat_seconds", 5.0))
		_signal({"type": "HEARTBEAT"})
	while _ws.get_available_packet_count() > 0:
		var parsed: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if parsed is Dictionary:
			_heard_signal(parsed)
			if state == "closed":
				return


func _signal(message: Dictionary) -> void:
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(message))


func _to_friend(type: String, payload: Dictionary) -> void:
	_signal({"type": type, "dst": _friend_id, "payload": payload})


func _heard_signal(m: Dictionary) -> void:
	var payload: Dictionary = m.get("payload", {}) if m.get("payload", {}) is Dictionary else {}
	match String(m.get("type", "")):
		"OPEN":
			_signal_open = true
			if not hosting:
				# The joiner calls the host.
				_friend_id = String(_settings.get("id_prefix", "denduel-")) + code
				if _start_rtc():
					_rtc.create_offer()
					_connect_left = float(_settings.get("connect_seconds", 25.0))
		"ID-TAKEN":
			_fail("taken", "That code is in use.")
		"ERROR":
			_fail("failed", "The game server said no: %s" % String(payload.get("msg", "?")))
		"EXPIRE":
			if not hosting and state == "connecting":
				_fail("no_game", "No game with that code. Check the code with your friend.")
		"LEAVE":
			if String(m.get("src", "")) == _friend_id and state == "connecting":
				_fail("no_game" if not hosting else "failed", "Your friend left.")
		"OFFER":
			if not hosting or _friend_id != "":
				return  # (someone else, after the friend: one friend at a time)
			_friend_id = String(m.get("src", ""))
			_connection_id = String(payload.get("connectionId", _connection_id))
			if _start_rtc():
				_rtc.set_remote_description("offer", _sdp_of(payload))
				_remote_set = true
				_add_candidates()
				_connect_left = float(_settings.get("connect_seconds", 25.0))
		"ANSWER":
			if hosting or _rtc == null or String(m.get("src", "")) != _friend_id:
				return
			_rtc.set_remote_description("answer", _sdp_of(payload))
			_remote_set = true
			_add_candidates()
		"CANDIDATE":
			if String(m.get("src", "")) != _friend_id:
				return
			_candidates.append(payload)
			_add_candidates()


# --- WebRTC ----------------------------------------------------------------

func _start_rtc() -> bool:
	_rtc = WebRTCPeerConnection.new()
	var servers := []
	for url in _settings.get("ice_servers", []):
		servers.append({"urls": [String(url)]})
	if _rtc.initialize({"iceServers": servers}) != OK:
		_fail("failed", "Playing a friend works in the web version of the game.")
		return false
	_rtc.session_description_created.connect(_on_description)
	_rtc.ice_candidate_created.connect(_on_candidate)
	# One channel, set up the same on both sides (no need to announce it).
	_channel = _rtc.create_data_channel("game", {"negotiated": true, "id": 1, "ordered": true})
	if _channel == null:
		_fail("failed", "Couldn't open a line to your friend.")
		return false
	_channel.write_mode = WebRTCDataChannel.WRITE_MODE_TEXT
	return true


func _on_description(type: String, sdp: String) -> void:
	_rtc.set_local_description(type, sdp)
	var payload := {"sdp": {"type": type, "sdp": sdp}, "type": "data", "connectionId": _connection_id, "browser": "godot"}
	if type == "offer":
		payload.merge({"label": _connection_id, "reliable": true, "serialization": "json"})
	_to_friend("OFFER" if type == "offer" else "ANSWER", payload)


func _on_candidate(media: String, index: int, candidate: String) -> void:
	_to_friend("CANDIDATE", {"candidate": {"candidate": candidate, "sdpMid": media, "sdpMLineIndex": index},
		"type": "data", "connectionId": _connection_id})


## The offer's or answer's text (in {"sdp": {"type", "sdp"}}, or just a
## string).
static func _sdp_of(payload: Dictionary) -> String:
	var sdp: Variant = payload.get("sdp", "")
	return String(sdp.get("sdp", "")) if sdp is Dictionary else String(sdp)


func _add_candidates() -> void:
	if _rtc == null or not _remote_set:
		return
	for c in _candidates:
		var found: Variant = c.get("candidate", {})
		var one: Dictionary = found if found is Dictionary else {}
		_rtc.add_ice_candidate(String(one.get("sdpMid", "")), int(one.get("sdpMLineIndex", 0)), String(one.get("candidate", "")))
	_candidates.clear()


func _fail(kind: String, text: String) -> void:
	problem_kind = kind
	problem = text
	close()
