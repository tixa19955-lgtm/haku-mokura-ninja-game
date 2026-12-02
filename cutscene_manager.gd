extends Node

signal cutscene_started
signal cutscene_ended

var is_playing: bool = false
var dialogue_queue: Array[Dictionary] = []
var current_index: int = 0

var canvas: CanvasLayer
var top_bar: ColorRect
var bot_bar: ColorRect
var bubble_panel: PanelContainer
var bubble_label: Label
var speaker_label: Label
var hint_label: Label
var voice_player: AudioStreamPlayer

var current_target: Node2D = null

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	canvas = CanvasLayer.new()
	canvas.layer = 50
	add_child(canvas)

	# 1. Выезжающие чёрные кино-полосы (Letterbox)
	top_bar = ColorRect.new()
	top_bar.color = Color(0.01, 0.01, 0.02, 1.0)
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.position.y = -70
	top_bar.custom_minimum_size.y = 65
	canvas.add_child(top_bar)

	bot_bar = ColorRect.new()
	bot_bar.color = Color(0.01, 0.01, 0.02, 1.0)
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.custom_minimum_size.y = 65
	bot_bar.offset_top = 0
	bot_bar.offset_bottom = 65
	canvas.add_child(bot_bar)

	# 2. Облачко диалога над персонажем
	bubble_panel = PanelContainer.new()
	bubble_panel.visible = false
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.92)
	style.border_color = Color(0.85, 0.88, 0.92, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	bubble_panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(bubble_panel)

	var vbox = VBoxContainer.new()
	bubble_panel.add_child(vbox)

	speaker_label = Label.new()
	speaker_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	speaker_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(speaker_label)

	bubble_label = Label.new()
	bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble_label.custom_minimum_size.x = 260
	bubble_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	bubble_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(bubble_label)

	hint_label = Label.new()
	hint_label.text = "[E] Далее"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.add_theme_color_override("font_color", Color(0.6, 0.65, 0.7))
	hint_label.add_theme_font_size_override("font_size", 11)
	vbox.add_child(hint_label)

	# 3. Плеер для озвучки
	voice_player = AudioStreamPlayer.new()
	add_child(voice_player)

func start_dialogue(lines: Array[Dictionary]) -> void:
	if is_playing or lines.is_empty():
		return
	is_playing = true
	dialogue_queue = lines
	current_index = 0
	emit_signal("cutscene_started")

	var tw = create_tween()
	tw.set_parallel(true)
	tw.tween_property(top_bar, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(bot_bar, "offset_top", -65.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(bot_bar, "offset_bottom", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	_show_line(current_index)

func _show_line(idx: int) -> void:
	var line = dialogue_queue[idx]
	speaker_label.text = line.get("speaker", "")
	bubble_label.text = line.get("text", "")
	current_target = line.get("target", null)
	bubble_panel.visible = true

	var stream = line.get("audio", null)
	if stream is AudioStream:
		voice_player.stream = stream
		voice_player.play()
	else:
		voice_player.stop()

func _process(_delta: float) -> void:
	if not is_playing:
		return

	if current_target and is_instance_valid(current_target):
		var screen_pos = current_target.get_global_transform_with_canvas().origin
		bubble_panel.position = screen_pos + Vector2(-bubble_panel.size.x * 0.5, -bubble_panel.size.y - 48.0)
		bubble_panel.position.x = clamp(bubble_panel.position.x, 20.0, get_viewport().get_visible_rect().size.x - bubble_panel.size.x - 20.0)
		bubble_panel.position.y = max(72.0, bubble_panel.position.y)

	var e_pressed = (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E)
	if e_pressed:
		if not has_meta("e_lock"):
			set_meta("e_lock", true)
			_next_line()
			await get_tree().create_timer(0.22).timeout
			remove_meta("e_lock")

func _next_line() -> void:
	current_index += 1
	if current_index < dialogue_queue.size():
		_show_line(current_index)
	else:
		_end_cutscene()

func _end_cutscene() -> void:
	is_playing = false
	bubble_panel.visible = false
	voice_player.stop()

	var tw = create_tween()
	tw.set_parallel(true)
	tw.tween_property(top_bar, "position:y", -70.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(bot_bar, "offset_top", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(bot_bar, "offset_bottom", 65.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	emit_signal("cutscene_ended")
