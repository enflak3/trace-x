extends Node

var target_count_setting: int = 10
var tracking_difficulty: String = "medium"

const TRACKING_PRESETS: Dictionary = {
	"easy": {
		"max_speed": 250.0,
		"acceleration": 3.0,
		"target_scale": 1.25,
		"strafe_min": 0.9,
		"strafe_max": 1.8
	},
	"medium": {
		"max_speed": 380.0,
		"acceleration": 4.5,
		"target_scale": 1.0,
		"strafe_min": 0.5,
		"strafe_max": 1.3
	},
	"hard": {
		"max_speed": 540.0,
		"acceleration": 7.5,
		"target_scale": 0.75,
		"strafe_min": 0.25,
		"strafe_max": 0.75
	}
}

var history: Array = []
var fps_label: Label = null
var show_fps: bool = false

func _ready() -> void:
	var canvas_layer = CanvasLayer.new()
	canvas_layer.layer = 128
	add_child(canvas_layer)
	
	fps_label = Label.new()
	fps_label.visible = false
	fps_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fps_label.offset_left = -90
	fps_label.offset_top = -30
	fps_label.offset_right = -10
	fps_label.offset_bottom = -10
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.modulate = Color(1, 1, 1, 0.7)
	canvas_layer.add_child(fps_label)
	
	var crosshair_layer := CanvasLayer.new()
	crosshair_layer.layer = 50
	add_child(crosshair_layer)

	crosshair_node = CrosshairNode.new()
	crosshair_node.visible = false
	crosshair_layer.add_child(crosshair_node)

func _process(_delta: float) -> void:
	if show_fps and fps_label:
		fps_label.text = str(Engine.get_frames_per_second()) + " FPS"

func set_fps_display(enabled: bool) -> void:
	show_fps = enabled
	if fps_label:
		fps_label.visible = enabled

func set_fps_limit(limit: int) -> void:
	Engine.max_fps = limit

func save_session(mode_name: String, metrics: Dictionary) -> void:
	var entry = {
		"mode": mode_name,
		"metrics": metrics,
		"timestamp": Time.get_datetime_string_from_system()
	}
	history.append(entry)

const MIN_SENS_PCT: float = 10.0
const MAX_SENS_PCT: float = 300.0
var mouse_sensitivity_pct: float = 100.0

var virtual_cursor_enabled: bool = false
var virtual_cursor_pos: Vector2 = Vector2.ZERO
var crosshair_node: Node2D = null

class CrosshairNode extends Node2D:
	func _draw() -> void:
		var gap := 3.0
		var arm := 8.0
		var thickness := 2.0
		var outline := Color(0, 0, 0, 0.85)
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var p1: Vector2 = dir * gap
			var p2: Vector2 = dir * (gap + arm)
			draw_line(p1, p2, outline, thickness + 2.0)
			draw_line(p1, p2, Color.WHITE, thickness)
		draw_circle(Vector2.ZERO, 2.2, outline)
		draw_circle(Vector2.ZERO, 1.3, Color(0.2, 1.0, 0.4))

func _input(event: InputEvent) -> void:
	if not virtual_cursor_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var vp_size := get_viewport().get_visible_rect().size
		virtual_cursor_pos += event.screen_relative * get_sensitivity_multiplier()
		virtual_cursor_pos = virtual_cursor_pos.clamp(Vector2.ZERO, vp_size)
		if crosshair_node:
			crosshair_node.position = virtual_cursor_pos

func get_sensitivity_multiplier() -> float:
	return mouse_sensitivity_pct / 100.0

func get_cursor_pos() -> Vector2:
	if virtual_cursor_enabled:
		return virtual_cursor_pos
	return get_viewport().get_mouse_position()

func enable_virtual_cursor(center: bool = true) -> void:
	var vp_size := get_viewport().get_visible_rect().size
	if center:
		virtual_cursor_pos = vp_size / 2.0
	else:
		virtual_cursor_pos = virtual_cursor_pos.clamp(Vector2.ZERO, vp_size)

	virtual_cursor_enabled = true
	Input.use_accumulated_input = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if crosshair_node:
		crosshair_node.position = virtual_cursor_pos
		crosshair_node.visible = true

func disable_virtual_cursor() -> void:
	virtual_cursor_enabled = false
	Input.use_accumulated_input = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if crosshair_node:
		crosshair_node.visible = false
