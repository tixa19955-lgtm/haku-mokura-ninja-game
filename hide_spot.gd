extends Area2D

func _ready() -> void:
	# Слушать слой 1 (мир) и слой 2 (игрок)
	collision_mask = 1 | 2
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node2D) -> void:
	if body.has_method("enter_hide_spot"):
		body.enter_hide_spot()

func _on_body_exited(body: Node2D) -> void:
	if body.has_method("exit_hide_spot"):
		body.exit_hide_spot()
