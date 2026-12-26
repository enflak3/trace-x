extends Node2D

var target_scene: PackedScene = preload("res://target.tscn")
@onready var pause_menu: PanelContainer = $PauseLayer/PauseMenu
@onready var btn_resume: Button = $PauseLayer/PauseMenu/VBoxContainer/BtnResume
@onready var btn_quit: Button = $PauseLayer/PauseMenu/VBoxContainer/BtnQuit

const TARGET_RADIUS: float = 50.0

var max_targets: int = 10
var targets_hit_count: int = 0
var total_clicks: int = 0

var current_target: Area2D = null
var target_spawn_pos: Vector2 = Vector2.ZERO
var mouse_pos_at_spawn: Vector2 = Vector2.ZERO

var mouse_path: Array[Vector2] = []
var is_tracking_path: bool = false
var is_session_active: bool = false

# Timestamps pour immuniser contre les doubles clics rapides / rebonds touchpad
var last_hit_timestamp_ms: int = 0

var session_data: Array = []

func _ready() -> void:
	is_session_active = true
	max_targets = Sessionmanager.target_count_setting
	Sessionmanager.enable_virtual_cursor(true)
	spawn_target()

	pause_menu.visible = false
	btn_resume.pressed.connect(_resume_game)
	btn_quit.pressed.connect(_quit_to_menu)

func _process(_delta: float) -> void:
	if is_tracking_path:
		var current_mouse = Sessionmanager.get_cursor_pos()
		if mouse_path.is_empty() or mouse_path[-1].distance_to(current_mouse) > 2.0:
			mouse_path.append(current_mouse)

func _unhandled_input(event: InputEvent) -> void:
	if not is_session_active or get_tree().paused:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var click_pos := Sessionmanager.get_cursor_pos()

		if is_instance_valid(current_target):
			var target_pos := current_target.position
			if click_pos.distance_to(target_pos) <= TARGET_RADIUS:
				var reaction_time := Time.get_ticks_msec() - current_target.spawn_time
				current_target.queue_free()
				_on_target_hit(reaction_time, target_pos, click_pos)
				return

		var now := Time.get_ticks_msec()
		if now - last_hit_timestamp_ms < 60:
			return

		total_clicks += 1
		print("Tir manqué ! Total clics : ", total_clicks)

func spawn_target() -> void:
	if targets_hit_count >= max_targets:
		finish_session()
		return

	var target = target_scene.instantiate()
	var screen_size = get_viewport_rect().size
	var margin = 64.0

	target.position = Vector2(
		randf_range(margin, screen_size.x - margin),
		randf_range(margin, screen_size.y - margin)
	)

	current_target = target
	target_spawn_pos = target.position
	mouse_pos_at_spawn = Sessionmanager.get_cursor_pos()

	mouse_path.clear()
	mouse_path.append(mouse_pos_at_spawn)
	is_tracking_path = true

	target.target_hit.connect(_on_target_hit)
	add_child(target)

func _on_target_hit(reaction_time: int, target_pos: Vector2, click_pos: Vector2) -> void:
	if not is_session_active:
		return

	last_hit_timestamp_ms = Time.get_ticks_msec()
	is_tracking_path = false
	total_clicks += 1
	targets_hit_count += 1



	var direct_distance = mouse_pos_at_spawn.distance_to(click_pos)
	var actual_path_distance = 0.0
	for i in range(1, mouse_path.size()):
		actual_path_distance += mouse_path[i - 1].distance_to(mouse_path[i])

	var path_efficiency = (direct_distance / actual_path_distance) if actual_path_distance > 0 else 1.0
	var micro_corrections = calculate_micro_corrections(mouse_path)

	var approach_vector = click_pos - mouse_pos_at_spawn
	var flick_angle_deg = rad_to_deg(approach_vector.angle())

	var target_vector = target_pos - mouse_pos_at_spawn
	var overshoot_metric = 0.0
	var hit_type = "exact"

	if target_vector.length() > 0:
		var normalized_axis = target_vector.normalized()
		var projected_dist = (click_pos - mouse_pos_at_spawn).dot(normalized_axis)
		var ideal_dist = target_vector.length()
		overshoot_metric = projected_dist - ideal_dist

		if overshoot_metric > 4.0:
			hit_type = "overshoot"
		elif overshoot_metric < -4.0:
			hit_type = "undershoot"

	var flick_speed = direct_distance / float(reaction_time) if reaction_time > 0 else 0.0

	var shot_record = {
		"target_id": targets_hit_count,
		"reaction_time_ms": reaction_time,
		"flick_distance_px": snapped(direct_distance, 0.1),
		"path_distance_px": snapped(actual_path_distance, 0.1),
		"path_efficiency": snapped(path_efficiency, 0.001),
		"micro_corrections": micro_corrections,
		"flick_angle_deg": snapped(flick_angle_deg, 0.1),
		"flick_speed_px_per_ms": snapped(flick_speed, 0.01),
		"hit_classification": hit_type,
		"overshoot_offset_px": snapped(overshoot_metric, 0.1),
		"offset_from_center_px": snapped(target_pos.distance_to(click_pos), 0.1)
	}
	session_data.append(shot_record)

	print("Tir #", targets_hit_count, " | ", reaction_time, "ms | Efficacité : ", snapped(path_efficiency, 0.01))

	current_target = null

	if targets_hit_count >= max_targets:
		finish_session()
	else:
		spawn_target()

func finish_session() -> void:
	if not is_session_active:
		return
	is_session_active = false

	# 1. Précision brute (Hit Rate)
	var hit_rate = (float(targets_hit_count) / float(total_clicks)) * 100.0 if total_clicks > 0 else 0.0

	# 2. Précision de centrage (moyenne sur tous les tirs réussis)
	# Rayon standard de la cible : 32 px (ajuste si ton CollisionShape2D est différent)
	var target_radius: float = TARGET_RADIUS
	var total_centering_pct: float = 0.0

	for shot in session_data:
		var dist: float = shot.get("offset_from_center_px", 0.0)
		# 100% au centre pile, 0% si touché à l'extrême bord du rayon
		var shot_centering = clamp((1.0 - (dist / target_radius)) * 100.0, 0.0, 100.0)
		total_centering_pct += shot_centering

	var avg_centering = (total_centering_pct / float(session_data.size())) if not session_data.is_empty() else 0.0

	print("--- SESSION FLICK TERMINÉE ---")
	print("Hit Rate : ", snapped(hit_rate, 0.01), "%")
	print("Centrage moyen : ", snapped(avg_centering, 0.01), "%")

	var flick_metrics = {
		"total_targets": max_targets,
		"total_clicks": total_clicks,
		"hit_rate_pct": snapped(hit_rate, 0.01),
		"centering_pct": snapped(avg_centering, 0.01),
		"shots": session_data
	}

	Sessionmanager.save_session("flick", flick_metrics)
	Sessionmanager.disable_virtual_cursor()
	get_tree().change_scene_to_file("res://resultscreen.tscn")

func calculate_micro_corrections(points: Array[Vector2]) -> int:
	if points.size() < 3:
		return 0
		
	var corrections: int = 0
	var threshold_angle: float = deg_to_rad(35.0)
	
	for i in range(1, points.size() - 1):
		var v1 = (points[i] - points[i - 1]).normalized()
		var v2 = (points[i + 1] - points[i]).normalized()
		
		if v1.length_squared() > 0 and v2.length_squared() > 0:
			var angle_diff = abs(v1.angle_to(v2))
			if angle_diff > threshold_angle:
				corrections += 1
				
	return corrections

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"): # Touche Échap par défaut
		if get_tree().paused:
			_resume_game()
		else:
			_pause_game()

func _pause_game() -> void:
	get_tree().paused = true
	pause_menu.visible = true
	Sessionmanager.disable_virtual_cursor()

func _resume_game() -> void:
	get_tree().paused = false
	pause_menu.visible = false
	Sessionmanager.enable_virtual_cursor(false)

func _quit_to_menu() -> void:
	get_tree().paused = false
	Sessionmanager.disable_virtual_cursor()
	get_tree().change_scene_to_file("res://main_menu.tscn")

func _exit_tree() -> void:
	if is_instance_valid(Sessionmanager):
		Sessionmanager.disable_virtual_cursor()
