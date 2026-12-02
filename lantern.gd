extends Area2D

@export var swing_speed: float = 2.0
@export var max_swing_angle: float = 0.08
@export var rope_length: float = 40.0

var is_cut: bool = false
var velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var fall_gravity: float = 1350.0

var rope_line: Line2D
var lantern_body: Node2D
var lantern_poly: Polygon2D
var rim_top: Polygon2D
var rim_bot: Polygon2D
var light_cone: Polygon2D

func _ready() -> void:
	add_to_group("hittable")
	collision_layer = 1 | 2 | 4
	collision_mask = 0
	monitoring = true
	monitorable = true
	
	var col = get_node_or_null("CollisionShape2D")
	if not col:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		add_child(col)
		
	var shape = RectangleShape2D.new()
	shape.size = Vector2(28, 36)
	col.shape = shape
	col.position = Vector2(0, rope_length + 8)

	_build_visuals()

func _build_visuals() -> void:
	# 1. Верёвка
	rope_line = Line2D.new()
	rope_line.width = 1.8
	rope_line.default_color = Color(0.12, 0.12, 0.15)
	rope_line.points = PackedVector2Array([Vector2.ZERO, Vector2(0, rope_length)])
	add_child(rope_line)

	# 2. Корпус фонаря
	lantern_body = Node2D.new()
	lantern_body.position = Vector2(0, rope_length)
	add_child(lantern_body)

	lantern_poly = Polygon2D.new()
	lantern_poly.color = Color(0.95, 0.90, 0.65, 0.95)
	lantern_poly.polygon = PackedVector2Array([
		Vector2(-8, -4), Vector2(8, -4),
		Vector2(11, 8), Vector2(8, 22),
		Vector2(-8, 22), Vector2(-11, 8)
	])
	lantern_body.add_child(lantern_poly)

	rim_top = Polygon2D.new()
	rim_top.color = Color(0.04, 0.04, 0.05)
	rim_top.polygon = PackedVector2Array([Vector2(-10, -6), Vector2(10, -6), Vector2(8, -2), Vector2(-8, -2)])
	lantern_body.add_child(rim_top)

	rim_bot = Polygon2D.new()
	rim_bot.color = Color(0.04, 0.04, 0.05)
	rim_bot.polygon = PackedVector2Array([Vector2(-8, 22), Vector2(8, 22), Vector2(6, 25), Vector2(-6, 25)])
	lantern_body.add_child(rim_bot)

	# 3. Свет
	light_cone = Polygon2D.new()
	light_cone.color = Color(1.0, 0.92, 0.65, 0.14)
	light_cone.polygon = PackedVector2Array([
		Vector2(0, 10),
		Vector2(-75, 150), Vector2(75, 150)
	])
	lantern_body.add_child(light_cone)

func _physics_process(delta: float) -> void:
	if not is_cut:
		var t = Time.get_ticks_msec() * 0.001 * swing_speed
		rotation = sin(t) * max_swing_angle
	else:
		# Физика падения в воздухе
		velocity.y += fall_gravity * delta
		lantern_body.global_position += velocity * delta
		lantern_body.rotation += angular_velocity * delta

		# Быстрое затухание света в полёте
		if light_cone.visible:
			light_cone.modulate.a = move_toward(light_cone.modulate.a, 0.15, 3.5 * delta)

		# Проверка удара о пол (слой 1: World)
		var space = get_world_2d().direct_space_state
		var ray_start = lantern_body.global_position
		var ray_end = ray_start + Vector2(0, 22)
		var q = PhysicsRayQueryParameters2D.create(ray_start, ray_end)
		q.collision_mask = 1
		var hit = space.intersect_ray(q)
		if hit:
			_shatter_lantern_at(hit.position)

# Попадание меча или куная
func take_damage(_amount: int = 1, dir: int = 0) -> void:
	if is_cut:
		return
	is_cut = true
	
	# Обрываем верёвку
	rope_line.visible = false
	
	# Отвязываем корпус от точки подвеса, чтобы он летел в мировых координатах
	var current_global_pos = lantern_body.global_position
	var current_rot = rotation
	lantern_body.top_level = true
	lantern_body.global_position = current_global_pos
	lantern_body.rotation = current_rot

	# Импульс от удара: отлетает по направлению атаки и закручивается
	var push_x = (float(dir) if dir != 0 else randf_range(-1.0, 1.0)) * randf_range(80.0, 140.0)
	velocity = Vector2(push_x, -90.0)
	angular_velocity = randf_range(7.0, 12.0) * (1.0 if push_x >= 0 else -1.0)
	
	# Искры на месте среза верёвки
	_spawn_spark_burst(global_position + Vector2(0, rope_length * 0.3), 5, Color(1.0, 0.9, 0.5))

# Эффектный краш при ударе о пол
func _shatter_lantern_at(impact_pos: Vector2) -> void:
	set_physics_process(false)
	lantern_body.visible = false

	# 1. Белая вспышка / ударная волна от удара
	var wave = Polygon2D.new()
	wave.top_level = true
	wave.global_position = impact_pos
	wave.color = Color(1.0, 0.95, 0.8, 0.7)
	wave.polygon = PackedVector2Array([Vector2(-14, -2), Vector2(14, -2), Vector2(18, 1), Vector2(-18, 1)])
	add_child(wave)
	var tw_w = create_tween()
	tw_w.tween_property(wave, "scale", Vector2(2.5, 0.2), 0.18)
	tw_w.parallel().tween_property(wave, "modulate:a", 0.0, 0.18)
	tw_w.tween_callback(wave.queue_free)

	# 2. Разлёт бумажных осколков (тёпло-жёлтые лоскуты)
	for i in range(7):
		var shard = Polygon2D.new()
		shard.top_level = true
		shard.global_position = impact_pos + Vector2(randf_range(-4, 4), -4)
		shard.color = Color(0.92, 0.85, 0.6)
		var sz = randf_range(3.0, 6.0)
		shard.polygon = PackedVector2Array([Vector2(-sz, -sz * 0.6), Vector2(sz, 0), Vector2(0, sz)])
		add_child(shard)

		var shard_vel = Vector2(randf_range(-160, 160), randf_range(-190, -40))
		var tw_s = create_tween()
		tw_s.tween_property(shard, "global_position", shard.global_position + shard_vel * 0.35, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_s.parallel().tween_property(shard, "rotation", randf_range(-6.0, 6.0), 0.35)
		tw_s.parallel().tween_property(shard, "modulate:a", 0.0, 0.35)
		tw_s.tween_callback(shard.queue_free)

	# 3. Разлёт тяжёлых тёмных деревянных щепок (ободки)
	for i in range(4):
		var wood = Polygon2D.new()
		wood.top_level = true
		wood.global_position = impact_pos + Vector2(randf_range(-6, 6), -3)
		wood.color = Color(0.06, 0.06, 0.08)
		wood.polygon = PackedVector2Array([Vector2(-4, -2), Vector2(4, -1), Vector2(3, 2), Vector2(-3, 2)])
		add_child(wood)

		var wood_vel = Vector2(randf_range(-110, 110), randf_range(-140, -30))
		var tw_wd = create_tween()
		tw_wd.tween_property(wood, "global_position", wood.global_position + wood_vel * 0.4, 0.4)
		tw_wd.parallel().tween_property(wood, "rotation", randf_range(-8.0, 8.0), 0.4)
		tw_wd.parallel().tween_property(wood, "modulate:a", 0.0, 0.4)
		tw_wd.tween_callback(wood.queue_free)

	# 4. Сноп горящих искр и угольков
	_spawn_spark_burst(impact_pos + Vector2(0, -2), 14, Color(1.0, 0.75, 0.25))

	await get_tree().create_timer(0.45).timeout
	queue_free()

func _spawn_spark_burst(pos: Vector2, count: int, col: Color) -> void:
	for i in range(count):
		var spark = Polygon2D.new()
		spark.top_level = true
		spark.global_position = pos
		spark.color = col
		spark.polygon = PackedVector2Array([Vector2(-1.5, -1.5), Vector2(1.5, -0.5), Vector2(0.5, 1.5)])
		add_child(spark)

		var spark_vel = Vector2(randf_range(-170, 170), randf_range(-220, -50))
		var life = randf_range(0.22, 0.4)
		var tw = create_tween()
		tw.tween_property(spark, "global_position", spark.global_position + spark_vel * life, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(spark, "modulate:a", 0.0, life)
		tw.tween_callback(spark.queue_free)
