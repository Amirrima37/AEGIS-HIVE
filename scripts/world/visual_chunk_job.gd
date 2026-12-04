class_name VisualChunkJob
extends RefCounted

signal next_slice
var bounds: Rect2i
var deadline_usec: int
var cancelled := false
var finished := false

func expired() -> bool:
	return Time.get_ticks_usec() >= deadline_usec

func resume_allowed() -> bool:
	await next_slice
	return not cancelled

func owns_key(key: String, z: int) -> bool:
	var parts := key.split("_")
	return parts[0].to_int() == z and bounds.has_point(Vector2i(parts[1].to_int(), parts[2].to_int()))
