extends Node

const PauseMenuScript := preload("res://common/hud/pause_menu.gd")

var aim_mode: bool = false
var pause_menu

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pause_menu = PauseMenuScript.new()
	add_child(pause_menu)
	pause_menu.resume_requested.connect(func() -> void: _set_paused(false))
	Global.player_dead.connect(_on_player_dead)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("aim_mode"):
		if _can_aim():
			_set_aim(true)
	elif event.is_action_released("aim_mode"):
		_set_aim(false)


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("exit"):
		_set_paused(not get_tree().paused)
		return
	if get_tree().paused:
		return

	if not Global.in_vehicle:
		if Input.is_action_just_pressed("fire"):
			Global.fire_input.emit()
		if Input.is_action_just_pressed("reload"):
			Global.reload_input.emit()
		if Input.is_action_just_pressed("weapon_change_next"):
			Global.weapon_switch_next.emit()
		if Input.is_action_just_pressed("weapon_change_prev"):
			Global.weapon_switch_prev.emit()
		for i in range(5):
			if Input.is_action_just_pressed("weapon_select_%d" % (i + 1)):
				Global.weapon_select_requested.emit(i)

	if Input.is_action_just_pressed("activate"):
		Global.activate_pressed.emit()


func _can_aim() -> bool:
	if Global.in_vehicle:
		return false
	if Global.player and not bool(Global.player.get("is_alive")):
		return false
	return true


func _set_aim(value: bool) -> void:
	if aim_mode == value:
		return
	aim_mode = value
	Global.aim_mode_changed.emit(aim_mode)


func _on_player_dead() -> void:
	_set_aim(false)


func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	if paused:
		_set_aim(false)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		pause_menu.show_menu()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		pause_menu.hide_menu()
		Global.save_settings()
