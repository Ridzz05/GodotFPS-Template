extends CharacterBody3D


@export var walk_speed: float = 5.0
@export var sprint_speed: float = 10.0
@export var crouch_speed: float = 2.5
@export var jump_velocity: float = 6.0
@export var sensitivity: float = 0.01

const GRAVITY: float = -20.0
const GROUND_ACCEL: float = 60.0
const AIR_ACCEL: float = 12.0
const AIM_SPEED_MULT: float = 0.6
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12
const PITCH_LIMIT: float = 85.0 * PI / 180.0
const MAX_RECOIL_PITCH_DEG: float = 8.0
const MAX_RECOIL_YAW_DEG: float = 4.0
const RECOIL_RECOVERY_DELAY: float = 0.12
const RECOIL_RECOVERY_SPEED: float = 18.0
const RESPAWN_DELAY: float = 2.5

const BOB_FREQ: float = 2.0
const BOB_AMP: float = 0.08

const STAND_HEIGHT: float = 1.85
const CROUCH_HEIGHT: float = 1.15
const STAND_EYE_HEIGHT: float = 1.7
const CROUCH_EYE_HEIGHT: float = 1.1
const EYE_MOVE_SPEED: float = 5.0

const FOOTSTEP_INTERVAL_WALK: float = 0.5
const FOOTSTEP_INTERVAL_SPRINT: float = 0.3

const MAX_HEALTH: float = 100.0
const HIT_STAGGER: float = 40.0

var speed: float = 0.0
var t_bob: float = 0.0
var bob_weight: float = 0.0
var is_aiming: bool = false
var is_crouching: bool = false
var is_sprinting: bool = false

var was_on_floor: bool = false
var footstep_timer: float = 0.0
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var recoil_applied: Vector2 = Vector2.ZERO
var recoil_recovery_delay: float = 0.0
var respawn_timer: float = 0.0

var current_health: float = MAX_HEALTH
var is_alive: bool = true
var _spawn_transform: Transform3D
var _spawn_pivot_rotation: Vector3
var _spawn_holder_rotation: Vector3

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_holder: Node3D = $CameraPivot/CameraHolder
@onready var camera: Camera3D = %MainCamera
@onready var audio_manager: Node3D = $AudioManager
@onready var weapons_manager: Node3D = $WeaponsManager
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
var _capsule: CapsuleShape3D


static func should_jump(on_floor: bool, coyote: float, buffer: float) -> bool:
	return buffer > 0.0 and (on_floor or coyote > 0.0)

static func clamp_recoil(current: Vector2, kick: Vector2, max_pitch: float, max_yaw: float) -> Vector2:
	var target := current + kick
	target.y = clampf(target.y, 0.0, max_pitch)
	target.x = clampf(target.x, -max_yaw, max_yaw)
	return target

func _ready() -> void:
	Global.player = self
	Global.aim_mode_changed.connect(_on_aim_mode_changed)
	Global.weapon_recoil.connect(_on_weapon_recoil)
	_capsule = collision_shape.shape.duplicate() as CapsuleShape3D
	collision_shape.shape = _capsule
	_spawn_transform = global_transform
	_spawn_pivot_rotation = camera_pivot.rotation
	_spawn_holder_rotation = camera_holder.rotation


func _unhandled_input(event: InputEvent) -> void:
	if not is_alive:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var look_sensitivity: float = sensitivity * Global.mouse_sensitivity
		camera_pivot.rotate_y(-event.screen_relative.x * look_sensitivity)
		camera_holder.rotate_x(-event.screen_relative.y * look_sensitivity)
		camera_holder.rotation.x = clampf(camera_holder.rotation.x, -PITCH_LIMIT, PITCH_LIMIT)


func _physics_process(delta: float) -> void:
	if not is_alive:
		if not is_on_floor():
			velocity.y += GRAVITY * delta
		_move_horizontal(Vector3.ZERO, GROUND_ACCEL, delta)
		move_and_slide()
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			_respawn()
		return

	_update_recoil(delta)

	if is_on_floor():
		coyote_timer = COYOTE_TIME
	else:
		velocity.y += GRAVITY * delta
		coyote_timer = maxf(0.0, coyote_timer - delta)

	if is_on_floor() and not was_on_floor and audio_manager:
		audio_manager.play_footstep(true)
	was_on_floor = is_on_floor()

	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	if should_jump(is_on_floor(), coyote_timer, jump_buffer_timer):
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0

	_update_crouch(delta)

	var input_dir := Input.get_vector("left", "right", "forward", "backward")
	var direction := (camera_pivot.transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var wants_sprint := Input.is_action_pressed("sprint") and input_dir.y < -0.1 and not is_aiming and not is_crouching
	_set_sprinting(wants_sprint)

	if is_crouching:
		speed = crouch_speed
	elif is_sprinting:
		speed = sprint_speed
	elif is_aiming:
		speed = walk_speed * AIM_SPEED_MULT
	else:
		speed = walk_speed

	if is_on_floor():
		_move_horizontal(direction * speed, GROUND_ACCEL, delta)
	elif direction != Vector3.ZERO:
		_move_horizontal(direction * speed, AIR_ACCEL, delta)

	var moving_on_floor := is_on_floor() and Vector2(velocity.x, velocity.z).length() > 0.5
	t_bob += velocity.length() * float(moving_on_floor) * delta
	var bob_target := 1.0 if moving_on_floor and not is_aiming else 0.0
	bob_weight = move_toward(bob_weight, bob_target, delta * 5.0)
	camera_holder.position = _headbob(t_bob) * bob_weight

	_handle_footsteps(delta)
	Global.player_velocity_changed.emit(velocity)
	move_and_slide()


func _move_horizontal(target: Vector3, accel: float, delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _update_crouch(delta: float) -> void:
	if Input.is_action_pressed("crouch"):
		if not is_crouching:
			_set_crouching(true)
	elif is_crouching and _has_headroom():
		_set_crouching(false)
	var eye_target := CROUCH_EYE_HEIGHT if is_crouching else STAND_EYE_HEIGHT
	camera_pivot.position.y = move_toward(camera_pivot.position.y, eye_target, EYE_MOVE_SPEED * delta)


func _set_crouching(crouching: bool) -> void:
	is_crouching = crouching
	var height := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	_capsule.height = height
	collision_shape.position.y = height * 0.5


func _has_headroom() -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0.0, CROUCH_EYE_HEIGHT + 0.1, 0.0),
		global_position + Vector3(0.0, STAND_HEIGHT, 0.0),
		1
	)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _set_sprinting(sprinting: bool) -> void:
	if sprinting == is_sprinting:
		return
	is_sprinting = sprinting
	Global.player_sprinting_changed.emit(is_sprinting)


func _handle_footsteps(delta: float) -> void:
	if is_on_floor() and Vector2(velocity.x, velocity.z).length() > 0.5:
		footstep_timer -= delta
		if footstep_timer <= 0.0:
			footstep_timer = FOOTSTEP_INTERVAL_SPRINT if is_sprinting else FOOTSTEP_INTERVAL_WALK
			if audio_manager:
				audio_manager.play_footstep(false)
	else:
		footstep_timer = 0.0


func _on_aim_mode_changed(aim_mode: bool) -> void:
	is_aiming = aim_mode and is_alive
	if is_aiming:
		_set_sprinting(false)


func _on_weapon_recoil(kick: Vector2) -> void:
	if not is_alive:
		return
	var target := clamp_recoil(recoil_applied, kick, MAX_RECOIL_PITCH_DEG, MAX_RECOIL_YAW_DEG)
	var applied_kick := target - recoil_applied
	recoil_applied = target
	recoil_recovery_delay = RECOIL_RECOVERY_DELAY
	_apply_look_delta(applied_kick.x, applied_kick.y)

func _update_recoil(delta: float) -> void:
	if recoil_applied == Vector2.ZERO:
		return
	if recoil_recovery_delay > 0.0:
		recoil_recovery_delay = maxf(0.0, recoil_recovery_delay - delta)
		return
	var remaining := recoil_applied.move_toward(Vector2.ZERO, RECOIL_RECOVERY_SPEED * delta)
	var applied_back := recoil_applied - remaining
	recoil_applied = remaining
	_apply_look_delta(-applied_back.x, -applied_back.y)


func _apply_look_delta(yaw_right_deg: float, pitch_up_deg: float) -> void:
	camera_pivot.rotate_y(-deg_to_rad(yaw_right_deg))
	camera_holder.rotation.x = clampf(camera_holder.rotation.x + deg_to_rad(pitch_up_deg), -PITCH_LIMIT, PITCH_LIMIT)


func _headbob(time: float) -> Vector3:
	var pos := Vector3.ZERO
	pos.y = sin(time * BOB_FREQ) * BOB_AMP
	pos.x = cos(time * BOB_FREQ / 2.0) * BOB_AMP
	return pos


func get_damage(damage: float, direction: Vector3, is_enemy_damage: bool = false) -> void:
	if not is_alive:
		return
	var applied := minf(damage, current_health)
	current_health = maxf(0.0, current_health - damage)
	if current_health <= 0.0:
		is_alive = false
		respawn_timer = RESPAWN_DELAY
		recoil_applied = Vector2.ZERO
		recoil_recovery_delay = 0.0
		_set_sprinting(false)
		Global.player_dead.emit()
	else:
		velocity += direction * HIT_STAGGER
	Global.player_health_changed.emit(-applied, current_health, MAX_HEALTH, is_enemy_damage)
	if is_enemy_damage:
		Global.camera_shake.emit()

func _respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	camera_pivot.rotation = _spawn_pivot_rotation
	camera_holder.rotation = _spawn_holder_rotation
	camera_pivot.position.y = STAND_EYE_HEIGHT
	_set_crouching(false)
	is_sprinting = false
	is_aiming = false
	recoil_applied = Vector2.ZERO
	recoil_recovery_delay = 0.0
	respawn_timer = 0.0
	current_health = MAX_HEALTH
	is_alive = true
	Global.aim_mode_changed.emit(false)
	Global.player_health_changed.emit(MAX_HEALTH, MAX_HEALTH, MAX_HEALTH, false)
