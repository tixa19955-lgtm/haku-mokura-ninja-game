extends CharacterBody2D

@export_enum("Guard", "Heavy", "Assassin") var enemy_type: int = 0
@export var is_civilian: bool = false

enum State { PATROL, CHASE, SEARCH }
var current_state: State = State.PATROL

# Характеристики (размеры одинаковые, разница в броне, HP и скорости)
var max_hp: int = 4
var hp: int = 4
var attack_damage: int = 1
var patrol_speed: float = 55.0
var chase_speed: float = 155.0
var jump_velocity: float = -410.0
var vision_range: float = 210.0
var attack_range: float = 42.0
var attack_cooldown_max: float = 1.0
var windup_duration: float = 0.24

@export var search_duration_max: float = 6.0
var search_timer: float = 0.0
var look_around_timer: float = 0.0
var last_known_player_pos: Vector2 = Vector2.ZERO

var gravity: float = 1400.0
var facing_dir: int = 1
var is_dead: bool = false
var is_alerted: bool = false
var walk_cycle: float = 0.0
var turn_cooldown: float = 0.0
var jump_cooldown: float = 0.0
var attack_timer: float = 0.0
var hurt_stun_timer: float = 0.0

var is_climbing: bool = false
var climb_timer: float = 0.0
var climb_target_pos: Vector2 = Vector2.ZERO

var is_winding_up: bool = false
var windup_timer: float = 0.0
var swing_visual_timer: float = 0.0

# Визуальные узлы ниндзя
var visuals: Node2D
var torso_poly: Polygon2D
var armor_poly: Polygon2D
var head_poly: Polygon2D
var mask_poly: Polygon2D
var eye_poly: Polygon2D
var scarf_line: Line2D
var leg_l: Line2D
var leg_r: Line2D
var arm_front: Line2D
var arm_back: Line2D
var weapon_node: Node2D
var weapon_poly: Polygon2D
var enemy_slash: Polygon2D
var stealth_mark: Polygon2D

var search_ui: Node2D
var search_bar_fill: Polygon2D

var floor_ray: RayCast2D
var jump_gap_ray: RayCast2D
var wall_ray: RayCast2D
var ledge_wall_ray: RayCast2D
var ledge_top_ray: RayCast2D

func _ready() -> void:
	add_to_group("enemies")
	_apply_class_stats()
	_setup_ninja_visuals()

func _apply_class_stats() -> void:
	scale = Vector2(1.0, 1.0) # Все враги строго одного человеческого роста!
	if enemy_type == 1: # HEAVY NINJA (Бронированный страж клана)
		max_hp = 7
		hp = 7
		attack_damage = 2
		patrol_speed = 45.0
		chase_speed = 120.0
		jump_velocity = -390.0
		vision_range = 190.0
		attack_range = 46.0
		attack_cooldown_max = 1.3
		windup_duration = 0.32
	elif enemy_type == 2: # ASSASSIN (Теневой синоби с алым шарфом)
		max_hp = 2
		hp = 2
		attack_damage = 1
		patrol_speed = 75.0
		chase_speed = 195.0
		jump_velocity = -440.0
		vision_range = 230.0
		attack_range = 38.0
		attack_cooldown_max = 0.65
		windup_duration = 0.16
	else: # GUARD NINJA (Рядовой патрульный синоби)
		max_hp = 4
		hp = 4
		attack_damage = 1
		patrol_speed = 55.0
		chase_speed = 155.0
		jump_velocity = -410.0
		vision_range = 205.0
		attack_range = 42.0
		attack_cooldown_max = 0.95
		windup_duration = 0.22

func _physics_process(delta: float) -> void:
	if is_dead:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		if not is_on_floor():
			velocity.y += gravity * delta
			move_and_slide()
		else:
			velocity = Vector2.ZERO
			set_physics_process(false)
		return

	turn_cooldown -= delta
	jump_cooldown -= delta
	attack_timer -= delta
	hurt_stun_timer -= delta
	swing_visual_timer -= delta

	if is_climbing:
		climb_timer -= delta
		global_position = global_position.lerp(climb_target_pos, 14.0 * delta)
		velocity = Vector2.ZERO
		if climb_timer <= 0.0:
			is_climbing = false
		_animate_ninja(delta)
		return

	if not is_on_floor():
		velocity.y += gravity * delta
		_check_enemy_ledge_climb()

	var player = _find_player()

	if hurt_stun_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		move_and_slide()
		_animate_ninja(delta)
		return

	if is_winding_up:
		velocity.x = move_toward(velocity.x, 0.0, 1000.0 * delta)
		windup_timer -= delta
		if windup_timer <= 0.0:
			is_winding_up = false
			_execute_attack(player)
		move_and_slide()
		_animate_ninja(delta)
		return

	var can_see = _can_see_player(player)
	if can_see:
		current_state = State.CHASE
		is_alerted = true
		search_timer = search_duration_max
		last_known_player_pos = player.global_position
	elif current_state == State.CHASE:
		current_state = State.SEARCH
		search_timer = search_duration_max
		look_around_timer = 1.2

	match current_state:
		State.CHASE:
			search_ui.visible = false
			if player:
				var dx = player.global_position.x - global_position.x
				var dy = player.global_position.y - global_position.y
				if abs(dx) > 8.0 and swing_visual_timer <= 0.0:
					facing_dir = 1 if dx > 0 else -1
				
				var dist_to_p = global_position.distance_to(player.global_position)
				if dist_to_p > attack_range or abs(dy) > 38.0:
					velocity.x = facing_dir * chase_speed
					_handle_parkour_jumps(dy, abs(dx))
				else:
					velocity.x = move_toward(velocity.x, 0.0, 1000.0 * delta)
					if attack_timer <= 0.0 and not is_civilian:
						_start_attack_windup()

		State.SEARCH:
			search_timer -= delta
			search_ui.visible = true
			var ratio = clamp(search_timer / search_duration_max, 0.0, 1.0)
			search_bar_fill.scale.x = ratio
			
			var dist_to_last = abs(last_known_player_pos.x - global_position.x)
			if dist_to_last > 24.0:
				facing_dir = 1 if last_known_player_pos.x > global_position.x else -1
				velocity.x = facing_dir * (patrol_speed * 1.35)
				_handle_parkour_jumps(last_known_player_pos.y - global_position.y, dist_to_last)
				if is_on_floor() and not floor_ray.is_colliding():
					velocity.x = 0.0
			else:
				velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
				look_around_timer -= delta
				if look_around_timer <= 0.0:
					facing_dir = -facing_dir
					look_around_timer = randf_range(1.1, 1.8)
					
			if search_timer <= 0.0:
				current_state = State.PATROL
				is_alerted = false
				search_ui.visible = false

		State.PATROL:
			search_ui.visible = false
			is_alerted = false
			velocity.x = facing_dir * patrol_speed
			if is_on_floor() and turn_cooldown <= 0.0:
				if not floor_ray.is_colliding() or wall_ray.is_colliding():
					facing_dir = -facing_dir
					turn_cooldown = 0.4

	visuals.scale.x = lerp(visuals.scale.x, float(facing_dir), 14.0 * delta)
	floor_ray.position.x = 16.0 * facing_dir
	jump_gap_ray.position.x = 46.0 * facing_dir
	wall_ray.target_position.x = 22.0 * facing_dir
	ledge_wall_ray.target_position.x = 20.0 * facing_dir
	ledge_top_ray.target_position.x = 20.0 * facing_dir

	move_and_slide()
	_animate_ninja(delta)

func _can_see_player(player: Node2D) -> bool:
	if not player or is_dead:
		return false
	if player.get("is_hidden") == true:
		return false
		
	var to_player: Vector2 = player.global_position - global_position
	var dist = to_player.length()
	var crouching = Input.is_action_pressed("crouch")
	var effective_range = vision_range * (0.6 if (crouching and not is_alerted) else 1.15)
	
	if dist > effective_range:
		return false
		
	var in_front = sign(to_player.x) == facing_dir and abs(to_player.y) < 95.0
	var too_close = dist < (24.0 if crouching else 40.0)
	if not in_front and not too_close and current_state == State.PATROL:
		return false
		
	var space = get_world_2d().direct_space_state
	var eye_pos = global_position + Vector2(0, -16)
	var target_pos = player.global_position + Vector2(0, -10)
	var query = PhysicsRayQueryParameters2D.create(eye_pos, target_pos)
	query.exclude = [self.get_rid()]
	# Исключаем попадание луча в других врагов
	query.collision_mask = 1 # Проверяем препятствия ТОЛЬКО в слое World!
	var hit = space.intersect_ray(query)
	if hit and hit.collider != player:
		return false
		
	return true

func _handle_parkour_jumps(dy_to_target: float, dx_to_target: float) -> void:
	if not is_on_floor() or jump_cooldown > 0.0:
		return
	if wall_ray.is_colliding():
		velocity.y = jump_velocity
		jump_cooldown = 0.55
	elif dy_to_target < -38.0 and dx_to_target < 95.0:
		velocity.y = jump_velocity * 1.05
		jump_cooldown = 0.65
	elif not floor_ray.is_colliding() and jump_gap_ray.is_colliding():
		velocity.y = jump_velocity * 0.95
		jump_cooldown = 0.6

func _check_enemy_ledge_climb() -> void:
	if velocity.y > -50.0 and ledge_wall_ray.is_colliding() and not ledge_top_ray.is_colliding():
		var col = ledge_wall_ray.get_collider()
		# Цепляемся ТОЛЬКО за геометрию мира, а не за игрока
		if col and not col.is_in_group("player"):
			is_climbing = true
			climb_timer = 0.26
			climb_target_pos = global_position + Vector2(facing_dir * 20.0, -30.0)
			velocity = Vector2.ZERO

func _start_attack_windup() -> void:
	is_winding_up = true
	windup_timer = windup_duration
	attack_timer = attack_cooldown_max

func _execute_attack(player: Node2D) -> void:
	swing_visual_timer = 0.20
	if is_on_floor():
		velocity.x = facing_dir * 135.0
		
	enemy_slash.visible = true
	enemy_slash.modulate.a = 0.9
	var tw = create_tween()
	tw.tween_property(enemy_slash, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func(): enemy_slash.visible = false)
	
	if player and is_instance_valid(player):
		var to_p = player.global_position - global_position
		if abs(to_p.x) <= attack_range + 16.0 and abs(to_p.y) < 42.0 and sign(to_p.x) == facing_dir:
			if player.has_method("take_damage"):
				player.take_damage(attack_damage, facing_dir)

func can_be_assassinated(attacker_pos: Vector2) -> bool:
	if is_dead or current_state == State.CHASE:
		return false
	var to_attacker = attacker_pos - global_position
	var is_behind = sign(to_attacker.x) != facing_dir
	var is_above = to_attacker.y < -20.0
	return is_behind or is_above

func execute_stealth_kill(from_dir: int) -> void:
	if is_dead:
		return
	hp = 0
	if stealth_mark: stealth_mark.visible = false
	_spawn_slash_particles(from_dir, 22)
	take_damage(999, from_dir)

func take_damage(amount: int = 1, from_dir: int = 0) -> void:
	if is_dead:
		return
		
	var knock_dir = from_dir if from_dir != 0 else -facing_dir
	hp -= amount
	current_state = State.CHASE
	is_alerted = true
	search_timer = search_duration_max
	var p = _find_player()
	if p:
		last_known_player_pos = p.global_position
	is_winding_up = false
	_spawn_slash_particles(knock_dir, 5 if hp > 0 else 12)
	
	if hp > 0:
		hurt_stun_timer = 0.15
		velocity = Vector2(knock_dir * 140.0, -80.0)
		if from_dir != 0:
			facing_dir = -from_dir
		var flash = create_tween()
		flash.tween_property(visuals, "modulate", Color(2.2, 2.2, 2.2), 0.05)
		flash.tween_property(visuals, "modulate", Color.WHITE, 0.1)
		return
		
	is_dead = true
	eye_poly.visible = false
	enemy_slash.visible = false
	if stealth_mark: stealth_mark.visible = false
	if search_ui: search_ui.visible = false
	
	collision_layer = 0
	velocity = Vector2(knock_dir * 140.0, -110.0)
	
	var tween = create_tween()
	tween.tween_property(visuals, "rotation", knock_dir * PI * 0.48, 0.25)
	tween.parallel().tween_property(visuals, "position:y", 15.0, 0.25)

func _spawn_slash_particles(dir: int, count: int) -> void:
	for i in range(count):
		var drop = Polygon2D.new()
		drop.top_level = true
		drop.global_position = global_position + Vector2(0, -8)
		drop.color = Color(0.65, 0.05, 0.08, 0.9)
		drop.polygon = PackedVector2Array([Vector2(-2, -2), Vector2(3, 0), Vector2(-1, 2)])
		add_child(drop)
		
		var vel = Vector2(dir * randf_range(70, 240), randf_range(-170, -30))
		var tw = create_tween()
		tw.tween_property(drop, "global_position", drop.global_position + vel * 0.32, 0.32)
		tw.parallel().tween_property(drop, "modulate:a", 0.0, 0.32)
		tw.tween_callback(drop.queue_free)

func _find_player() -> Node2D:
	var parent = get_parent()
	if parent and parent.has_node("Player"):
		return parent.get_node("Player")
	return null

# --- АНАТОМИЯ И КОСТЮМЫ НИНДЗЯ (СИНОБИ-СЁДЗОКУ) ---

func _setup_ninja_visuals() -> void:
	visuals = Node2D.new()
	add_child(visuals)
	
	var cloth_dark = Color(0.04, 0.04, 0.05)
	var cloth_mid = Color(0.08, 0.08, 0.10)
	var steel_col = Color(0.78, 0.82, 0.9)
	var accent_color = Color(0.65, 0.08, 0.12) if enemy_type == 2 else Color(0.18, 0.18, 0.22)
	
	floor_ray = RayCast2D.new()
	floor_ray.position = Vector2(16, 0)
	floor_ray.target_position = Vector2(0, 38)
	floor_ray.collision_mask = 1
	floor_ray.enabled = true
	add_child(floor_ray)
	
	jump_gap_ray = RayCast2D.new()
	jump_gap_ray.position = Vector2(46, 0)
	jump_gap_ray.target_position = Vector2(0, 48)
	jump_gap_ray.collision_mask = 1
	jump_gap_ray.enabled = true
	add_child(jump_gap_ray)
	
	wall_ray = RayCast2D.new()
	wall_ray.position = Vector2(0, 2)
	wall_ray.target_position = Vector2(22, 0)
	wall_ray.collision_mask = 1
	wall_ray.enabled = true
	add_child(wall_ray)
	
	ledge_wall_ray = RayCast2D.new()
	ledge_wall_ray.position = Vector2(0, -10)
	ledge_wall_ray.target_position = Vector2(20, 0)
	ledge_wall_ray.collision_mask = 1
	ledge_wall_ray.enabled = true
	add_child(ledge_wall_ray)
	
	ledge_top_ray = RayCast2D.new()
	ledge_top_ray.position = Vector2(0, -28)
	ledge_top_ray.target_position = Vector2(20, 0)
	ledge_top_ray.collision_mask = 1
	ledge_top_ray.enabled = true
	add_child(ledge_top_ray)

	# 1. Задняя рука и задняя нога в обмотках кяхан
	arm_back = Line2D.new()
	arm_back.width = 4.2
	arm_back.default_color = cloth_mid
	arm_back.joint_mode = Line2D.LINE_JOINT_ROUND
	arm_back.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arm_back.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(arm_back)

	leg_r = Line2D.new()
	leg_r.width = 4.8
	leg_r.default_color = cloth_mid
	leg_r.joint_mode = Line2D.LINE_JOINT_ROUND
	leg_r.begin_cap_mode = Line2D.LINE_CAP_ROUND
	leg_r.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(leg_r)

	# 2. Торс синоби (куртка уваги, пояс оби, накладки)
	torso_poly = Polygon2D.new()
	torso_poly.color = cloth_dark
	torso_poly.polygon = PackedVector2Array([
		Vector2(-3, -13), Vector2(3, -13),  # Шея
		Vector2(7, -11), Vector2(8, -4),    # Плечи и грудь с запахом куртки
		Vector2(6, 4), Vector2(6, 8),       # Пояс оби
		Vector2(-6, 8), Vector2(-5, 4),
		Vector2(-8, -4), Vector2(-6, -11)
	])
	visuals.add_child(torso_poly)

	# Доспех на груди (у тяжелого ниндзя) или жилет
	if enemy_type == 1:
		armor_poly = Polygon2D.new()
		armor_poly.color = Color(0.14, 0.14, 0.17)
		armor_poly.polygon = PackedVector2Array([
			Vector2(-6, -9), Vector2(6, -9), Vector2(7, -2), Vector2(5, 5), Vector2(-5, 5), Vector2(-7, -2)
		])
		torso_poly.add_child(armor_poly)

	# 3. Передняя нога в шароварах и обмотках
	leg_l = Line2D.new()
	leg_l.width = 5.2
	leg_l.default_color = cloth_dark
	leg_l.joint_mode = Line2D.LINE_JOINT_ROUND
	leg_l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	leg_l.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(leg_l)

	# 4. Голова ниндзя в капюшоне синоби и маске (фукумэн)
	head_poly = Polygon2D.new()
	head_poly.color = cloth_dark
	head_poly.position = Vector2(1, -16)
	head_poly.polygon = PackedVector2Array([
		Vector2(-5, -5), Vector2(3, -5), Vector2(6, 0), Vector2(4, 5), Vector2(-4, 5), Vector2(-6, 0)
	])
	visuals.add_child(head_poly)

	# Маска-повязка на лице
	mask_poly = Polygon2D.new()
	mask_poly.color = cloth_mid
	mask_poly.polygon = PackedVector2Array([
		Vector2(-2, 0), Vector2(5.5, 0), Vector2(4, 4.5), Vector2(-3, 4.5)
	])
	head_poly.add_child(mask_poly)

	# Глаз (белый в покое, красный в бою, желтый в поиске)
	eye_poly = Polygon2D.new()
	eye_poly.color = Color(0.9, 0.85, 0.7, 0.9)
	eye_poly.position = Vector2(3.0, -0.5)
	eye_poly.polygon = PackedVector2Array([
		Vector2(-1.5, -0.9), Vector2(2, -0.4), Vector2(1.5, 1), Vector2(-1.5, 0.5)
	])
	head_poly.add_child(eye_poly)

	# Развевающийся красный шарф у ассасина
	if enemy_type == 2:
		scarf_line = Line2D.new()
		scarf_line.width = 3.0
		scarf_line.default_color = accent_color
		scarf_line.points = PackedVector2Array([Vector2(-4, -13), Vector2(-12, -10), Vector2(-22, -14)])
		visuals.add_child(scarf_line)

	# 5. Рука и Меч ниндзято
	arm_front = Line2D.new()
	arm_front.width = 4.4
	arm_front.default_color = cloth_dark
	arm_front.joint_mode = Line2D.LINE_JOINT_ROUND
	arm_front.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arm_front.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(arm_front)

	weapon_node = Node2D.new()
	visuals.add_child(weapon_node)

	weapon_poly = Polygon2D.new()
	weapon_poly.color = steel_col
	# Прямой ниндзято или парные клинки
	weapon_poly.polygon = PackedVector2Array([
		Vector2(-6, -1), Vector2(0, -1), Vector2(0, -3.5), Vector2(2, -3.5),
		Vector2(2, -1.2), Vector2(28, -1.0), Vector2(32, 0.5), Vector2(28, 1.2), Vector2(2, 1.2)
	])
	weapon_node.add_child(weapon_poly)

	enemy_slash = Polygon2D.new()
	enemy_slash.color = Color(1.0, 0.35, 0.3, 0.85)
	enemy_slash.polygon = PackedVector2Array([
		Vector2(6, -24), Vector2(32, -16), Vector2(48, 0),
		Vector2(34, 18), Vector2(10, 20), Vector2(32, 2), Vector2(24, -10)
	])
	enemy_slash.visible = false
	visuals.add_child(enemy_slash)

	stealth_mark = Polygon2D.new()
	stealth_mark.position = Vector2(0, -36)
	stealth_mark.color = Color(0.85, 0.08, 0.12, 0.9)
	stealth_mark.polygon = PackedVector2Array([
		Vector2(0, -6), Vector2(4.5, 0), Vector2(0, 6), Vector2(-4.5, 0)
	])
	stealth_mark.visible = false
	visuals.add_child(stealth_mark)

	search_ui = Node2D.new()
	search_ui.position = Vector2(0, -34)
	search_ui.visible = false
	add_child(search_ui)

	var search_bg = Polygon2D.new()
	search_bg.color = Color(0.05, 0.05, 0.07, 0.8)
	search_bg.polygon = PackedVector2Array([
		Vector2(-14, -2), Vector2(14, -2), Vector2(14, 2), Vector2(-14, 2)
	])
	search_ui.add_child(search_bg)

	search_bar_fill = Polygon2D.new()
	search_bar_fill.position = Vector2(-13, 0)
	search_bar_fill.color = Color(0.95, 0.78, 0.25, 0.95)
	search_bar_fill.polygon = PackedVector2Array([
		Vector2(0, -1.2), Vector2(26, -1.2), Vector2(26, 1.2), Vector2(0, 1.2)
	])
	search_ui.add_child(search_bar_fill)

func _animate_ninja(delta: float) -> void:
	if current_state == State.CHASE:
		eye_poly.color = Color(1.0, 0.18, 0.18)
	elif current_state == State.SEARCH:
		eye_poly.color = Color(1.0, 0.78, 0.2)
	else:
		eye_poly.color = Color(0.9, 0.85, 0.7, 0.9)

	var target_tilt = clamp((velocity.x / chase_speed) * 0.16, -0.2, 0.2)
	torso_poly.rotation = lerp(torso_poly.rotation, target_tilt * facing_dir, 10.0 * delta)

	var hip = Vector2(0, 6)
	if is_climbing:
		leg_l.points = PackedVector2Array([hip, Vector2(8, 6), Vector2(4, 15)])
		leg_r.points = PackedVector2Array([hip, Vector2(4, 10), Vector2(-2, 19)])
		arm_front.points = PackedVector2Array([Vector2(2, -9), Vector2(9, -14), Vector2(14, -6)])
		arm_back.points = PackedVector2Array([Vector2(-2, -9), Vector2(6, -14), Vector2(11, -6)])
		return
	elif not is_on_floor():
		leg_l.points = PackedVector2Array([hip, Vector2(8, 9), Vector2(2, 17)])
		leg_r.points = PackedVector2Array([hip, Vector2(-3, 12), Vector2(-8, 20)])
	elif abs(velocity.x) > 5.0:
		walk_cycle += delta * (14.5 if current_state == State.CHASE else 7.5)
		var s1 = sin(walk_cycle)
		var s2 = sin(walk_cycle + PI)
		var stride = 10.5 if current_state == State.CHASE else 7.0
		var lift1 = max(0.0, -cos(walk_cycle)) * 5.5
		var lift2 = max(0.0, -cos(walk_cycle + PI)) * 5.5
		
		var foot1 = Vector2(s1 * stride, 22.0 - lift1)
		var knee1 = (hip + foot1) * 0.5 + Vector2(5.5, -2.5)
		leg_l.points = PackedVector2Array([hip, knee1, foot1])
		
		var foot2 = Vector2(s2 * stride, 22.0 - lift2)
		var knee2 = (hip + foot2) * 0.5 + Vector2(5.0, -2.5)
		leg_r.points = PackedVector2Array([hip, knee2, foot2])
	else:
		leg_l.points = PackedVector2Array([hip, Vector2(5, 14), Vector2(4, 22)])
		leg_r.points = PackedVector2Array([hip, Vector2(-1, 14), Vector2(-4, 22)])
		
	var sh_f = Vector2(2, -9)
	var sh_b = Vector2(-2, -9)
	var hand_pos = Vector2(9, -1)
	var wep_angle = -0.35

	if is_winding_up:
		hand_pos = Vector2(-4, -17)
		wep_angle = -2.1
	elif swing_visual_timer > 0.0:
		hand_pos = Vector2(16, 5)
		wep_angle = 0.45
	elif abs(velocity.x) > 5.0:
		var bob = sin(walk_cycle) * 2.5
		hand_pos = Vector2(9, -1 + bob)
		wep_angle = -0.35 + bob * 0.04

	var elbow_f = (sh_f + hand_pos) * 0.5 + Vector2(-3.5, 3.0)
	arm_front.points = PackedVector2Array([sh_f, elbow_f, hand_pos])
	arm_back.points = PackedVector2Array([sh_b, elbow_f + Vector2(-2, 1), hand_pos + Vector2(-3, 1)])
	
	weapon_node.position = hand_pos
	weapon_node.rotation = lerp_angle(weapon_node.rotation, wep_angle, 18.0 * delta)

	if scarf_line:
		var wave = sin(Time.get_ticks_msec() * 0.012) * 6.0
		scarf_line.points = PackedVector2Array([
			Vector2(-4, -13),
			Vector2(-12 - velocity.x * 0.02, -10 + wave * 0.5),
			Vector2(-24 - velocity.x * 0.04, -12 + wave)
		])

	var p = _find_player()
	if stealth_mark and p and not is_dead and current_state != State.CHASE and not p.get("is_hidden"):
		var to_p = p.global_position - global_position
		var is_behind = sign(to_p.x) != facing_dir
		var is_above = to_p.y < -22.0 and abs(to_p.x) < 42.0
		if to_p.length() < 75.0 and (is_behind or is_above):
			stealth_mark.visible = true
			var pulse = 1.0 + sin(Time.get_ticks_msec() * 0.015) * 0.22
			stealth_mark.scale = Vector2(pulse, pulse)
		else:
			stealth_mark.visible = false
	elif stealth_mark:
		stealth_mark.visible = false
