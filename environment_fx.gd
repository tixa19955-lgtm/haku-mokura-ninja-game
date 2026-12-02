extends Node2D

enum Mood { DAWN_FOREST, NOIR_STORM }
@export var current_mood: Mood = Mood.DAWN_FOREST

var parallax: ParallaxBackground
var fog_particles: GPUParticles2D
var rain_particles: GPUParticles2D

var birds: Array[Dictionary] = []
var animals: Array[Dictionary] = []
var owls: Array[Dictionary] = []
var faun_timer: float = 0.0

func _ready() -> void:
	z_index = -5
	_build_sky()
	_build_forest()
	if current_mood == Mood.NOIR_STORM:
		_setup_fog()
		_setup_rain()
	else:
		_setup_morning_sunbeams()
		_setup_morning_pollen()

# --- НЕБО (РАССВЕТ ИЛИ НОЧЬ) ---

func _build_sky() -> void:
	parallax = ParallaxBackground.new()
	add_child(parallax)

	var sky_layer = ParallaxLayer.new()
	sky_layer.motion_scale = Vector2(0.01, 0.01)
	parallax.add_child(sky_layer)

	var sky = Polygon2D.new()
	sky.polygon = PackedVector2Array([
		Vector2(-4000, -1500), Vector2(4000, -1500),
		Vector2(4000, 1500), Vector2(-4000, 1500)
	])

	if current_mood == Mood.DAWN_FOREST:
		# Утренний рассвет: нежно-лазурный верх и тёплый золотисто-персиковый горизонт
		sky.vertex_colors = PackedColorArray([
			Color(0.32, 0.56, 0.68), Color(0.32, 0.56, 0.68),
			Color(0.92, 0.84, 0.65), Color(0.92, 0.84, 0.65)
		])
		sky_layer.add_child(sky)

		# Мягкое утреннее солнце
		var sun_pos = Vector2(420, 80)
		for r in [160.0, 100.0, 55.0]:
			var halo = Polygon2D.new()
			halo.color = Color(1.0, 0.94, 0.75, 0.14)
			halo.polygon = _circle(sun_pos, r, 36)
			sky_layer.add_child(halo)
	else:
		# Суровый штормовой нуар
		sky.vertex_colors = PackedColorArray([
			Color(0.12, 0.15, 0.18), Color(0.12, 0.15, 0.18),
			Color(0.32, 0.38, 0.42), Color(0.32, 0.38, 0.42)
		])
		sky_layer.add_child(sky)

		var moon_pos = Vector2(360, 95)
		for r in [130.0, 85.0, 52.0]:
			var halo = Polygon2D.new()
			halo.color = Color(0.9, 0.95, 1.0, 0.06)
			halo.polygon = _circle(moon_pos, r, 36)
			sky_layer.add_child(halo)

		var moon = Polygon2D.new()
		moon.color = Color(0.95, 0.98, 1.0, 0.92)
		moon.polygon = _circle(moon_pos, 38.0, 36)
		sky_layer.add_child(moon)

# --- МНОГОСЛОЙНЫЙ ЛЕС ---

func _build_forest() -> void:
	var far_col = Color(0.28, 0.44, 0.40, 0.55) if current_mood == Mood.DAWN_FOREST else Color(0.18, 0.22, 0.26, 0.45)
	var mid_col = Color(0.08, 0.16, 0.12) if current_mood == Mood.DAWN_FOREST else Color(0.02, 0.02, 0.03)

	var far_layer = ParallaxLayer.new()
	far_layer.motion_scale = Vector2(0.12, 0.03)
	parallax.add_child(far_layer)

	var far_trees = Node2D.new()
	far_layer.add_child(far_trees)
	var fx = -3000.0
	while fx < 3000.0:
		_draw_wild_tree(far_trees, Vector2(fx, 360), randf_range(220, 340), far_col, false)
		fx += randf_range(60, 130)

	var mid_layer = ParallaxLayer.new()
	mid_layer.motion_scale = Vector2(0.3, 0.06)
	parallax.add_child(mid_layer)

	var mid_trees = Node2D.new()
	mid_layer.add_child(mid_trees)
	var mx = -3000.0
	while mx < 3000.0:
		if abs(mx - 380.0) > 100.0:
			var h = randf_range(240, 380)
			_draw_wild_tree(mid_trees, Vector2(mx, 380), h, mid_col, true)
			if current_mood == Mood.NOIR_STORM and randf() < 0.25:
				_spawn_owl(Vector2(mx + randf_range(-15, 15), 380 - h * 0.65))
		mx += randf_range(80, 160)

func _draw_wild_tree(parent: Node2D, base: Vector2, height: float, col: Color, is_solid: bool) -> void:
	var trunk = Line2D.new()
	trunk.width = 7.0 if is_solid else 5.0
	trunk.default_color = col
	trunk.joint_mode = Line2D.LINE_JOINT_ROUND
	var lean = randf_range(-20, 20)
	var mid = base + Vector2(lean * 0.45, -height * 0.5)
	var top = base + Vector2(lean, -height)
	trunk.points = PackedVector2Array([base, mid, top])
	parent.add_child(trunk)

	var branches_count = int(height / 28.0)
	for i in range(3, branches_count):
		var t = float(i) / branches_count
		var b_pos = base.lerp(top, t)
		var span = (1.0 - t) * randf_range(35.0, 75.0)

		var b_l = Line2D.new()
		b_l.width = 3.2 if is_solid else 2.2
		b_l.default_color = col
		b_l.points = PackedVector2Array([b_pos, b_pos + Vector2(-span * 0.55, -2), b_pos + Vector2(-span, randf_range(6, 15))])
		parent.add_child(b_l)

		var b_r = Line2D.new()
		b_r.width = 3.2 if is_solid else 2.2
		b_r.default_color = col
		b_r.points = PackedVector2Array([b_pos, b_pos + Vector2(span * 0.55, -2), b_pos + Vector2(span, randf_range(6, 15))])
		parent.add_child(b_r)

# --- УТРЕННИЕ ЛУЧИ СОЛНЦА И ПЫЛЬЦА ---

func _setup_morning_sunbeams() -> void:
	var rays_layer = ParallaxLayer.new()
	rays_layer.motion_scale = Vector2(0.18, 0.02)
	parallax.add_child(rays_layer)

	for i in range(5):
		var beam = Polygon2D.new()
		beam.color = Color(1.0, 0.95, 0.78, 0.08)
		var bx = -200.0 + i * 320.0
		beam.polygon = PackedVector2Array([
			Vector2(bx, -200), Vector2(bx + 70, -200),
			Vector2(bx - 140, 420), Vector2(bx - 240, 420)
		])
		rays_layer.add_child(beam)

func _setup_morning_pollen() -> void:
	var p = GPUParticles2D.new()
	p.z_index = 6
	p.amount = 35
	p.lifetime = 5.0
	p.position = Vector2(400, 180)
	var mat = ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(800, 200, 1)
	mat.gravity = Vector3(5, -4, 0)
	mat.initial_velocity_min = 8.0
	mat.initial_velocity_max = 18.0
	mat.scale_min = 1.5
	mat.scale_max = 3.0
	mat.color = Color(1.0, 0.96, 0.75, 0.45)
	p.process_material = mat
	add_child(p)

# --- ТУМАН И ДОЖДЬ ДЛЯ ПОЗДНИХ ГЛАВ ---

func _setup_fog() -> void:
	fog_particles = GPUParticles2D.new()
	fog_particles.z_index = 8
	fog_particles.amount = 40
	fog_particles.lifetime = 6.5
	fog_particles.preprocess = 4.0
	fog_particles.position = Vector2(580, 260)

	var size = 128
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center = Vector2(size * 0.5, size * 0.5)
	for x in range(size):
		for y in range(size):
			var a = clamp(1.0 - (center.distance_to(Vector2(x, y)) / (size * 0.5)), 0.0, 1.0)
			img.set_pixel(x, y, Color(0.85, 0.92, 1.0, pow(a, 2.2) * 0.16))
	fog_particles.texture = ImageTexture.create_from_image(img)

	var mat = ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(900.0, 45.0, 1.0)
	mat.direction = Vector3(1.0, 0.0, 0.0)
	mat.initial_velocity_min = 14.0
	mat.initial_velocity_max = 28.0
	mat.scale_min = 2.8
	mat.scale_max = 4.8
	fog_particles.process_material = mat
	add_child(fog_particles)

func _setup_rain() -> void:
	var canvas = CanvasLayer.new()
	add_child(canvas)
	rain_particles = GPUParticles2D.new()
	rain_particles.amount = 220
	rain_particles.lifetime = 1.0
	rain_particles.position = Vector2(640, -40)

	var img = Image.create(2, 22, false, Image.FORMAT_RGBA8)
	for y in range(22):
		var alpha = lerp(0.08, 0.5, float(y) / 22.0)
		img.set_pixel(0, y, Color(0.9, 0.95, 1.0, alpha))
		img.set_pixel(1, y, Color(0.9, 0.95, 1.0, alpha))
	rain_particles.texture = ImageTexture.create_from_image(img)

	var mat = ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(950.0, 10.0, 1.0)
	mat.direction = Vector3(-0.24, 1.0, 0.0)
	mat.initial_velocity_min = 850.0
	mat.initial_velocity_max = 1050.0
	rain_particles.process_material = mat
	canvas.add_child(rain_particles)

# --- ФАУНА (ПТИЧКИ УТРОМ, СОВЫ НОЧЬЮ) ---

func _spawn_owl(pos: Vector2) -> void:
	var owl = Node2D.new()
	owl.global_position = pos
	var body = Polygon2D.new()
	body.color = Color(0.03, 0.03, 0.04)
	body.polygon = PackedVector2Array([Vector2(-4, -7), Vector2(4, -7), Vector2(5, 4), Vector2(0, 7), Vector2(-5, 4)])
	owl.add_child(body)
	var eye_l = Polygon2D.new()
	eye_l.color = Color(1.0, 0.92, 0.55)
	eye_l.polygon = PackedVector2Array([Vector2(-3, -4), Vector2(-1, -4), Vector2(-2, -2)])
	owl.add_child(eye_l)
	var eye_r = Polygon2D.new()
	eye_r.color = Color(1.0, 0.92, 0.55)
	eye_r.polygon = PackedVector2Array([Vector2(1, -4), Vector2(3, -4), Vector2(2, -2)])
	owl.add_child(eye_r)
	add_child(owl)
	owls.append({"node": owl, "eye_l": eye_l, "eye_r": eye_r, "timer": randf_range(1.5, 3.5), "spooked": false})

func _spawn_flying_bird(pos: Vector2, dir_x: float) -> void:
	var line = Line2D.new()
	line.top_level = true
	line.width = 2.0
	line.default_color = Color(0.08, 0.14, 0.10) if current_mood == Mood.DAWN_FOREST else Color(0.03, 0.03, 0.04)
	line.global_position = pos
	add_child(line)
	birds.append({"node": line, "pos": pos, "vel": Vector2(dir_x * randf_range(130, 190), randf_range(-25, -60)), "phase": randf() * TAU, "speed": randf_range(13, 18), "life": 7.0})

func _spawn_critter(pos: Vector2, dir_x: float) -> void:
	var node = Node2D.new()
	node.top_level = true
	node.global_position = pos
	var body = Line2D.new()
	body.width = 4.0
	body.default_color = Color(0.08, 0.12, 0.09)
	body.points = PackedVector2Array([Vector2(-5, 0), Vector2(5, 0)])
	node.add_child(body)
	add_child(node)
	animals.append({"node": node, "dir": dir_x, "speed": randf_range(120, 180), "phase": 0.0, "life": 5.5})

func _process(delta: float) -> void:
	var cam = get_viewport().get_camera_2d()
	var cam_pos = cam.global_position if cam else global_position

	faun_timer -= delta
	if faun_timer <= 0.0:
		faun_timer = randf_range(3.5, 7.0) if current_mood == Mood.DAWN_FOREST else randf_range(5.0, 9.0)
		var dir = 1.0 if randf() < 0.5 else -1.0
		if randf() < 0.7:
			_spawn_flying_bird(Vector2(cam_pos.x - dir * 450.0, cam_pos.y + randf_range(-60, 40)), dir)
		else:
			_spawn_critter(Vector2(cam_pos.x - dir * 420.0, 260.0), dir)

	for i in range(birds.size() - 1, -1, -1):
		var b = birds[i]
		b["life"] -= delta
		if b["life"] <= 0:
			b["node"].queue_free()
			birds.remove_at(i)
			continue
		b["pos"] += b["vel"] * delta
		b["phase"] += b["speed"] * delta
		var flap = sin(b["phase"]) * 6.0
		b["node"].global_position = b["pos"]
		var facing = sign(b["vel"].x)
		b["node"].points = PackedVector2Array([Vector2(-facing * 7.0, -flap), Vector2(0, 0), Vector2(facing * 6.0, flap * 0.3)])

	for i in range(animals.size() - 1, -1, -1):
		var a = animals[i]
		a["life"] -= delta
		if a["life"] <= 0:
			a["node"].queue_free()
			animals.remove_at(i)
			continue
		a["node"].global_position.x += a["dir"] * a["speed"] * delta
		a["phase"] += delta * 18.0
		a["node"].position.y = 260.0 - abs(sin(a["phase"])) * 4.5
		a["node"].scale.x = a["dir"]

func _circle(center: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	for i in range(segments):
		var a = (float(i) / segments) * TAU
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	return PackedVector2Array(pts)
