extends CharacterBody2D

# --- ХАРАКТЕРИСТИКИ И ЗДОРОВЬЕ ---
@export_group("Player Stats")
@export var max_hp: int = 5
@export var sword_damage: int = 2
@export var kunai_damage: int = 1
var hud_layer: CanvasLayer
var hp_icons: Array[Polygon2D] = []
var vignette_rect: ColorRect
var current_hp: int = 5
var ult_charge: float = 100.0 # 100% заряжено для обучения
var is_ulting: bool = false
var is_blocking: bool = false
var invuln_timer: float = 0.0

# --- НАСТРОЙКИ ДВИЖЕНИЯ ---
@export_group("Movement")
@export var max_speed: float = 210.0
@export var stealth_speed: float = 85.0
@export var block_walk_speed: float = 65.0
@export var acceleration: float = 1100.0
@export var friction: float = 1400.0
@export var air_resistance: float = 500.0

# --- НАСТРОЙКИ ПРЫЖКА И ДВОЙНОГО ПРЫЖКА ---
@export_group("Jump & Gravity")
@export var jump_velocity: float = -420.0
@export var double_jump_velocity: float = -370.0
@export var max_jumps: int = 2
@export var gravity_up: float = 1050.0
@export var gravity_down: float = 1550.0
@export var coyote_time_max: float = 0.12
@export var jump_buffer_max: float = 0.12

# --- НАСТРОЙКИ РЫВКА И СТЕН ---
@export_group("Ninja Dash & Wall")
@export var dash_speed: float = 620.0
@export var dash_duration: float = 0.14
@export var dash_cooldown: float = 0.65
@export var wall_slide_speed: float = 70.0
@export var wall_jump_force: Vector2 = Vector2(340.0, -390.0)

# --- БОЕВКА И ГАДЖЕТЫ (КАТАНА, КУНАЙ, КРЮК) ---
@export_group("Weapons & Gadgets")
@export var attack_cooldown: float = 0.30
@export var attack_lunge: float = 250.0
@export var kunai_cooldown: float = 0.32
@export var kunai_speed: float = 880.0
@export var grapple_max_dist: float = 480.0
@export var grapple_pull_speed: float = 680.0

# --- СОСТОЯНИЕ МОРАЛИ ---
@export_group("Narrative State")
@export var is_traumatized: bool = false

# Ссылки на узлы
@onready var visuals: Node2D = $Visuals
@onready var body_poly: Polygon2D = $Visuals/ColorRect
@onready var ray_wall: RayCast2D = $LedgeRayWall
@onready var ray_top: RayCast2D = $LedgeRayTop
@onready var sword_hitbox: Area2D = $SwordHitbox

# Части тела и оружия
var head_node: Polygon2D
var eye_visual: Polygon2D
var scabbard_poly: Polygon2D
var scabbard_hilt: Polygon2D
var leg_front: Line2D
var leg_back: Line2D
var arm_front: Line2D
var arm_back: Line2D
var hand_weapon_node: Node2D
var katana_in_hand: Polygon2D
var kunai_in_hand: Polygon2D
var slash_visual: Polygon2D
var haku_eyelids: Polygon2D
var haku_blink_timer: float = 3.0

# Крюк-кошка (Кагинава)
var rope_line: Line2D
var hook_claw: Polygon2D
var is_grappling: bool = false
var grapple_flying: bool = false
var grapple_target: Vector2 = Vector2.ZERO
var grapple_hook_pos: Vector2 = Vector2.ZERO

# Две ленты повязки
var scarf_top: Line2D
var scarf_bottom: Line2D
var pts_top: Array[Vector2] = []
var pts_bottom: Array[Vector2] = []
var scarf_len: int = 10

# Счетчики и таймеры
var jumps_left: int = 2
var flip_angle: float = 0.0
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var dash_timer: float = 0.0
var dash_cd_timer: float = 0.0
var attack_cd_timer: float = 0.0
var kunai_cd_timer: float = 0.0
var walk_cycle: float = 0.0

# Таймеры анимации рук
var sword_anim_timer: float = 0.0
var throw_anim_timer: float = 0.0

# Моргание
var blink_timer: float = 2.5
var blink_duration_timer: float = 0.0
var is_blinking: bool = false
var double_blink_pending: bool = false

# Флаги состояний
var is_dashing: bool = false
var is_wall_sliding: bool = false
var is_hanging: bool = false
var is_hidden: bool = false
var in_hide_spot_count: int = 0
var facing_dir: int = 1
var was_in_air: bool = false
var combo_flip: bool = false

# Активные летящие кунаи
var active_kunais: Array[Dictionary] = []

func _ready() -> void:
	add_to_group("player")
	current_hp = max_hp
	_setup_art_ninja_visuals()
	_setup_hud()
	sword_hitbox.monitoring = false
	blink_timer = randf_range(1.5, 4.0)
	if not sword_hitbox.body_entered.is_connected(_on_sword_hit):
		sword_hitbox.body_entered.connect(_on_sword_hit)
	if not sword_hitbox.area_entered.is_connected(_on_sword_hit):
		sword_hitbox.area_entered.connect(_on_sword_hit)

func _physics_process(delta: float) -> void:
	var cs = get_parent().get_node_or_null("CutsceneManager")
	if cs and cs.get("is_playing") == true:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		if not is_on_floor():
			velocity.y += get_gravity().y * delta
		move_and_slide()
		_animate_ninja_pose(delta)
		return
	_update_timers(delta)
	_update_eye(delta)
	_update_projectiles(delta)
	_update_hud_pulse(delta)
	
	# Проверка блока (работает на действие "block" или клавишу F)
	var block_pressed = (InputMap.has_action("block") and Input.is_action_pressed("block")) or Input.is_key_pressed(KEY_F)
	is_blocking = block_pressed and is_on_floor() and not is_hanging and not is_dashing and sword_anim_timer <= 0.0
	if (Input.is_key_pressed(KEY_R) or Input.is_key_pressed(KEY_Q)) and ult_charge >= 100.0 and not is_ulting:
		_trigger_ultimate()
	is_hidden = (in_hide_spot_count > 0) and sword_anim_timer <= 0.0 and throw_anim_timer <= 0.0 and not is_dashing
	visuals.modulate.a = lerp(visuals.modulate.a, 0.38 if is_hidden else 1.0, 12.0 * delta)
	# 1. Крюк-кошка (Клавиша E)
	if InputMap.has_action("grapple") and Input.is_action_just_pressed("grapple") and not is_traumatized:
		_try_shoot_grapple()
	if InputMap.has_action("grapple") and Input.is_action_just_released("grapple"):
		_cancel_grapple()
		
	if is_grappling or grapple_flying:
		_process_grapple(delta)
		if is_grappling:
			move_and_slide()
			_animate_ninja_pose(delta)
			_update_dual_scarf(delta)
			return

	# 2. Атака Катаной (ЛКМ) и Метание Куная (ПКМ)
	if Input.is_action_just_pressed("attack") and attack_cd_timer <= 0 and not is_hanging:
		is_blocking = false
		_perform_attack()
	if InputMap.has_action("throw_kunai") and Input.is_action_just_pressed("throw_kunai") and kunai_cd_timer <= 0 and not is_hanging and not is_blocking:
		_perform_kunai_throw()

	# 3. Рывок
	if is_dashing:
		_process_dash(delta)
		move_and_slide()
		_animate_ninja_pose(delta)
		_update_dual_scarf(delta)
		return

	# 4. Вис на краю уступа
	if is_hanging:
		velocity = Vector2.ZERO
		jumps_left = max_jumps
		if Input.is_action_just_pressed("jump"):
			is_hanging = false
			velocity.y = jump_velocity * 0.95
		elif Input.is_action_just_pressed("crouch"):
			is_hanging = false
		_animate_ninja_pose(delta)
		_update_dual_scarf(delta)
		return

	var input_dir: float = Input.get_axis("move_left", "move_right")
	if input_dir != 0 and sword_anim_timer <= 0.05 and throw_anim_timer <= 0.05:
		facing_dir = int(sign(input_dir))
		ray_wall.target_position.x = abs(ray_wall.target_position.x) * facing_dir
		ray_top.target_position.x = abs(ray_top.target_position.x) * facing_dir
		sword_hitbox.scale.x = facing_dir

	# 5. Гравитация и стены
	if not is_on_floor():
		was_in_air = true
		var current_gravity = gravity_up if velocity.y < 0 else gravity_down
		
		if is_on_wall_only() and input_dir == facing_dir and velocity.y > 0:
			is_wall_sliding = true
			jumps_left = max_jumps
			velocity.y = move_toward(velocity.y, wall_slide_speed, current_gravity * delta)
		else:
			is_wall_sliding = false
			velocity.y += current_gravity * delta
			
		_check_ledge_grab()
	else:
		if was_in_air:
			_on_landed()
			was_in_air = false
		coyote_timer = coyote_time_max
		jumps_left = max_jumps
		flip_angle = 0.0
		is_wall_sliding = false

	# 6. Прыжок, Прыжок от стены и Двойной прыжок
	if jump_buffer_timer > 0 and not is_blocking:
		if coyote_timer > 0:
			_perform_jump()
		elif is_wall_sliding:
			_perform_wall_jump()
		elif jumps_left > 0 and not is_traumatized:
			_perform_double_jump()

	if Input.is_action_just_released("jump") and velocity.y < jump_velocity * 0.4:
		velocity.y = jump_velocity * 0.4

	# 7. Рывок (Shift)
	if InputMap.has_action("dash") and Input.is_action_just_pressed("dash") and dash_cd_timer <= 0 and not is_traumatized:
		_start_dash()

	# 8. Горизонтальное движение
	var target_speed = max_speed
	if is_blocking:
		target_speed = block_walk_speed
	elif Input.is_action_pressed("crouch") or is_traumatized:
		target_speed = stealth_speed

	if input_dir != 0:
		var accel = acceleration if is_on_floor() else acceleration * 0.65
		velocity.x = move_toward(velocity.x, input_dir * target_speed, accel * delta)
	else:
		var decel = friction if is_on_floor() else air_resistance
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)

	move_and_slide()
	_animate_ninja_pose(delta)
	_update_dual_scarf(delta)

# --- ЗДОРОВЬЕ, ПОЛУЧЕНИЕ УРОНА И БЛОК КАТАНОЙ ---

func take_damage(dmg: int = 1, from_dir: int = 1) -> void:
	if is_dashing or invuln_timer > 0.0:
		return
		
	if is_blocking and from_dir != facing_dir:
		velocity = Vector2(from_dir * 160.0, -40.0)
		visuals.scale = Vector2(1.25 * facing_dir, 0.8)
		_spawn_parry_sparks()
		return
		
	current_hp = max(0, current_hp - dmg)
	invuln_timer = 0.45
	velocity = Vector2(from_dir * 260.0, -210.0)
	visuals.scale = Vector2(1.35 * facing_dir, 0.65)
	_spawn_blood_drops(from_dir)
	_on_hp_changed() # Обновляем индикатор здоровья на экране!
	
	var tw = create_tween()
	tw.tween_property(visuals, "modulate", Color(2.5, 0.3, 0.3), 0.08)
	tw.tween_property(visuals, "modulate", Color.WHITE, 0.15)
	
	if current_hp <= 0:
		get_tree().reload_current_scene()

# --- МИНИМАЛИСТИЧНЫЙ ИНТЕРФЕЙС ЗДОРОВЬЯ (HUD) ---

func _setup_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	
	# 1. Экранная рамка ранения (кровавая вспышка при ударе и пульс при 1 HP)
	vignette_rect = ColorRect.new()
	vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_rect.color = Color(0.45, 0.02, 0.04, 0.0)
	hud_layer.add_child(vignette_rect)
	
	# 2. Контейнер под кристаллы/печати жизни в левом верхнем углу
	for i in range(max_hp):
		var pos = Vector2(36 + i * 24, 36)
		
		# Темная подложка-контур (остается видна, когда жизнь потеряна)
		var bg_shard = Polygon2D.new()
		bg_shard.position = pos
		bg_shard.color = Color(0.05, 0.05, 0.07, 0.75)
		bg_shard.polygon = PackedVector2Array([
			Vector2(0, -11), Vector2(7, 0), Vector2(0, 11), Vector2(-7, 0)
		])
		hud_layer.add_child(bg_shard)
		
		# Светящийся белый осколок духа
		var shard = Polygon2D.new()
		shard.position = pos
		shard.color = Color(0.92, 0.96, 1.0, 0.92)
		shard.polygon = PackedVector2Array([
			Vector2(0, -8), Vector2(4.5, 0), Vector2(0, 8), Vector2(-4.5, 0)
		])
		hud_layer.add_child(shard)
		hp_icons.append(shard)

func _on_hp_changed() -> void:
	# Вспышка багрового экрана при получении ранения
	if vignette_rect:
		vignette_rect.color.a = 0.28
		var v_tw = create_tween()
		v_tw.tween_property(vignette_rect, "color:a", 0.0, 0.45)

	# Гасим потерянные осколки с красивой анимацией раскола
	for i in range(hp_icons.size()):
		var shard = hp_icons[i]
		if i >= current_hp and shard.visible:
			var tw = create_tween()
			shard.color = Color(0.85, 0.1, 0.15, 1.0) # Багровая вспышка
			tw.tween_property(shard, "scale", Vector2(1.6, 0.2), 0.18)
			tw.parallel().tween_property(shard, "modulate:a", 0.0, 0.18)
			tw.tween_callback(func(): shard.visible = false)

func _update_hud_pulse(delta: float) -> void:
	var t = Time.get_ticks_msec() * 0.005
	
	# Легкое «дыхание» живых кристаллов здоровья
	for i in range(current_hp):
		if i < hp_icons.size():
			var pulse = 1.0 + sin(t + i * 0.6) * 0.07
			hp_icons[i].scale = Vector2(pulse, pulse)
			
	# Если осталась последняя жизнь (1 HP) — последний кристалл и экран тревожно пульсируют!
	if current_hp == 1 and hp_icons.size() > 0:
		var heartbeat = abs(sin(t * 2.5))
		hp_icons[0].color = Color(0.95, 0.95 - heartbeat * 0.6, 0.95 - heartbeat * 0.6, 0.95)
		if vignette_rect and invuln_timer <= 0.0:
			vignette_rect.color.a = lerp(vignette_rect.color.a, heartbeat * 0.16, 8.0 * delta)

func _spawn_parry_sparks() -> void:
	for i in range(7):
		var spark = Polygon2D.new()
		spark.top_level = true
		spark.global_position = global_position + Vector2(facing_dir * 16, -10)
		spark.color = Color(1.0, 0.92, 0.55)
		spark.polygon = PackedVector2Array([Vector2(-3, -1), Vector2(4, 0), Vector2(-2, 1.5)])
		spark.rotation = randf() * TAU
		add_child(spark)
		
		var vel = Vector2(facing_dir * randf_range(60, 200), randf_range(-170, 90))
		var tw = create_tween()
		tw.tween_property(spark, "global_position", spark.global_position + vel * 0.22, 0.22)
		tw.parallel().tween_property(spark, "modulate:a", 0.0, 0.22)
		tw.tween_callback(spark.queue_free)

func _spawn_blood_drops(dir: int) -> void:
	for i in range(8):
		var drop = Polygon2D.new()
		drop.top_level = true
		drop.global_position = global_position + Vector2(0, -10)
		drop.color = Color(0.65, 0.05, 0.08, 0.9)
		drop.polygon = PackedVector2Array([Vector2(-2, -2), Vector2(3, 0), Vector2(-1, 2)])
		add_child(drop)
		
		var vel = Vector2(dir * randf_range(70, 220), randf_range(-160, -20))
		var tw = create_tween()
		tw.tween_property(drop, "global_position", drop.global_position + vel * 0.3, 0.3)
		tw.parallel().tween_property(drop, "modulate:a", 0.0, 0.3)
		tw.tween_callback(drop.queue_free)

# --- СБОРКА СИЛУЭТА, ДВУХ РУК И ОРУЖИЯ ---

func _setup_art_ninja_visuals() -> void:
	var silhouette_col = Color(0.18, 0.26, 0.36)
	var steel_col = Color(0.82, 0.86, 0.92)
	
	arm_back = Line2D.new()
	arm_back.width = 4.0
	arm_back.default_color = Color(0.06, 0.06, 0.08)
	arm_back.joint_mode = Line2D.LINE_JOINT_ROUND
	arm_back.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arm_back.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(arm_back)

	leg_back = Line2D.new()
	leg_back.width = 5.0
	leg_back.default_color = silhouette_col
	leg_back.joint_mode = Line2D.LINE_JOINT_ROUND
	leg_back.begin_cap_mode = Line2D.LINE_CAP_ROUND
	leg_back.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(leg_back)
	
	scabbard_poly = Polygon2D.new()
	scabbard_poly.color = silhouette_col
	scabbard_poly.polygon = PackedVector2Array([
		Vector2(-19, 13), Vector2(4, -9), Vector2(6, -7), Vector2(-17, 15)
	])
	scabbard_poly.position = Vector2(-2, -2)
	visuals.add_child(scabbard_poly)

	scabbard_hilt = Polygon2D.new()
	scabbard_hilt.color = Color(0.15, 0.15, 0.18)
	scabbard_hilt.polygon = PackedVector2Array([
		Vector2(3, -10), Vector2(6, -13), Vector2(8, -11), Vector2(5, -8),
		Vector2(6, -11), Vector2(14, -19), Vector2(16, -17), Vector2(8, -9)
	])
	scabbard_poly.add_child(scabbard_hilt)

	body_poly.color = silhouette_col
	body_poly.polygon = PackedVector2Array([
		Vector2(-5, -12), Vector2(6, -12),
		Vector2(9, -4), Vector2(6, 6),
		Vector2(-5, 6), Vector2(-8, -3)
	])
	visuals.move_child(body_poly, visuals.get_child_count() - 1)
	
	leg_front = Line2D.new()
	leg_front.width = 5.5
	leg_front.default_color = silhouette_col
	leg_front.joint_mode = Line2D.LINE_JOINT_ROUND
	leg_front.begin_cap_mode = Line2D.LINE_CAP_ROUND
	leg_front.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(leg_front)

	var _haku_blue_grey = Color(0.18, 0.26, 0.36)
	var haku_dark_blue = Color(0.11, 0.16, 0.24)
	var blonde_hair = Color(0.92, 0.85, 0.58)
	var skin_col = Color(0.88, 0.76, 0.65)
	var headband_col = Color(0.75, 0.78, 0.82)

	head_node = Polygon2D.new()
	head_node.color = skin_col
	head_node.position = Vector2(2, -16)
	head_node.polygon = PackedVector2Array([
		Vector2(-6, -7), Vector2(4, -7), Vector2(7, -2),
		Vector2(6, 5), Vector2(-1, 6), Vector2(-7, 2)
	])
	visuals.add_child(head_node)

	# 1. Высокая полумаска до переносицы
	var half_mask = Polygon2D.new()
	half_mask.color = haku_dark_blue
	half_mask.polygon = PackedVector2Array([
		Vector2(-6, -1), Vector2(7, -1), Vector2(6, 5), Vector2(-1, 6), Vector2(-7, 2)
	])
	head_node.add_child(half_mask)

	# 2. Крупные выразительные глаза со зрачками (как на скетче!)
	var eyes_white = Polygon2D.new()
	eyes_white.color = Color(0.96, 0.96, 0.98)
	eyes_white.polygon = PackedVector2Array([
		Vector2(-1, -4.5), Vector2(6.5, -4.5), Vector2(6.5, -0.5), Vector2(-1, -0.5)
	])
	head_node.add_child(eyes_white)

	var pupil_1 = Polygon2D.new()
	pupil_1.color = Color.BLACK
	pupil_1.polygon = PackedVector2Array([Vector2(0.5, -3.5), Vector2(2, -3.5), Vector2(2, -1.5), Vector2(0.5, -1.5)])
	eyes_white.add_child(pupil_1)

	var pupil_2 = Polygon2D.new()
	pupil_2.color = Color.BLACK
	pupil_2.polygon = PackedVector2Array([Vector2(4, -3.5), Vector2(5.5, -3.5), Vector2(5.5, -1.5), Vector2(4, -1.5)])
	eyes_white.add_child(pupil_2)

	# 3. Светлая налобная повязка (хитай-атэ)
	var headband = Polygon2D.new()
	headband.color = headband_col
	headband.polygon = PackedVector2Array([
		Vector2(-6.5, -6.5), Vector2(5.5, -6.5), Vector2(6, -4.2), Vector2(-6.8, -4.2)
	])
	head_node.add_child(headband)
	
	# Веки Хаку для естественного моргания
	haku_eyelids = Polygon2D.new()
	haku_eyelids.color = skin_col
	haku_eyelids.position = Vector2(2.75, -4.5)
	haku_eyelids.scale.y = 0.0
	haku_eyelids.polygon = PackedVector2Array([
		Vector2(-4.0, 0), Vector2(4.0, 0), Vector2(4.0, 4.2), Vector2(-4.0, 4.2)
	])
	head_node.add_child(haku_eyelids)

	# 4. Пышные торчащие светлые вихры поверх повязки
	var hair_poly = Polygon2D.new()
	hair_poly.color = blonde_hair
	hair_poly.polygon = PackedVector2Array([
		Vector2(-7, -6), Vector2(-11, -11), Vector2(-5, -9),
		Vector2(-6, -14), Vector2(-1, -10), Vector2(2, -14),
		Vector2(4, -9), Vector2(9, -11), Vector2(6, -6)
	])
	head_node.add_child(hair_poly)

	eye_visual = Polygon2D.new()
	eye_visual.color = Color(0.92, 0.96, 1.0, 0.95)
	eye_visual.position = Vector2(2.5, -0.5)
	eye_visual.polygon = PackedVector2Array([
		Vector2(-1.8, -1.1), Vector2(2.2, -0.4), Vector2(1.2, 1.2), Vector2(-2.0, 0.5)
	])
	head_node.add_child(eye_visual)

	arm_front = Line2D.new()
	arm_front.width = 4.5
	arm_front.default_color = silhouette_col
	arm_front.joint_mode = Line2D.LINE_JOINT_ROUND
	arm_front.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arm_front.end_cap_mode = Line2D.LINE_CAP_ROUND
	visuals.add_child(arm_front)

	hand_weapon_node = Node2D.new()
	visuals.add_child(hand_weapon_node)

	katana_in_hand = Polygon2D.new()
	katana_in_hand.color = steel_col
	katana_in_hand.polygon = PackedVector2Array([
		Vector2(-6, -1), Vector2(0, -1),
		Vector2(0, -4), Vector2(2, -4),
		Vector2(2, -1.5), Vector2(34, -1.0), Vector2(39, 0.5), Vector2(33, 1.5), Vector2(2, 1.2)
	])
	katana_in_hand.visible = false
	hand_weapon_node.add_child(katana_in_hand)

	kunai_in_hand = Polygon2D.new()
	kunai_in_hand.color = steel_col
	kunai_in_hand.polygon = PackedVector2Array([
		Vector2(-5, 0), Vector2(-2, -2), Vector2(-2, 2),
		Vector2(2, -3.5), Vector2(14, 0), Vector2(2, 3.5)
	])
	kunai_in_hand.visible = false
	hand_weapon_node.add_child(kunai_in_hand)

	rope_line = Line2D.new()
	rope_line.top_level = true
	rope_line.width = 2.0
	rope_line.default_color = Color(0.18, 0.18, 0.22)
	rope_line.visible = false
	add_child(rope_line)

	hook_claw = Polygon2D.new()
	hook_claw.top_level = true
	hook_claw.color = steel_col
	hook_claw.polygon = PackedVector2Array([
		Vector2(-4, -1), Vector2(5, 0),
		Vector2(1, -7), Vector2(7, 0), Vector2(1, 7),
		Vector2(5, 0), Vector2(-4, 1)
	])
	hook_claw.visible = false
	add_child(hook_claw)

	var curve = Curve.new()
	curve.add_point(Vector2(0.0, 0.9))
	curve.add_point(Vector2(0.7, 0.6))
	curve.add_point(Vector2(1.0, 0.15))

	scarf_top = Line2D.new()
	scarf_top.top_level = true
	scarf_top.width = 4.0
	scarf_top.default_color = silhouette_col
	scarf_top.width_curve = curve
	add_child(scarf_top)

	scarf_bottom = Line2D.new()
	scarf_bottom.top_level = true
	scarf_bottom.width = 3.2
	scarf_bottom.default_color = silhouette_col
	scarf_bottom.width_curve = curve
	add_child(scarf_bottom)

	for i in range(scarf_len):
		pts_top.append(global_position)
		pts_bottom.append(global_position)

	slash_visual = Polygon2D.new()
	slash_visual.color = Color(0.95, 0.98, 1.0, 0.9)
	slash_visual.polygon = PackedVector2Array([
		Vector2(4, -24), Vector2(28, -18), Vector2(46, -4),
		Vector2(48, 8), Vector2(30, 20), Vector2(8, 22),
		Vector2(26, 12), Vector2(36, 2), Vector2(22, -10)
	])
	slash_visual.visible = false
	add_child(slash_visual)

# --- АНИМАЦИЯ СКЕЛЕТА, РУК, БЛОКА И ОРУЖИЯ ---

func _animate_ninja_pose(delta: float) -> void:
	_update_haku_blink(delta)
	var crouching = Input.is_action_pressed("crouch") and not is_blocking
	
	visuals.scale.x = lerp(visuals.scale.x, float(facing_dir), 18.0 * delta)
	visuals.scale.y = lerp(visuals.scale.y, 1.0, 14.0 * delta)
	
	var body_y_offset: float = 0.0
	var target_tilt: float = (velocity.x / max_speed) * 0.22
	if is_blocking:
		body_y_offset = 2.0
		target_tilt = -0.08 * facing_dir # Упор корпусом назад при защитной стойке
	elif crouching and is_on_floor():
		body_y_offset = 7.0
		target_tilt = 0.28 * facing_dir
	elif is_traumatized:
		body_y_offset = 2.0
		target_tilt = 0.16 * facing_dir

	if abs(flip_angle) > 0.05:
		flip_angle = move_toward(flip_angle, 0.0, 18.0 * delta)
		visuals.rotation = flip_angle * facing_dir
	else:
		visuals.rotation = lerp(visuals.rotation, target_tilt, 12.0 * delta)

	body_poly.position.y = lerp(body_poly.position.y, body_y_offset, 14.0 * delta)
	head_node.position = Vector2(2 + (2 if crouching else 0), -16 + body_y_offset * 0.85)
	scabbard_poly.position = Vector2(-2, -2 + body_y_offset * 0.8)
	scabbard_poly.rotation = -0.15 if crouching else 0.0

	var hip_pos = Vector2(0, 4 + body_y_offset)
	if not is_on_floor():
		leg_front.points = PackedVector2Array([hip_pos, Vector2(9, 2), Vector2(3, 13)])
		leg_back.points = PackedVector2Array([hip_pos, Vector2(-5, 9), Vector2(-10, 19)])
	elif abs(velocity.x) > 15.0:
		walk_cycle += delta * (11.0 if (crouching or is_blocking) else 17.0)
		var s1 = sin(walk_cycle)
		var s2 = sin(walk_cycle + PI)
		var stride = 8.0 if (crouching or is_blocking) else 12.0
		var lift1 = max(0.0, -cos(walk_cycle)) * 6.0
		var lift2 = max(0.0, -cos(walk_cycle + PI)) * 6.0
		
		var foot1 = Vector2(s1 * stride, 22.0 - lift1)
		var knee1 = (hip_pos + foot1) * 0.5 + Vector2(6.0, -3.0)
		leg_front.points = PackedVector2Array([hip_pos, knee1, foot1])
		
		var foot2 = Vector2(s2 * stride, 22.0 - lift2)
		var knee2 = (hip_pos + foot2) * 0.5 + Vector2(5.0, -3.0)
		leg_back.points = PackedVector2Array([hip_pos, knee2, foot2])
	else:
		if crouching:
			leg_front.points = PackedVector2Array([hip_pos, Vector2(11, 11), Vector2(3, 22)])
			leg_back.points = PackedVector2Array([hip_pos, Vector2(6, 13), Vector2(-4, 22)])
		elif is_blocking:
			# Широкая устойчивая стойка ног при блоке
			leg_front.points = PackedVector2Array([hip_pos, Vector2(9, 13), Vector2(9, 22)])
			leg_back.points = PackedVector2Array([hip_pos, Vector2(-6, 13), Vector2(-9, 22)])
		else:
			leg_front.points = PackedVector2Array([hip_pos, Vector2(6, 13), Vector2(5, 22)])
			leg_back.points = PackedVector2Array([hip_pos, Vector2(-3, 13), Vector2(-6, 22)])

	var shoulder_f = Vector2(2, -8 + body_y_offset)
	var shoulder_b = Vector2(-2, -8 + body_y_offset)
	
	katana_in_hand.visible = false
	kunai_in_hand.visible = false
	scabbard_hilt.visible = true

	if sword_anim_timer > 0.0:
		katana_in_hand.visible = true
		scabbard_hilt.visible = false
		var p = 1.0 - (sword_anim_timer / 0.24)
		var start_ang = -1.7 if not combo_flip else 1.3
		var end_ang = 1.2 if not combo_flip else -1.5
		var swing_ang = lerp(start_ang, end_ang, clamp(p * 1.4, 0.0, 1.0))
		
		var hand_pos = shoulder_f + Vector2(cos(swing_ang), sin(swing_ang)) * 15.0
		var elbow_pos = (shoulder_f + hand_pos) * 0.5 + Vector2(-3, 3)
		arm_front.points = PackedVector2Array([shoulder_f, elbow_pos, hand_pos])
		arm_back.points = PackedVector2Array([shoulder_b, elbow_pos + Vector2(-2, 1), hand_pos + Vector2(-2, 1)])
		
		hand_weapon_node.position = hand_pos
		hand_weapon_node.rotation = swing_ang

	elif is_blocking:
		# ЗАЩИТНЫЙ БЛОК КАТАНОЙ ПЕРЕД ЛИЦОМ
		katana_in_hand.visible = true
		scabbard_hilt.visible = false
		var guard_hand = shoulder_f + Vector2(12, 3)
		arm_front.points = PackedVector2Array([shoulder_f, shoulder_f + Vector2(6, 6), guard_hand])
		arm_back.points = PackedVector2Array([shoulder_b, shoulder_b + Vector2(7, 2), guard_hand + Vector2(-2, -4)])
		hand_weapon_node.position = guard_hand
		hand_weapon_node.rotation = -1.35 # Клинок поднят вертикально перед грудью и головой

	elif throw_anim_timer > 0.0:
		var p = 1.0 - (throw_anim_timer / 0.22)
		if p < 0.35:
			kunai_in_hand.visible = true
			var hand_pos = shoulder_f + Vector2(-5, -3)
			arm_front.points = PackedVector2Array([shoulder_f, shoulder_f + Vector2(-8, 2), hand_pos])
			hand_weapon_node.position = hand_pos
			hand_weapon_node.rotation = 0.0
		else:
			var hand_pos = shoulder_f + Vector2(17, -1)
			arm_front.points = PackedVector2Array([shoulder_f, shoulder_f + Vector2(8, -2), hand_pos])
		arm_back.points = PackedVector2Array([shoulder_b, shoulder_b + Vector2(-7, 3), shoulder_b + Vector2(-13, 6)])

	elif is_grappling or grapple_flying:
		var local_dir = (grapple_hook_pos - global_position).normalized()
		local_dir.x *= facing_dir
		var hand_pos = shoulder_f + local_dir * 15.0
		var elbow_pos = (shoulder_f + hand_pos) * 0.5 + Vector2(0, 3)
		arm_front.points = PackedVector2Array([shoulder_f, elbow_pos, hand_pos])
		arm_back.points = PackedVector2Array([shoulder_b, elbow_pos + Vector2(-3, 2), hand_pos - local_dir * 4.0])

	elif is_hanging:
		arm_front.points = PackedVector2Array([shoulder_f, Vector2(9, -15), Vector2(15, -24)])
		arm_back.points = PackedVector2Array([shoulder_b, Vector2(5, -15), Vector2(12, -24)])

	elif is_wall_sliding:
		arm_front.points = PackedVector2Array([shoulder_f, Vector2(9, -12), Vector2(14, -18)])
		var back_hand = Vector2(-9, 2)
		arm_back.points = PackedVector2Array([shoulder_b, Vector2(-6, -2), back_hand])
		kunai_in_hand.visible = true
		hand_weapon_node.position = back_hand
		hand_weapon_node.rotation = 2.4

	elif not is_on_floor():
		var front_hand = Vector2(-9, -6)
		arm_front.points = PackedVector2Array([shoulder_f, Vector2(-4, -1), front_hand])
		arm_back.points = PackedVector2Array([shoulder_b, Vector2(5, -3), Vector2(10, -7)])
		kunai_in_hand.visible = true
		hand_weapon_node.position = front_hand
		hand_weapon_node.rotation = 2.6

	elif abs(velocity.x) > 15.0:
		var s = sin(walk_cycle)
		var hand_f = shoulder_f + Vector2(-s * 8 + 3, 9 - abs(s) * 2)
		var elbow_f = (shoulder_f + hand_f) * 0.5 + Vector2(-3, 2)
		arm_front.points = PackedVector2Array([shoulder_f, elbow_f, hand_f])
		
		var hand_b = shoulder_b + Vector2(s * 8 + 2, 9 - abs(s) * 2)
		var elbow_b = (shoulder_b + hand_b) * 0.5 + Vector2(-2, 2)
		arm_back.points = PackedVector2Array([shoulder_b, elbow_b, hand_b])
		
		kunai_in_hand.visible = true
		hand_weapon_node.position = hand_f
		hand_weapon_node.rotation = 2.8
	else:
		if crouching:
			arm_front.points = PackedVector2Array([shoulder_f, Vector2(7, 2 + body_y_offset), Vector2(11, 9)])
			var back_hand = Vector2(-6, 2 + body_y_offset)
			arm_back.points = PackedVector2Array([shoulder_b, Vector2(-5, -2 + body_y_offset), back_hand])
			kunai_in_hand.visible = true
			hand_weapon_node.position = back_hand
			hand_weapon_node.rotation = 2.7
		else:
			var hand_f = Vector2(7, 1)
			arm_front.points = PackedVector2Array([shoulder_f, Vector2(1, 0), hand_f])
			arm_back.points = PackedVector2Array([shoulder_b, Vector2(-6, -11), Vector2(2, -13)])

# --- БОЕВКА: КАТАНА, КУНАИ И КРЮК-КОШКА ---

func _perform_attack() -> void:
	attack_cd_timer = attack_cooldown
	sword_anim_timer = 0.24
	combo_flip = !combo_flip
	
	if is_on_floor():
		velocity.x = facing_dir * attack_lunge
	
	visuals.scale = Vector2(1.22 * facing_dir, 0.88)
	
	slash_visual.visible = true
	slash_visual.scale.x = float(facing_dir)
	slash_visual.scale.y = -1.0 if combo_flip else 1.0
	slash_visual.modulate.a = 1.0
	
	sword_hitbox.monitoring = true
	var tween = create_tween()
	tween.tween_property(slash_visual, "modulate:a", 0.0, 0.15)
	tween.tween_callback(func(): 
		slash_visual.visible = false
		sword_hitbox.monitoring = false
	)

func _perform_kunai_throw() -> void:
	kunai_cd_timer = kunai_cooldown
	throw_anim_timer = 0.22
	
	var mouse_pos = get_global_mouse_position()
	if abs(mouse_pos.x - global_position.x) > 8.0:
		facing_dir = 1 if mouse_pos.x > global_position.x else -1
		sword_hitbox.scale.x = facing_dir

	var throw_dir = (mouse_pos - (global_position + Vector2(0, -10))).normalized()
	if throw_dir == Vector2.ZERO:
		throw_dir = Vector2(facing_dir, 0)

	var kunai_node = Node2D.new()
	kunai_node.top_level = true
	kunai_node.global_position = global_position + Vector2(facing_dir * 12, -10)
	kunai_node.rotation = throw_dir.angle()
	
	var blade = Polygon2D.new()
	blade.color = Color(0.88, 0.92, 0.98)
	blade.polygon = PackedVector2Array([
		Vector2(-6, 0), Vector2(-3, -2.5), Vector2(-3, 2.5),
		Vector2(1, -3.5), Vector2(15, 0), Vector2(1, 3.5)
	])
	kunai_node.add_child(blade)
	
	var trail = Line2D.new()
	trail.width = 2.0
	trail.default_color = Color(0.9, 0.95, 1.0, 0.45)
	trail.points = PackedVector2Array([Vector2(-28, 0), Vector2(0, 0)])
	kunai_node.add_child(trail)
	
	add_child(kunai_node)
	active_kunais.append({
		"node": kunai_node,
		"trail": trail,
		"dir": throw_dir,
		"stuck": false,
		"life": 6.0
	})

func _update_projectiles(delta: float) -> void:
	var space = get_world_2d().direct_space_state
	for i in range(active_kunais.size() - 1, -1, -1):
		var k = active_kunais[i]
		k["life"] -= delta
		if k["life"] <= 0:
			if is_instance_valid(k["node"]):
				k["node"].queue_free()
			active_kunais.remove_at(i)
			continue
			
		if not k["stuck"]:
			var cur_pos: Vector2 = k["node"].global_position
			var next_pos: Vector2 = cur_pos + k["dir"] * kunai_speed * delta
			
			var query = PhysicsRayQueryParameters2D.create(cur_pos, next_pos)
			query.exclude = [self.get_rid()]
			query.collide_with_areas = true
			var hit = space.intersect_ray(query)
			if hit:
				if hit.collider.has_method("take_damage"):
					var hit_dir = 1 if k["dir"].x >= 0 else -1
					if hit.collider.has_method("can_be_assassinated") and hit.collider.can_be_assassinated(cur_pos) and hit.collider.get("enemy_type") != 1:
						hit.collider.execute_stealth_kill(hit_dir)
					else:
						hit.collider.take_damage(kunai_damage, hit_dir)
					if is_instance_valid(k["node"]):
						k["node"].queue_free()
					active_kunais.remove_at(i)
					continue
				
				k["node"].global_position = hit.position
				k["stuck"] = true
				k["trail"].visible = false
			else:
				k["node"].global_position = next_pos

func _try_shoot_grapple() -> void:
	var mouse_pos = get_global_mouse_position()
	var origin = global_position + Vector2(0, -10)
	var dir = (mouse_pos - origin).normalized()
	
	if abs(mouse_pos.x - global_position.x) > 5.0:
		facing_dir = 1 if mouse_pos.x > global_position.x else -1

	var space = get_world_2d().direct_space_state
	var query = PhysicsRayQueryParameters2D.create(origin, origin + dir * grapple_max_dist)
	query.exclude = [self.get_rid()]
	var hit = space.intersect_ray(query)
	
	if hit:
		grapple_target = hit.position
	else:
		grapple_target = origin + dir * (grapple_max_dist * 0.65)
		
	grapple_hook_pos = origin
	grapple_flying = true
	is_grappling = false
	is_hanging = false
	rope_line.visible = true
	hook_claw.visible = true
	hook_claw.rotation = dir.angle()
	set_meta("grapple_valid", not hit.is_empty())

func _process_grapple(delta: float) -> void:
	var hand_global = arm_front.to_global(arm_front.points[2]) if arm_front.points.size() > 2 else global_position + Vector2(0, -10)
	
	if grapple_flying:
		grapple_hook_pos = grapple_hook_pos.move_toward(grapple_target, 1600.0 * delta)
		if grapple_hook_pos.distance_to(grapple_target) < 8.0:
			if get_meta("grapple_valid", false):
				grapple_flying = false
				is_grappling = true
				jumps_left = max_jumps
			else:
				_cancel_grapple()
	elif is_grappling:
		var pull_dir = (grapple_target - global_position).normalized()
		velocity = pull_dir * grapple_pull_speed
		if global_position.distance_to(grapple_target) < 28.0 or Input.is_action_just_pressed("jump"):
			velocity.y = min(velocity.y, jump_velocity * 0.85)
			_cancel_grapple()

	rope_line.points = PackedVector2Array([hand_global, grapple_hook_pos])
	hook_claw.global_position = grapple_hook_pos

func _cancel_grapple() -> void:
	is_grappling = false
	grapple_flying = false
	rope_line.visible = false
	hook_claw.visible = false

func _perform_jump() -> void:
	velocity.y = jump_velocity
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	jumps_left = max_jumps - 1
	visuals.scale = Vector2(0.8 * facing_dir, 1.25)

func _perform_double_jump() -> void:
	velocity.y = double_jump_velocity
	jump_buffer_timer = 0.0
	jumps_left -= 1
	flip_angle = -TAU
	visuals.scale = Vector2(0.85 * facing_dir, 1.2)

func _perform_wall_jump() -> void:
	facing_dir = -facing_dir
	sword_hitbox.scale.x = facing_dir
	velocity.x = wall_jump_force.x * facing_dir
	velocity.y = wall_jump_force.y
	jump_buffer_timer = 0.0
	jumps_left = max_jumps - 1
	is_wall_sliding = false
	visuals.scale = Vector2(0.8 * facing_dir, 1.25)

func _update_dual_scarf(delta: float) -> void:
	if not scarf_top: return
	var anchor = head_node.global_position + Vector2(-4 * facing_dir, -2)
	pts_top[0] = anchor
	pts_bottom[0] = anchor + Vector2(0, 2.5)
	
	var t = Time.get_ticks_msec() * 0.01
	var wave1 = sin(t) * 20.0
	var wave2 = cos(t * 1.3 + 1.2) * 24.0
	
	for i in range(1, scarf_len):
		var p1 = pts_top[i - 1]
		var c1 = pts_top[i] + Vector2(-facing_dir * 42.0, wave1 - 8.0 - velocity.y * 0.06) * delta
		if (c1 - p1).length() > 3.6:
			c1 = p1 + (c1 - p1).normalized() * 3.6
		pts_top[i] = c1
		
		var p2 = pts_bottom[i - 1]
		var c2 = pts_bottom[i] + Vector2(-facing_dir * 34.0, wave2 + 6.0 - velocity.y * 0.06) * delta
		if (c2 - p2).length() > 3.0:
			c2 = p2 + (c2 - p2).normalized() * 3.0
		pts_bottom[i] = c2
		
	scarf_top.points = PackedVector2Array(pts_top)
	scarf_bottom.points = PackedVector2Array(pts_bottom)

func _update_eye(delta: float) -> void:
	if not eye_visual: return
	if is_blinking:
		blink_duration_timer -= delta
		if blink_duration_timer <= 0.0:
			is_blinking = false
			if double_blink_pending:
				double_blink_pending = false
				blink_timer = 0.12
			else:
				blink_timer = randf_range(2.0, 5.5)
	else:
		blink_timer -= delta
		if blink_timer <= 0.0:
			is_blinking = true
			blink_duration_timer = 0.14 if is_traumatized else 0.075
			if randf() < 0.25 and not double_blink_pending:
				double_blink_pending = true

	var target_eye_y: float = 1.0
	var target_eye_x: float = 1.0
	var target_eye_rot: float = 0.0

	if is_blinking:
		target_eye_y = 0.02
	elif is_dashing or sword_anim_timer > 0 or throw_anim_timer > 0 or is_blocking:
		target_eye_y = 0.28
		target_eye_x = 1.25
		target_eye_rot = 0.18
	elif Input.is_action_pressed("crouch") or is_hanging or is_wall_sliding:
		target_eye_y = 0.48
		target_eye_rot = 0.08
	elif is_traumatized:
		target_eye_y = 0.55
		target_eye_rot = -0.12
	elif abs(velocity.x) > 120.0:
		target_eye_y = 0.82

	var eye_speed: float = 35.0 if is_blinking else 14.0
	eye_visual.scale.y = lerp(eye_visual.scale.y, target_eye_y, eye_speed * delta)
	eye_visual.scale.x = lerp(eye_visual.scale.x, target_eye_x, 14.0 * delta)
	eye_visual.rotation = lerp(eye_visual.rotation, target_eye_rot, 14.0 * delta)

func _update_timers(delta: float) -> void:
	coyote_timer -= delta
	jump_buffer_timer -= delta
	dash_cd_timer -= delta
	attack_cd_timer -= delta
	kunai_cd_timer -= delta
	sword_anim_timer -= delta
	throw_anim_timer -= delta
	invuln_timer -= delta
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_max

func _start_dash() -> void:
	is_dashing = true
	dash_timer = dash_duration
	dash_cd_timer = dash_cooldown
	velocity.y = 0.0
	velocity.x = facing_dir * dash_speed
	visuals.scale = Vector2(1.4 * facing_dir, 0.68)

func _process_dash(delta: float) -> void:
	dash_timer -= delta
	if dash_timer <= 0:
		is_dashing = false
		velocity.x *= 0.45

func _check_ledge_grab() -> void:
	if velocity.y > 0 and ray_wall.is_colliding() and not ray_top.is_colliding():
		var col = ray_wall.get_collider()
		# Ниндзя цепляется руками ТОЛЬКО за стены/крыши, но не за врагов!
		if col and not col.is_in_group("enemies"):
			is_hanging = true
			velocity = Vector2.ZERO

func _on_landed() -> void:
	visuals.scale = Vector2(1.22 * facing_dir, 0.75)

func _on_sword_hit(body: Node2D) -> void:
	if body == self:
		return
		
	# Проверяем, доступно ли скрытное добивание (враг не поднял тревогу, а мы со спины или сверху)
	if body.has_method("can_be_assassinated") and body.can_be_assassinated(global_position):
		_perform_stealth_execution(body)
		return
		
	if body.has_method("take_damage"):
		body.take_damage(sword_damage, facing_dir)

func _perform_stealth_execution(target: Node2D) -> void:
	# 1. Рывок сквозь жертву за её спину (классический прием самурайского кино)
	var exec_dir = facing_dir
	global_position.x = target.global_position.x + exec_dir * 26.0
	velocity = Vector2(exec_dir * 90.0, 0.0)
	
	# 2. Горизонтальная бело-багровая линия разреза через весь силуэт врага
	var cut_line = Line2D.new()
	cut_line.top_level = true
	cut_line.width = 3.5
	cut_line.default_color = Color(1.0, 0.95, 0.95, 1.0)
	var center = target.global_position + Vector2(0, -12)
	cut_line.points = PackedVector2Array([
		center + Vector2(-48, -10 * exec_dir),
		center + Vector2(48, 10 * exec_dir)
	])
	add_child(cut_line)
	
	var tw = create_tween()
	tw.tween_property(cut_line, "width", 0.0, 0.22)
	tw.parallel().tween_property(cut_line, "default_color", Color(0.85, 0.05, 0.1, 0.0), 0.22)
	tw.tween_callback(cut_line.queue_free)
	
	# 3. Убиваем цель мгновенно
	target.execute_stealth_kill(exec_dir)
	
	# 4. Короткий кинематографический стоп-кадр (Hitstop на 65 миллисекунд для ощущения тяжести клинка)
	Engine.time_scale = 0.08
	await get_tree().create_timer(0.065 * 0.08).timeout
	Engine.time_scale = 1.0
func enter_hide_spot() -> void:
	in_hide_spot_count += 1

func exit_hide_spot() -> void:
	in_hide_spot_count = max(0, in_hide_spot_count - 1)
func _trigger_ultimate() -> void:
	is_ulting = true
	ult_charge = 0.0
	velocity.x = facing_dir * 680.0
	velocity.y = -60.0
	
	# Вспышка и серия рассекающих ударов по всем врагам на пути
	var tw = create_tween()
	tw.tween_property(visuals, "modulate", Color(0.5, 0.85, 1.8), 0.08)
	tw.tween_property(visuals, "modulate", Color.WHITE, 0.25)

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and global_position.distance_to(enemy.global_position) < 190.0:
			if enemy.has_method("take_damage"):
				enemy.take_damage(6, facing_dir)

	await get_tree().create_timer(0.28).timeout
	is_ulting = false

func _update_haku_blink(delta: float) -> void:
	if not haku_eyelids:
		return
	haku_blink_timer -= delta
	if haku_blink_timer <= 0.0:
		haku_blink_timer = 0.3 if randf() < 0.2 else randf_range(2.5, 5.2)
		var tw = create_tween()
		tw.tween_property(haku_eyelids, "scale:y", 1.0, 0.05)
		tw.tween_property(haku_eyelids, "scale:y", 0.0, 0.07)
