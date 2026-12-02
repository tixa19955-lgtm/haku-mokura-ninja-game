extends Node

@export var voice_haku_1: AudioStream
@export var voice_dip_1: AudioStream
@export var voice_haku_2: AudioStream
@export var voice_dip_2: AudioStream
@export var voice_haku_3: AudioStream

var tutorial_panel: PanelContainer
var tutorial_label: Label
var campfire_node: Node2D
var flame_poly: Polygon2D
var flame_inner: Polygon2D
var fire_glow: Polygon2D
var spark_timer: float = 0.0

var boar_warning_triggered: bool = false
var boar_combat_active: bool = false
var final_boar_pack_triggered: bool = false
var stealth_stumble_timer: float = 0.0
func _ready() -> void:
	_setup_tutorial_hud()
	
	# Ждём один кадр, чтобы TestLevel закончил сборку узлов, и только потом создаём костёр
	await get_tree().process_frame
	_spawn_campfire()
	await get_tree().process_frame
	_play_intro_campfire_scene()

func _setup_tutorial_hud() -> void:
	var canvas = CanvasLayer.new()
	canvas.layer = 40
	add_child(canvas)

	tutorial_panel = PanelContainer.new()
	tutorial_panel.visible = false
	tutorial_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tutorial_panel.position = Vector2(-340, 24)
	tutorial_panel.custom_minimum_size.x = 680

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.07, 0.85)
	style.border_color = Color(0.85, 0.78, 0.55, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	tutorial_panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(tutorial_panel)

	tutorial_label = Label.new()
	tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.84))
	tutorial_label.add_theme_font_size_override("font_size", 14)
	tutorial_panel.add_child(tutorial_label)

func show_tutorial_hint(text: String, duration: float = 10.0) -> void:
	tutorial_label.text = text
	tutorial_panel.modulate.a = 0.0
	tutorial_panel.visible = true
	var tw = create_tween()
	tw.tween_property(tutorial_panel, "modulate:a", 1.0, 0.35)
	tw.tween_interval(duration)
	tw.tween_property(tutorial_panel, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func(): tutorial_label.visible = false)

# --- СОЗДАНИЕ ЖИВОГО КОСТРА НА ЗЕМЛЕ МЕЖДУ ГЕРОЯМИ ---

func _spawn_campfire() -> void:
	var player = get_parent().get_node_or_null("Player")
	var diplomat = get_parent().get_node_or_null("Diplomat")
	if not player:
		return

	var fire_pos = player.global_position + Vector2(-38, 14)
	if diplomat:
		diplomat.global_position = player.global_position + Vector2(-78, 0)
		fire_pos = (player.global_position + diplomat.global_position) * 0.5 + Vector2(0, 14)

	# Определяем точную поверхность земли лучом вниз, чтобы костёр не утонул в платформе
	var space = player.get_world_2d().direct_space_state
	var q = PhysicsRayQueryParameters2D.create(fire_pos + Vector2(0, -40), fire_pos + Vector2(0, 60))
	q.collision_mask = 1
	var hit = space.intersect_ray(q)
	if hit:
		fire_pos.y = hit.position.y - 2.0

	campfire_node = Node2D.new()
	campfire_node.global_position = fire_pos
	campfire_node.z_index = 5
	get_parent().add_child(campfire_node)

	# 1. Тёплое световое пятно от огня
	fire_glow = Polygon2D.new()
	fire_glow.color = Color(1.0, 0.6, 0.2, 0.18)
	var pts: Array[Vector2] = []
	for i in range(24):
		var a = (float(i) / 24.0) * TAU
		pts.append(Vector2(cos(a) * 55.0, sin(a) * 35.0 - 8.0))
	fire_glow.polygon = PackedVector2Array(pts)
	campfire_node.add_child(fire_glow)

	# 2. Камушки вокруг кострища
	for sx in [-12, -5, 4, 12]:
		var stone = Polygon2D.new()
		stone.color = Color(0.14, 0.15, 0.18)
		stone.position = Vector2(sx, 2)
		stone.polygon = PackedVector2Array([Vector2(-4, 2), Vector2(-2, -2), Vector2(3, -2), Vector2(4, 2)])
		campfire_node.add_child(stone)

	# 3. Сложенные поленья
	var log1 = Line2D.new()
	log1.width = 4.5
	log1.default_color = Color(0.18, 0.10, 0.06)
	log1.points = PackedVector2Array([Vector2(-11, 2), Vector2(10, -4)])
	campfire_node.add_child(log1)

	var log2 = Line2D.new()
	log2.width = 4.5
	log2.default_color = Color(0.13, 0.07, 0.04)
	log2.points = PackedVector2Array([Vector2(-9, -4), Vector2(11, 2)])
	campfire_node.add_child(log2)

	# 4. Живые языки пламени
	flame_poly = Polygon2D.new()
	flame_poly.color = Color(0.98, 0.45, 0.12, 0.92)
	flame_poly.polygon = PackedVector2Array([Vector2(-7, 0), Vector2(-3, -15), Vector2(0, -20), Vector2(4, -13), Vector2(7, 0)])
	campfire_node.add_child(flame_poly)

	flame_inner = Polygon2D.new()
	flame_inner.color = Color(1.0, 0.90, 0.48, 0.96)
	flame_inner.polygon = PackedVector2Array([Vector2(-4, 0), Vector2(0, -12), Vector2(4, 0)])
	campfire_node.add_child(flame_inner)

func _process(delta: float) -> void:
	if campfire_node and is_instance_valid(campfire_node):
		var t = Time.get_ticks_msec() * 0.015
		flame_poly.scale = Vector2(1.0 + sin(t) * 0.12, 1.0 + cos(t * 1.3) * 0.18)
		flame_inner.scale = Vector2(1.0 - sin(t * 1.2) * 0.1, 1.0 + sin(t * 1.7) * 0.2)
		fire_glow.scale = Vector2(1.0 + sin(t * 0.8) * 0.08, 1.0 + sin(t * 0.8) * 0.08)

		spark_timer -= delta
		if spark_timer <= 0.0:
			spark_timer = randf_range(0.15, 0.35)
			_spawn_campfire_spark()

	_update_boar_triggers()

func _spawn_campfire_spark() -> void:
	var sp = Polygon2D.new()
	sp.top_level = true
	sp.global_position = campfire_node.global_position + Vector2(randf_range(-6, 6), -8)
	sp.color = Color(1.0, 0.78, 0.3, 0.95)
	sp.polygon = PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
	add_child(sp)

	var target = sp.global_position + Vector2(randf_range(-16, 22), randf_range(-35, -55))
	var tw = create_tween()
	tw.tween_property(sp, "global_position", target, 0.9)
	tw.parallel().tween_property(sp, "modulate:a", 0.0, 0.9)
	tw.tween_callback(sp.queue_free)

# --- 1. КИНЕМАТОГРАФИЧЕСКАЯ КАТСЦЕНА У КОСТРА ---

func _play_intro_campfire_scene() -> void:
	var cs = get_parent().get_node_or_null("CutsceneManager")
	var player = get_parent().get_node_or_null("Player")
	var diplomat = get_parent().get_node_or_null("Diplomat")
	if not cs or not player:
		return

	cs.is_playing = true
	cs.top_bar.position.y = 0.0
	cs.bot_bar.offset_top = -65.0
	cs.bot_bar.offset_bottom = 0.0

	var p_vis = player.get_node_or_null("Visuals")
	if p_vis:
		p_vis.position.y = 8.0
	if diplomat:
		diplomat.is_crouching = true
		diplomat.facing_dir = 1

	var cam: Camera2D = _find_active_camera(player)
	var orig_zoom = Vector2(1.0, 1.0)
	var orig_offset = Vector2.ZERO
	if cam:
		orig_zoom = cam.zoom
		orig_offset = cam.offset
		cam.zoom = orig_zoom * 2.5
		if campfire_node and is_instance_valid(campfire_node):
			cam.offset = campfire_node.global_position - player.global_position + Vector2(0, -8)

	await get_tree().create_timer(1.2).timeout

	if cam:
		var cam_tw = create_tween()
		cam_tw.set_parallel(true)
		cam_tw.tween_property(cam, "zoom", orig_zoom, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		cam_tw.tween_property(cam, "offset", orig_offset, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await cam_tw.finished

	if p_vis:
		var stand_tw = create_tween()
		stand_tw.tween_property(p_vis, "position:y", 0.0, 0.35)
		await stand_tw.finished

	cs.is_playing = false
	var lines: Array[Dictionary] = [
		{"speaker": "Хаку", "target": player, "text": "Вставай, ещё день пути и мы на месте.", "audio": voice_haku_1},
		{"speaker": "Дипломат", "target": diplomat, "text": "Но я даже не успел позавтракать…", "audio": voice_dip_1},
		{"speaker": "Хаку", "target": player, "text": "Мне плевать, времени было достаточно, мы должны прибыть к господину вовремя.", "audio": voice_haku_2},
		{"speaker": "Дипломат", "target": diplomat, "text": "Заносчивый молокосос, ты ответишь за то, что так со мной…", "audio": voice_dip_2},
		{"speaker": "Хаку", "target": player, "text": "Ещё слово — и я отрежу тебе язык, будешь общаться через записки. Шевелись!", "audio": voice_haku_3},
		{"speaker": "Дипломат", "target": diplomat, "text": "…", "audio": null}
	]

	cs.start_dialogue(lines)
	await cs.cutscene_ended

	if diplomat:
		diplomat.is_crouching = false

	var controls_text = (
		"УПРАВЛЕНИЕ:\n" +
		"[A / D] — Ходьба   •   [Shift] — Бег   •   [Пробел] (x2) — Прыжок / Двойной прыжок   •   [Ctrl] — Присесть / Стелс\n" +
		"[ЛКМ] — Удар катаной   •   [ПКМ] — Бросить кунай   •   [F] — Блок / Парирование   •   [Shift + Рывок] — Рывок\n" +
		"[E] — Взаимодействие (доска / верёвка / диалог)   •   [R / Q] — Ульта"
	)
	show_tutorial_hint(controls_text, 10.0)

func _find_active_camera(player: Node2D) -> Camera2D:
	for child in player.get_children():
		if child is Camera2D:
			return child
	return get_viewport().get_camera_2d()

# --- 2. ТРИГГЕРЫ КАБАНОВ ---

func _update_boar_triggers() -> void:
	var player = get_parent().get_node_or_null("Player")
	var diplomat = get_parent().get_node_or_null("Diplomat")
	if not player:
		return

	var boars = get_tree().get_nodes_in_group("boars")
	var active_boars = 0
	var closest_boar_dist = 99999.0

	for b in boars:
		if is_instance_valid(b) and b.get("current_state") != 3:
			active_boars += 1
			var d = player.global_position.distance_to(b.global_position)
			if d < closest_boar_dist:
				closest_boar_dist = d

	if not boar_warning_triggered and active_boars > 0 and closest_boar_dist < 320.0:
		boar_warning_triggered = true
		_play_boar_warning_scene()

	if boar_warning_triggered:
		if active_boars > 0 and closest_boar_dist < 350.0 and not boar_combat_active:
			boar_combat_active = true
			if diplomat and diplomat.has_method("panic_and_hide"):
				diplomat.panic_and_hide()
		elif (active_boars == 0 or closest_boar_dist > 450.0) and boar_combat_active:
			boar_combat_active = false
			if diplomat and diplomat.has_method("calm_down_and_follow"):
				diplomat.calm_down_and_follow()
	# --- ФИНАЛЬНАЯ СТАЯ ИЗ 3 ВЕПРЕЙ (СТЕЛС ИЛИ ОТКРЫТЫЙ БОЙ + УЛЬТА) ---
	var kings_nearby: Array[Node2D] = []
	for b in boars:
		if is_instance_valid(b) and b.get("is_boar_king") == true and b.get("current_state") != 3:
			if player.global_position.distance_to(b.global_position) < 340.0:
				kings_nearby.append(b)

	if kings_nearby.size() >= 2 and not final_boar_pack_triggered:
		var is_stealthed = player.get("is_hidden") == true or Input.is_action_pressed("crouch")
		# 1. Игрок пошёл в открытую атаку (не прячется)
		if not is_stealthed and player.get("sword_anim_timer") > 0.0:
			final_boar_pack_triggered = true
			_trigger_reckless_attack_dialogue(player, diplomat)
		# 2. Игрок крадётся мимо вепрей — через 2.2 сек дипломат неуклюже вываливается из кустов!
		elif is_stealthed:
			stealth_stumble_timer += get_process_delta_time()
			if stealth_stumble_timer >= 2.2:
				final_boar_pack_triggered = true
				_trigger_diplomat_stumble_scene(player, diplomat)

func _trigger_reckless_attack_dialogue(_player: Node2D, diplomat: Node2D) -> void:
	var cs = get_parent().get_node_or_null("CutsceneManager")
	if diplomat and diplomat.has_method("panic_and_hide"):
		diplomat.panic_and_hide()
	if cs:
		cs.start_dialogue([
			{"speaker": "Дипломат", "target": diplomat, "text": "Самоуверенный мальчишка! Ты подвергаешь меня опасности!"}
		])
		await cs.cutscene_ended
	show_tutorial_hint("Стая вепрей слишком сильна! Используй Ульту: [R] или [Q]", 7.0)

func _trigger_diplomat_stumble_scene(player: Node2D, diplomat: Node2D) -> void:
	var cs = get_parent().get_node_or_null("CutsceneManager")
	if diplomat and diplomat.has_method("stumble_out_of_bushes"):
		diplomat.stumble_out_of_bushes()
	if cs:
		cs.start_dialogue([
			{"speaker": "Дипломат", "target": diplomat, "text": "Ай! Корень... Ой-ёй-ёй!"},
			{"speaker": "Хаку", "target": player, "text": "Неуклюжий недотёпа!"}
		])
		await cs.cutscene_ended
	show_tutorial_hint("Спаси дипломата! Примени Ульту, чтобы раскидать вепрей: [R] или [Q]", 8.0)

func _play_boar_warning_scene() -> void:
	var cs = get_parent().get_node_or_null("CutsceneManager")
	var player = get_parent().get_node_or_null("Player")
	var diplomat = get_parent().get_node_or_null("Diplomat")
	if not cs or not player:
		return

	var lines: Array[Dictionary] = [
		{"speaker": "Хаку", "target": player, "text": "Стой! Дальше водятся кабаны, осторожнее."},
		{"speaker": "Дипломат", "target": diplomat, "text": "К-к-кабаны??? Но я боюсь кабанов!"},
		{"speaker": "Хаку", "target": player, "text": "Тогда не отставай и не лезь под руку."},
		{"speaker": "Дипломат", "target": diplomat, "text": "Расчисти дорогу от этих тварей!"}
	]

	cs.start_dialogue(lines)
	await cs.cutscene_ended

	if diplomat and diplomat.has_method("panic_and_hide"):
		diplomat.panic_and_hide()

	show_tutorial_hint("Атака катаной: [ЛКМ]   •   Бросок куная: [ПКМ]   •   Скрытная казнь со спины: [ЛКМ]   •   Ульта: [R / Q]", 7.0)
