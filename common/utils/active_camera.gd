extends Node3D

@export var shake_intensity: float = 0.02
@export var shake_duration: float = 0.1
@export var hurt_shake_intensity: float = 0.055
@export var hurt_shake_duration: float = 0.22

const SPRINT_FOV_BONUS: float = 10.0
const FOV_SMOOTH_SPEED: float = 10.0
const MIN_AIM_FOV: float = 30.0

var target_fov: float = 75.0
var is_sprinting: bool = false
var is_aiming: bool = false
var weapon_aim_fov: float = 60.0
var shake_time_left: float = 0.0
var hurt_shake_time_left: float = 0.0

@onready var camera_holder: Node3D = $CameraHolder
@onready var main_camera: Camera3D = %MainCamera


func _ready() -> void:
	Global.camera_shake.connect(_on_camera_shake)
	Global.active_camera_fov_changed.connect(_on_weapon_aim_fov_changed)
	Global.player_sprinting_changed.connect(_on_player_sprinting_changed)
	Global.aim_mode_changed.connect(_on_aim_mode_changed)
	Global.player_health_changed.connect(_on_player_health_changed)
	Global.settings_changed.connect(_update_target_fov)
	_update_target_fov()
	main_camera.fov = target_fov


func _process(delta: float) -> void:
	var fov_weight := 1.0 - exp(-FOV_SMOOTH_SPEED * delta)
	main_camera.fov = lerpf(main_camera.fov, target_fov, fov_weight)
	_update_shake(delta)


func _on_weapon_aim_fov_changed(fov_angle: float) -> void:
	weapon_aim_fov = fov_angle
	_update_target_fov()


func _on_player_sprinting_changed(sprinting: bool) -> void:
	is_sprinting = sprinting
	_update_target_fov()


func _on_aim_mode_changed(aim_mode: bool) -> void:
	is_aiming = aim_mode
	_update_target_fov()


func _update_target_fov() -> void:
	if is_aiming:
		target_fov = clampf(weapon_aim_fov, MIN_AIM_FOV, Global.base_fov)
	elif is_sprinting:
		target_fov = Global.base_fov + SPRINT_FOV_BONUS
	else:
		target_fov = Global.base_fov


func _on_camera_shake() -> void:
	shake_time_left = shake_duration


func _on_player_health_changed(health_change: float, _current_health: float, _max_health: float, is_enemy_damage: bool) -> void:
	if health_change < 0.0 and is_enemy_damage:
		hurt_shake_time_left = hurt_shake_duration


func _update_shake(delta: float) -> void:
	if shake_time_left <= 0.0 and hurt_shake_time_left <= 0.0:
		main_camera.rotation = Vector3.ZERO
		return
	shake_time_left = maxf(0.0, shake_time_left - delta)
	hurt_shake_time_left = maxf(0.0, hurt_shake_time_left - delta)
	var weight := shake_time_left / maxf(shake_duration, 0.001)
	var hurt_weight := hurt_shake_time_left / maxf(hurt_shake_duration, 0.001)
	var amplitude := (shake_intensity * weight + hurt_shake_intensity * hurt_weight) * Global.camera_shake_scale
	main_camera.rotation = Vector3(
		randf_range(-amplitude, amplitude),
		randf_range(-amplitude, amplitude),
		randf_range(-amplitude, amplitude) * 0.5
	)
