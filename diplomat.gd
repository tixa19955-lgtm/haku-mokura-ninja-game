extends CharacterBody2D

enum State { FOLLOW, WAIT_FOR_HELP, HIDING, CUTSCENE }
var current_state: State = State.FOLLOW

@export var follow_distance: float = 65.0
@export var walk_speed: float = 135.0
@export var run_speed: float = 225.0
@export var jump_velocity: float = -345.0

var facing_dir: int = 1
var is_crouching: bool = false
var in_hide_spot_count: int = 0
var is_hidden: bool = false
var walk_cycle: float = 0.0
var panic_timer: float = 0.0
var jump_cooldown: float = 0.0
var target_bush: Node2D = null

# Визуальные узлы дипломата по скетчу
var visuals: Node2D
var kimono_poly: Polygon2D
var obi_poly: Polygon2D
var head_poly: Polygon2D
var topknot_poly: Polygon2D
var scroll_node: Node2D
var leg_l: Line2D
var leg_r: Line2D
var arm_f: Line2D
var arm_b: Line2D
var sweat_drop: Polygon2D
var eyelids_poly: Polygon2D
var blink_timer: float = 2.5

var floor_ahead_ray: RayCast2D
var wall_low_ray: RayCast2D
var wall_high_ray: RayCast2D

func _ready() -> void:
	add_to_group("diplomat")
	collision_layer = 2
	collision_mask = 1
	_setup_visuals()

func _physics_process(delta: float) -> void:
	jump_cooldown -= delta

	if not is_on_floor():
		velocity.y += get_gravity().y * delta

	var player = _find_player()
	var cs = get_parent().get_node_or_null("CutsceneManager")
	var in_cutscene = (cs and cs.get("is_playing") == true) or current_state == State.CUTSCENE

	if in_cutscene:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		move_and_slide()
		_animate_diplomat(delta)
		return

	match current_state:
		State.FOLLOW:
			_process_follow(player, delta)
		State.WAIT_FOR_HELP:
			_process_wait(player, delta)
		State.HIDING:
			_process_hiding(delta)

	visuals.scale.x = lerp(visuals.scale.x, float(facing_dir), 12.0 * delta)
	floor_ahead_ray.position.x = 18.0 * facing_dir
	wall_low_ray.target_position.x = 24.0 * facing_dir
	wall_high_ray.target_position.x = 24.0 * facing_dir

	move_and_slide()
	_animate_diplomat(delta)

func _process_follow(player: Node2D, delta: float) -> void:
	if not player:
		velocity.x = 0.0
		return

	is_crouching = Input.is_action_pressed("crouch") or in_hide_spot_count > 0

	var dx = player.global_position.x - global_position.x
	var dist = abs(dx)

	if dist > follow_distance:
		facing_dir = 1 if dx > 0 else -1
		
		if is_on_floor() and wall_low_ray.is_colliding() and not wall_high_ray.is_colliding():
			if jump_cooldown <= 0.0 and not is_crouching:
				velocity.y = jump_velocity
				jump_cooldown = 0.65
				sweat_drop.visible = false
		elif is_on_floor() and (not floor_ahead_ray.is_colliding() or wall_high_ray.is_colliding()):
			velocity.x = 0.0
			sweat_drop.visible = true
			return
		else:
			sweat_drop.visible = false

		var speed = run_speed if dist > 160.0 else walk_speed
		if is_crouching:
			speed *= 0.65
		velocity.x = facing_dir * speed
	else:
		sweat_drop.visible = false
		velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)

func _process_wait(_player: Node2D, delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
	sweat_drop.visible = true
	panic_timer += delta
	if panic_timer > 1.2:
		panic_timer = 0.0
		facing_dir = -facing_dir

func _process_hiding(delta: float) -> void:
	sweat_drop.visible = true
	if target_bush and is_instance_valid(target_bush):
		var dx = target_bush.global_position.x - global_position.x
		if abs(dx) > 10.0:
			is_crouching = false
			facing_dir = 1 if dx > 0 else -1
			if is_on_floor() and wall_low_ray.is_colliding() and not wall_high_ray.is_colliding() and jump_cooldown <= 0.0:
				velocity.y = jump_velocity
				jump_cooldown = 0.65
			velocity.x = facing_dir * run_speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			is_crouching = true
	else:
		velocity.x = 0.0
		is_crouching = true

func enter_hide_spot() -> void:
	in_hide_spot_count += 1
	_update_stealth_visuals()

func exit_hide_spot() -> void:
	in_hide_spot_count = max(0, in_hide_spot_count - 1)
	_update_stealth_visuals()

func _update_stealth_visuals() -> void:
	is_hidden = in_hide_spot_count > 0 or (current_state == State.HIDING and is_crouching)
	if is_hidden:
		z_index = -1
		kimono_poly.modulate.a = 0.35
		head_poly.modulate.a = 0.45
		# Самурайский хвостик на макушке остаётся чётко видным поверх кустов!
		topknot_poly.self_modulate = Color(1.0, 1.0, 1.0, 2.5)
	else:
		z_index = 0
		kimono_poly.modulate.a = 1.0
		head_poly.modulate.a = 1.0
		topknot_poly.self_modulate = Color.WHITE

func panic_and_hide() -> void:
	current_state = State.HIDING
	target_bush = _find_nearest_hide_spot()

func calm_down_and_follow() -> void:
	current_state = State.FOLLOW
	is_crouching = false
	sweat_drop.visible = false
	target_bush = null
	_update_stealth_visuals()

func stumble_out_of_bushes() -> void:
	current_state = State.FOLLOW
	is_crouching = false
	_update_stealth_visuals()
	velocity = Vector2(facing_dir * 160.0, -140.0)

func _find_nearest_hide_spot() -> Node2D:
	var best: Node2D = null
	var best_dist = 99999.0
	for node in get_parent().get_children():
		if "HideSpot" in node.name or node.has_method("enter_hide_spot"):
			var d = global_position.distance_to(node.global_position)
			if d < best_dist:
				best_dist = d
				best = node
	return best

func _find_player() -> Node2D:
	return get_parent().get_node_or_null("Player")

# --- ВНЕШНОСТЬ ДИПЛОМАТА ПО СКЕТЧУ ---

func _setup_visuals() -> void:
	visuals = Node2D.new()
	add_child(visuals)

	var green_kimono = Color(0.18, 0.38, 0.24)
	var dark_green = Color(0.11, 0.25, 0.15)
	var obi_gold = Color(0.76, 0.64, 0.28)
	var skin_col = Color(0.88, 0.76, 0.65)
	var hair_col = Color(0.12, 0.12, 0.14)

	floor_ahead_ray = RayCast2D.new()
	floor_ahead_ray.position = Vector2(18, 0)
	floor_ahead_ray.target_position = Vector2(0, 36)
	floor_ahead_ray.collision_mask = 1
	floor_ahead_ray.enabled = true
	add_child(floor_ahead_ray)

	wall_low_ray = RayCast2D.new()
	wall_low_ray.position = Vector2(0, 8)
	wall_low_ray.target_position = Vector2(24, 0)
	wall_low_ray.collision_mask = 1
	wall_low_ray.enabled = true
	add_child(wall_low_ray)

	wall_high_ray = RayCast2D.new()
	wall_high_ray.position = Vector2(0, -24)
	wall_high_ray.target_position = Vector2(24, 0)
	wall_high_ray.collision_mask = 1
	wall_high_ray.enabled = true
	add_child(wall_high_ray)

	# Задняя рука (заложена за спину, как на скетче!)
	arm_b = Line2D.new()
	arm_b.width = 5.0
	arm_b.default_color = dark_green
	visuals.add_child(arm_b)

	leg_r = Line2D.new()
	leg_r.width = 5.0
	leg_r.default_color = skin_col
	visuals.add_child(leg_r)

	leg_l = Line2D.new()
	leg_l.width = 5.2
	leg_l.default_color = skin_col
	visuals.add_child(leg_l)

	# Длинное свободное кимоно со складками (хакама/юката почти до пола)
	kimono_poly = Polygon2D.new()
	kimono_poly.color = green_kimono
	kimono_poly.polygon = PackedVector2Array([
		Vector2(-6, -13), Vector2(6, -13),
		Vector2(11, -4), Vector2(14, 16),
		Vector2(8, 18), Vector2(3, 16),
		Vector2(-2, 18), Vector2(-8, 16),
		Vector2(-13, 17), Vector2(-11, -4)
	])
	visuals.add_child(kimono_poly)

	# Вырез воротника кимоно на груди
	var collar = Line2D.new()
	collar.width = 2.0
	collar.default_color = dark_green
	collar.points = PackedVector2Array([Vector2(-4, -13), Vector2(2, -5), Vector2(5, -13)])
	kimono_poly.add_child(collar)

	# Широкий пояс Оби с бантом спереди (как на скетче!)
	obi_poly = Polygon2D.new()
	obi_poly.color = obi_gold
	obi_poly.polygon = PackedVector2Array([
		Vector2(-11, -2), Vector2(11, -2),
		Vector2(12, 4), Vector2(-12, 4)
	])
	kimono_poly.add_child(obi_poly)

	var bow = Polygon2D.new()
	bow.color = Color(0.86, 0.74, 0.36)
	bow.position = Vector2(4, 1)
	bow.polygon = PackedVector2Array([Vector2(-4, -3), Vector2(0, -1), Vector2(4, -3), Vector2(4, 3), Vector2(0, 1), Vector2(-4, 3)])
	obi_poly.add_child(bow)

	# Круглая голова с высоким лбом
	head_poly = Polygon2D.new()
	head_poly.color = skin_col
	head_poly.position = Vector2(1, -19)
	head_poly.polygon = PackedVector2Array([
		Vector2(-6, -7), Vector2(4, -7), Vector2(8, -2),
		Vector2(7, 5), Vector2(1, 7), Vector2(-6, 5), Vector2(-8, -1)
	])
	visuals.add_child(head_poly)

	# Боковые волосы и высокий самурайский пучок (тёнмагэ)
	var side_hair = Polygon2D.new()
	side_hair.color = hair_col
	side_hair.polygon = PackedVector2Array([Vector2(-8, -2), Vector2(-5, -6), Vector2(-3, 2), Vector2(-6, 3)])
	head_poly.add_child(side_hair)

	topknot_poly = Polygon2D.new()
	topknot_poly.color = hair_col
	topknot_poly.position = Vector2(-2, -7)
	topknot_poly.polygon = PackedVector2Array([
		Vector2(-2, 0), Vector2(2, 0),
		Vector2(1, -4), Vector2(-4, -9),
		Vector2(-10, -8), Vector2(-13, -2),
		Vector2(-8, -4), Vector2(-3, -3)
	])
	head_poly.add_child(topknot_poly)

	# Выразительные глаза с хмурыми бровями
	var eye_bg = Polygon2D.new()
	eye_bg.color = Color(0.96, 0.96, 0.96)
	eye_bg.polygon = PackedVector2Array([Vector2(-1, -3), Vector2(7, -3), Vector2(7, 1), Vector2(-1, 1)])
	head_poly.add_child(eye_bg)

	var pupil_l = Polygon2D.new()
	pupil_l.color = Color.BLACK
	pupil_l.polygon = PackedVector2Array([Vector2(0, -2), Vector2(2, -2), Vector2(2, 0), Vector2(0, 0)])
	eye_bg.add_child(pupil_l)

	var pupil_r = Polygon2D.new()
	pupil_r.color = Color.BLACK
	pupil_r.polygon = PackedVector2Array([Vector2(4, -2), Vector2(6, -2), Vector2(6, 0), Vector2(4, 0)])
	eye_bg.add_child(pupil_r)

	var brow = Line2D.new()
	brow.width = 1.6
	brow.default_color = hair_col
	brow.points = PackedVector2Array([Vector2(-1, -4), Vector2(3, -3), Vector2(7, -4)])
	head_poly.add_child(brow)
	# Веки для живого моргания
	eyelids_poly = Polygon2D.new()
	eyelids_poly.color = skin_col
	eyelids_poly.position = Vector2(3, -3)
	eyelids_poly.scale.y = 0.0
	eyelids_poly.polygon = PackedVector2Array([
		Vector2(-4.5, 0), Vector2(4.5, 0), Vector2(4.5, 4.5), Vector2(-4.5, 4.5)
	])
	head_poly.add_child(eyelids_poly)

	# Тонкие усы и бородка клинышком
	var mustache = Line2D.new()
	mustache.width = 1.8
	mustache.default_color = hair_col
	mustache.points = PackedVector2Array([Vector2(1, 3), Vector2(4, 2), Vector2(7, 3)])
	head_poly.add_child(mustache)

	var goatee = Polygon2D.new()
	goatee.color = hair_col
	goatee.polygon = PackedVector2Array([Vector2(2, 5), Vector2(6, 5), Vector2(4, 9)])
	head_poly.add_child(goatee)

	# Передняя рука со свёрнутым свитком послания!
	arm_f = Line2D.new()
	arm_f.width = 5.0
	arm_f.default_color = green_kimono
	visuals.add_child(arm_f)

	scroll_node = Node2D.new()
	scroll_node.position = Vector2(9, 2)
	visuals.add_child(scroll_node)

	var scroll_paper = Polygon2D.new()
	scroll_paper.color = Color(0.92, 0.88, 0.76)
	scroll_paper.rotation_degrees = -35.0
	scroll_paper.polygon = PackedVector2Array([Vector2(-7, -2), Vector2(7, -2), Vector2(7, 2), Vector2(-7, 2)])
	scroll_node.add_child(scroll_paper)

	sweat_drop = Polygon2D.new()
	sweat_drop.position = Vector2(-10, -24)
	sweat_drop.color = Color(0.6, 0.85, 1.0, 0.9)
	sweat_drop.polygon = PackedVector2Array([Vector2(0, -4), Vector2(3, 1), Vector2(0, 4), Vector2(-3, 1)])
	sweat_drop.visible = false
	visuals.add_child(sweat_drop)

func _animate_diplomat(delta: float) -> void:
	_update_blink(delta)
	_update_stealth_visuals()
	var target_y = 11.0 if is_crouching else 0.0
	visuals.position.y = lerp(visuals.position.y, target_y, 12.0 * delta)

	var hip = Vector2(0, 14)
	# Задняя рука всегда заложена за спину, как у важного чиновника на скетче
	arm_b.points = PackedVector2Array([Vector2(-4, -9), Vector2(-10, -3), Vector2(-6, 3)])

	if is_crouching:
		leg_l.points = PackedVector2Array([hip, Vector2(5, 11), Vector2(4, 15)])
		leg_r.points = PackedVector2Array([hip, Vector2(-3, 11), Vector2(-3, 15)])
		arm_f.points = PackedVector2Array([Vector2(4, -8), Vector2(8, -2), Vector2(7, 2)])
		scroll_node.position = Vector2(8, 2)
		return

	if abs(velocity.x) > 5.0:
		walk_cycle += delta * 14.0
		var s1 = sin(walk_cycle)
		var s2 = sin(walk_cycle + PI)
		var stride = 6.0
		leg_l.points = PackedVector2Array([hip, Vector2(s1 * stride * 0.5, 18), Vector2(s1 * stride, 22 - max(0.0, -cos(walk_cycle)) * 3.5)])
		leg_r.points = PackedVector2Array([hip, Vector2(s2 * stride * 0.5, 18), Vector2(s2 * stride, 22 - max(0.0, -cos(walk_cycle + PI)) * 3.5)])
		
		var arm_swing = cos(walk_cycle) * 4.0
		arm_f.points = PackedVector2Array([Vector2(4, -9), Vector2(8 - arm_swing * 0.5, -2), Vector2(9 - arm_swing, 2)])
		scroll_node.position = Vector2(10 - arm_swing, 2)
		kimono_poly.rotation = sin(walk_cycle * 2.0) * 0.05
	else:
		kimono_poly.rotation = lerp(kimono_poly.rotation, 0.0, 10.0 * delta)
		leg_l.points = PackedVector2Array([hip, Vector2(4, 18), Vector2(5, 22)])
		leg_r.points = PackedVector2Array([hip, Vector2(-3, 18), Vector2(-3, 22)])
		arm_f.points = PackedVector2Array([Vector2(4, -9), Vector2(8, -2), Vector2(9, 2)])
		scroll_node.position = Vector2(10, 2)

func _update_blink(delta: float) -> void:
	if not eyelids_poly:
		return
	blink_timer -= delta
	if blink_timer <= 0.0:
		# Иногда моргает дважды подряд (особенно когда нервничает)
		blink_timer = 0.35 if randf() < 0.25 else randf_range(2.2, 4.8)
		var tw = create_tween()
		tw.tween_property(eyelids_poly, "scale:y", 1.0, 0.06)
		tw.tween_property(eyelids_poly, "scale:y", 0.0, 0.08)
