extends Area2D

enum ObstacleType { PLANK_BRIDGE, CLIMB_ROPE }
@export var type: ObstacleType = ObstacleType.PLANK_BRIDGE
@export var bridge_length: float = 110.0
@export var rope_height: float = 90.0

var is_activated: bool = false
var player_in_zone: bool = false

var prompt_label: Label
var plank_body: StaticBody2D
var plank_visual: Polygon2D
var rope_line: Line2D

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(54, 54)
	col.shape = shape
	add_child(col)

	_build_visuals()

func _build_visuals() -> void:
	prompt_label = Label.new()
	prompt_label.text = "[E] Перекинуть доску" if type == ObstacleType.PLANK_BRIDGE else "[E] Сбросить верёвку"
	prompt_label.position = Vector2(-65, -48)
	prompt_label.add_theme_color_override("font_color", Color(0.98, 0.92, 0.65))
	prompt_label.add_theme_font_size_override("font_size", 13)
	prompt_label.visible = false
	add_child(prompt_label)

	if type == ObstacleType.PLANK_BRIDGE:
		plank_body = StaticBody2D.new()
		plank_body.collision_layer = 0
		plank_body.collision_mask = 0
		add_child(plank_body)

		var p_col = CollisionShape2D.new()
		var p_shape = RectangleShape2D.new()
		p_shape.size = Vector2(bridge_length, 10)
		p_col.shape = p_shape
		p_col.position = Vector2(-bridge_length * 0.5, 0)
		plank_body.add_child(p_col)

		plank_visual = Polygon2D.new()
		plank_visual.color = Color(0.18, 0.12, 0.08)
		plank_visual.polygon = PackedVector2Array([
			Vector2(0, -5), Vector2(-bridge_length, -5),
			Vector2(-bridge_length, 5), Vector2(0, 5)
		])
		plank_body.add_child(plank_visual)

		plank_body.rotation_degrees = 90.0
	else:
		rope_line = Line2D.new()
		rope_line.width = 3.0
		rope_line.default_color = Color(0.55, 0.45, 0.30)
		rope_line.points = PackedVector2Array([Vector2.ZERO, Vector2(0, 8)])
		add_child(rope_line)

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not is_activated:
		player_in_zone = true
		prompt_label.visible = true

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_in_zone = false
		prompt_label.visible = false

func _process(_delta: float) -> void:
	if player_in_zone and not is_activated:
		var e_pressed = (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E)
		if e_pressed:
			_activate_obstacle()

func _activate_obstacle() -> void:
	is_activated = true
	prompt_label.visible = false

	if type == ObstacleType.PLANK_BRIDGE:
		var tw = create_tween()
		tw.tween_property(plank_body, "rotation_degrees", 0.0, 0.28).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func():
			plank_body.collision_layer = 1
		)
	else:
		var tw = create_tween()
		tw.tween_method(func(h: float):
			rope_line.points = PackedVector2Array([Vector2.ZERO, Vector2(0, h)])
		, 8.0, rope_height, 0.35)
		tw.tween_callback(func():
			var dip = get_parent().get_node_or_null("Diplomat")
			if dip:
				var lift = create_tween()
				lift.tween_property(dip, "global_position", global_position + Vector2(-28, -16), 0.55)
		)
