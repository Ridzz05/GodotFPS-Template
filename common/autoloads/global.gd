extends Node

var debug_mode: bool = false
var player: CharacterBody3D
var enemies_killed: int = 0
var in_vehicle: bool = false

const SETTINGS_PATH: String = "user://settings.cfg"
const MIN_SENSITIVITY: float = 0.1
const MAX_SENSITIVITY: float = 3.0
const MIN_FOV: float = 60.0
const MAX_FOV: float = 110.0
const MAX_SHAKE_SCALE: float = 1.5
var mouse_sensitivity: float = 1.0
var base_fov: float = 75.0
var master_volume: float = 1.0
var camera_shake_scale: float = 1.0

@warning_ignore("unused_signal")
signal weapon_recoil(kick: Vector2)

@warning_ignore("unused_signal")
signal weapon_bloom_changed(bloom: float)

@warning_ignore("unused_signal")
signal hit_confirmed(headshot: bool)

@warning_ignore("unused_signal")
signal settings_changed

@warning_ignore("unused_signal")
signal enemy_killed

@warning_ignore("unused_signal")
signal enemy_count_changed(count: int)


@warning_ignore("unused_signal")
signal aim_mode_changed

@warning_ignore("unused_signal")
signal active_camera_fov_changed

@warning_ignore("unused_signal")
signal fire_input

@warning_ignore("unused_signal")
signal reload_input

@warning_ignore("unused_signal")
signal weapon_switch_next

@warning_ignore("unused_signal")
signal weapon_switch_prev

@warning_ignore("unused_signal")
signal weapon_select_requested(index: int)

@warning_ignore("unused_signal")
signal weapon_selected(index: int, weapon_name: String)

@warning_ignore("unused_signal")
signal bullets_changed

@warning_ignore("unused_signal")
signal camera_shake

@warning_ignore("unused_signal")
signal player_velocity_changed

@warning_ignore("unused_signal")
signal player_health_changed(health_change: float, current_health: float, max_health: float, is_enemy_damage: bool)

@warning_ignore("unused_signal")
signal player_dead

@warning_ignore("unused_signal")
signal player_sprinting_changed

@warning_ignore("unused_signal")
signal activate_pressed


func _ready() -> void:
	enemy_killed.connect(_on_enemy_killed)
	_load_settings()
	_apply_master_volume()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_settings()

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	mouse_sensitivity = clampf(float(config.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), MIN_SENSITIVITY, MAX_SENSITIVITY)
	base_fov = clampf(float(config.get_value("camera", "base_fov", base_fov)), MIN_FOV, MAX_FOV)
	master_volume = clampf(float(config.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
	camera_shake_scale = clampf(float(config.get_value("camera", "shake_scale", camera_shake_scale)), 0.0, MAX_SHAKE_SCALE)

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("camera", "base_fov", base_fov)
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("camera", "shake_scale", camera_shake_scale)
	config.save(SETTINGS_PATH)

func _apply_master_volume() -> void:
	var muted := master_volume <= 0.001
	AudioServer.set_bus_mute(0, muted)
	if not muted:
		AudioServer.set_bus_volume_db(0, linear_to_db(master_volume))

func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, MIN_SENSITIVITY, MAX_SENSITIVITY)
	settings_changed.emit()

func set_base_fov(value: float) -> void:
	base_fov = clampf(value, MIN_FOV, MAX_FOV)
	settings_changed.emit()

func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply_master_volume()
	settings_changed.emit()

func set_camera_shake_scale(value: float) -> void:
	camera_shake_scale = clampf(value, 0.0, MAX_SHAKE_SCALE)
	settings_changed.emit()


func _on_enemy_killed() -> void:
	enemies_killed += 1
	enemy_count_changed.emit(enemies_killed)
