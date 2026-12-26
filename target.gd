extends Area2D

var spawn_time: int = 0

func _ready() -> void:
	spawn_time = Time.get_ticks_msec()
