extends StaticBody2D

enum PropType { LOG_JUMP, LOG_CROUCH, BOULDER, FOREGROUND_TREE }
@export var prop_type: PropType = PropType.LOG_JUMP
@export var prop_scale: float = 1.0

func _ready() -> void:
	scale = Vector2(prop_scale, prop_scale)
	collision_layer = 1
	collision_mask = 0

	match prop_type:
		PropType.LOG_JUMP:
			_build_log_jump()
		PropType.LOG_CROUCH:
			_build_log_crouch()
		PropType.BOULDER:
			_build_boulder()
		PropType.FOREGROUND_TREE:
			collision_layer = 0 # Декор переднего плана без столкновений
			_build_foreground_tree()

func _build_log_jump() -> void:
	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(36, 26)
	col.shape = shape
	col.position = Vector2(0, -13)
	add_child(col)

	var body = Polygon2D.new()
	body.color = Color(0.14, 0.09, 0.06)
	body.polygon = PackedVector2Array([
		Vector2(-18, 0), Vector2(-16, -22), Vector2(-4, -26),
		Vector2(10, -25), Vector2(18, -16), Vector2(18, 0)
	])
	add_child(body)

	var bark = Line2D.new()
	bark.width = 2.0
	bark.default_color = Color(0.07, 0.04, 0.03)
	bark.points = PackedVector2Array([Vector2(-12, -14), Vector2(4, -16), Vector2(14, -10)])
	body.add_child(bark)

func _build_log_crouch() -> void:
	# Высокий просвет внизу (36px): стоя не пройти, на Ctrl проползают оба!
	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(110, 28)
	col.shape = shape
	col.position = Vector2(0, -50)
	add_child(col)

	# Опорные камни по бокам
	for sx in [-48.0, 48.0]:
		var support = Polygon2D.new()
		support.color = Color(0.12, 0.13, 0.14)
		support.position = Vector2(sx, 0)
		support.polygon = PackedVector2Array([Vector2(-12, 0), Vector2(-8, -38), Vector2(8, -38), Vector2(12, 0)])
		add_child(support)

	# Сам ствол поваленного дерева сверху
	var trunk = Polygon2D.new()
	trunk.color = Color(0.15, 0.10, 0.06)
	trunk.polygon = PackedVector2Array([
		Vector2(-60, -36), Vector2(-58, -62),
		Vector2(0, -64), Vector2(58, -60), Vector2(60, -36)
	])
	add_child(trunk)

func _build_boulder() -> void:
	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = 28.0
	col.shape = shape
	col.position = Vector2(0, -24)
	add_child(col)

	var rock = Polygon2D.new()
	rock.color = Color(0.16, 0.18, 0.17)
	rock.polygon = PackedVector2Array([
		Vector2(-30, 0), Vector2(-26, -28), Vector2(-10, -48),
		Vector2(12, -46), Vector2(28, -24), Vector2(30, 0)
	])
	add_child(rock)

	# Зелёный мох на верхушке валуна
	var moss = Polygon2D.new()
	moss.color = Color(0.14, 0.28, 0.16)
	moss.polygon = PackedVector2Array([
		Vector2(-22, -32), Vector2(-10, -48), Vector2(12, -46), Vector2(22, -30), Vector2(0, -35)
	])
	rock.add_child(moss)

func _build_foreground_tree() -> void:
	z_index = 12
	var trunk = Polygon2D.new()
	trunk.color = Color(0.03, 0.04, 0.04, 0.92)
	trunk.polygon = PackedVector2Array([
		Vector2(-24, 40), Vector2(-14, -450),
		Vector2(14, -450), Vector2(24, 40)
	])
	add_child(trunk)
