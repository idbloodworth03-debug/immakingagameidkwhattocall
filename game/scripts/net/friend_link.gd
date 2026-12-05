class_name FriendLink
extends RefCounted
## The line between two phones in a friend match: messages (Dictionaries)
## go across in the order they were sent and arrive whole. PeerLink is the
## real one (WebRTC, web only); LoopbackLink joins two in the same program,
## for tests.

## "connecting", "open" or "closed".
var state := "connecting"
## Why it closed or couldn't connect, in words for the screen ("" while all
## is well).
var problem := ""


func send(_message: Dictionary) -> void:
	pass


## What has arrived since the last call. Call it every frame: it also keeps
## the line going.
func poll() -> Array:
	return []


func close() -> void:
	state = "closed"


func is_open() -> bool:
	return state == "open"
