extends CanvasLayer

signal resume_requested

const MARGIN: int = 24
var _resume_button: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	visible = false

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.65)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440.0, 0.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", MARGIN)
	margin.add_theme_constant_override("margin_right", MARGIN)
	margin.add_theme_constant_override("margin_top", MARGIN)
	margin.add_theme_constant_override("margin_bottom", MARGIN)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title)

	var hint := Label.new()
	hint.text = "Esc resumes. Settings save on resume."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(0.8, 0.8, 0.8)
	vbox.add_child(hint)

	_add_slider(vbox, "Mouse Sensitivity", 0.1, 3.0, 0.05, Global.mouse_sensitivity, "%.2f", Global.set_mouse_sensitivity)
	_add_slider(vbox, "Field of View", 60.0, 110.0, 1.0, Global.base_fov, "%.0f", Global.set_base_fov)
	_add_slider(vbox, "Master Volume", 0.0, 100.0, 1.0, Global.master_volume * 100.0, "%.0f%%", func(value: float) -> void: Global.set_master_volume(value / 100.0))
	_add_slider(vbox, "Camera Shake", 0.0, 150.0, 5.0, Global.camera_shake_scale * 100.0, "%.0f%%", func(value: float) -> void: Global.set_camera_shake_scale(value / 100.0))

	_resume_button = Button.new()
	_resume_button.text = "RESUME"
	_resume_button.custom_minimum_size = Vector2(0.0, 44.0)
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	vbox.add_child(_resume_button)


func _add_slider(parent: VBoxContainer, title: String, min_value: float, max_value: float, step: float, value: float, display_format: String, setter: Callable) -> void:
	var label := Label.new()
	label.text = "%s: %s" % [title, display_format % value]
	parent.add_child(label)

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(0.0, 28.0)
	parent.add_child(slider)
	slider.value_changed.connect(func(new_value: float) -> void:
		label.text = "%s: %s" % [title, display_format % new_value]
		setter.call(new_value)
	)


func show_menu() -> void:
	visible = true
	if _resume_button:
		_resume_button.grab_focus()


func hide_menu() -> void:
	visible = false
