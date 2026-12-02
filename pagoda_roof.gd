@tool
extends StaticBody2D

@export var roof_width: float = 240.0:
	set(val):
		roof_width = val
		_rebuild()

var visual: Polygon2D
var col_shape: CollisionPolygon2D

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	for child in get_children():
		child.queue_free()

	# Изогнутый контур японской черепичной крыши
	var hw = roof_width * 0.5
	var pts = PackedVector2Array([
		Vector2(-hw - 18, -14), # Левый загнутый карниз
		Vector2(-hw, -4),
		Vector2(0, -22),        # Конёк крыши
		Vector2(hw, -4),
		Vector2(hw + 18, -14),  # Правый загнутый карниз
		Vector2(hw + 8, 4),
		Vector2(0, -8),
		Vector2(-hw - 8, 4)
	])

	# 1. Твёрдая коллизия для ног и рук ниндзя
	col_shape = CollisionPolygon2D.new()
	col_shape.polygon = pts
	add_child(col_shape)

	# 2. Монолитно-чёрный силуэт крыши LIMBO
	visual = Polygon2D.new()
	visual.color = Color(0.02, 0.02, 0.03)
	visual.polygon = pts
	add_child(visual)

	# Балка под крышей для зацепа крюком-кошкой
	var beam = Line2D.new()
	beam.width = 4.0
	beam.default_color = Color(0.05, 0.05, 0.07)
	beam.points = PackedVector2Array([Vector2(-hw * 0.7, 8), Vector2(hw * 0.7, 8)])
	add_child(beam)
