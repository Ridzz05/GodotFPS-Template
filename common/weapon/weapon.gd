extends Node3D

@export_group("weapon settings")
@export var is_melee_weapon: bool = false

#NOTE: projectiles work independetly/ see below for node paths
@export var is_projectile: bool = false
@export var firing_distance: float = 20.0

@export var fps_arms_root:Node3D

@export var animation_player:AnimationPlayer
@export var animation_fire:String = "_fire"
@export var animation_reload:String = "_reload"

@export_group("bullets")
@export var bullet_type: Bullets.AmmoType = Bullets.AmmoType.PISTOL
@export var damage: float = 100.0
@export var cooldown: float = 1.0 #cooldown between shots
enum FireMode { SEMI_AUTO, FULL_AUTO, BURST }
@export var fire_mode: FireMode = FireMode.SEMI_AUTO
@export var burst_count: int = 3
@export var consume:int = 1 #bullet use per firing (shotguns > 1)
@export var reload_required:bool = true
@export var mag_capacity: int = 30
@export var reload_time: float = 1.5

@export_group("gameplay connections")
@export var focused_aim_fov:float = 60.0

@export var focused_aim_angle:float = 0.0
@export var standard_aim_angle:float = 2.0

@export_group("feel")
@export var recoil_kick: Vector2 = Vector2(0.35, 0.45)
@export var recoil_max_pitch: float = 4.0
@export var recoil_reset_time: float = 0.35
@export var spread_increment: float = 0.35
@export var spread_max: float = 4.0
@export var spread_decay: float = 6.0

# Viewmodel feel tuning
const AIM_BLEND_RESPONSE: float = 14.0
const AIM_MOTION_SCALE: float = 0.35
const SWAY_LOOK_LAG_TIME: float = 0.03
const SWAY_LOOK_POSITION_LAG_TIME: float = 0.004
const SWAY_LOOK_MAX_ANGLE: float = 0.035
const SWAY_LOOK_MAX_POSITION: float = 0.01
const SWAY_LOOK_RESPONSE: float = 10.0
const VIEW_BOB_PHASE_RATE: float = 1.8
const VIEW_BOB_REFERENCE_SPEED: float = 5.0
const VIEW_BOB_MAX_SPEED_SCALE: float = 1.5
const VIEW_BOB_POSITION_AMP: float = 0.012
const VIEW_BOB_VERTICAL_AMP: float = 0.008
const VIEW_BOB_ROLL: float = 0.012
const VIEW_BOB_RESPONSE: float = 10.0
const EQUIP_DURATION: float = 0.24
const EQUIP_POSITION_OFFSET: Vector3 = Vector3(0.0, -0.12, 0.05)
const EQUIP_ROTATION_OFFSET: Vector3 = Vector3(-0.26, 0.0, 0.06)
const RELOAD_POSE_RESPONSE: float = 9.0
const RELOAD_POSITION_OFFSET: Vector3 = Vector3(0.0, -0.14, 0.02)
const RELOAD_ROTATION_OFFSET: Vector3 = Vector3(-0.24, 0.07, -0.18)
const VISUAL_RECOIL_DECAY: float = 14.0
const VISUAL_RECOIL_AIM_SCALE: float = 0.55
const VISUAL_RECOIL_POSITION_KICK: Vector3 = Vector3(0.0, 0.004, 0.018)
const VISUAL_RECOIL_ROTATION_KICK: Vector3 = Vector3(0.022, 0.006, 0.008)
const VISUAL_RECOIL_MAX_POSITION: Vector3 = Vector3(0.006, 0.012, 0.04)
const VISUAL_RECOIL_MAX_ROTATION: Vector3 = Vector3(0.04, 0.015, 0.015)

const RECOIL_YAW_PATTERN := [0.6, -0.9, 0.45, -0.75, 0.3]
const MUZZLE_FLASH_CAP: int = 16
const BULLET_DECAL_CAP: int = 64
const FIRE_PITCH_VARIATION: float = 1.05
const FIRE_VOLUME_VARIATION_DB: float = 1.5
const FIRE_VOICE_POOL_SIZE: int = 4
const MUZZLE_VFX_FORWARD_OFFSET: float = 0.12
const KNIFE_IMPACT_STREAM_PATH: String = "res://resources/sfx/weapons/knife_impact.wav"
const RELOAD_CUE_PITCH_MAG_OUT: float = 1.0
const RELOAD_CUE_PITCH_MAG_IN: float = 1.04
const RELOAD_CUE_PITCH_BOLT: float = 0.95
const RELOAD_MAG_IN_PROGRESS: float = 0.30
const RELOAD_BOLT_PROGRESS: float = 0.52

static func recoil_step(index: int, kick: Vector2, max_pitch: float, aimed: bool) -> Vector2:
	var aim_scale := 0.65 if aimed else 1.0
	var pitch := minf(kick.y * (1.0 + index * 0.2), max_pitch) * aim_scale
	var yaw := kick.x * float(RECOIL_YAW_PATTERN[index % RECOIL_YAW_PATTERN.size()]) * aim_scale
	return Vector2(yaw, pitch)

static func next_bloom(current: float, increment: float, maximum: float) -> float:
	return clampf(current + increment, 0.0, maximum)

static func decayed_bloom(current: float, elapsed: float, decay_rate: float) -> float:
	return maxf(0.0, current - decay_rate * maxf(elapsed, 0.0))

static func prune_spawn_group(tree: SceneTree, group: StringName, max_count: int) -> void:
	var nodes := tree.get_nodes_in_group(group)
	while not nodes.is_empty() and nodes.size() >= max_count:
		var node: Node = nodes.pop_front()
		node.remove_from_group(group)
		node.queue_free()

static func smooth_scalar(current: float, target: float, elapsed: float, response: float) -> float:
	if elapsed <= 0.0 or response <= 0.0:
		return current
	return lerpf(current, target, 1.0 - exp(-response * elapsed))

static func smooth_vector(current: Vector3, target: Vector3, elapsed: float, response: float) -> Vector3:
	if elapsed <= 0.0 or response <= 0.0:
		return current
	return current.lerp(target, 1.0 - exp(-response * elapsed))

static func decayed_vector(current: Vector3, elapsed: float, decay_rate: float) -> Vector3:
	return current * exp(-maxf(decay_rate, 0.0) * maxf(elapsed, 0.0))

static func clamp_vector(value: Vector3, limit: Vector3) -> Vector3:
	return Vector3(
		clampf(value.x, -limit.x, limit.x),
		clampf(value.y, -limit.y, limit.y),
		clampf(value.z, -limit.z, limit.z)
	)

static func equip_offset_weight(elapsed: float, duration: float) -> float:
	var remaining := 1.0 - clampf(elapsed / maxf(duration, 0.0001), 0.0, 1.0)
	return remaining * remaining

static func reload_animation_speed(clip_length: float, reload_duration: float) -> float:
	if clip_length <= 0.0 or reload_duration <= 0.0:
		return 1.0
	return clip_length / reload_duration

@export_group("sfx")
@export var firing_sfx: AudioStreamPlayer3D
@export var firing_streams: Array[AudioStream] = []
@export var firing_volume_db: float = 0.0
@export var mag_out_sfx: AudioStreamPlayer3D
@export var mag_in_sfx: AudioStreamPlayer3D
@export var bolt_sfx: AudioStreamPlayer3D
@export var empty_mag_sfx: AudioStreamPlayer3D

@export_group("vfx")
@export var firing_vfx:PackedScene
@export var muzzle_flash_position: Marker3D
@export var bullet_decal:PackedScene

@onready var standard_aim_position: Marker3D = $StandardAimPosition
@onready var focused_aim_position: Marker3D = $FocusedAimPosition

#INFO: PROJECTILES

var is_aimed: bool = false

# Weapon state variables
var can_fire: bool = true
var is_reloading: bool = false
var current_mag: int = 0
var _reload_started_empty: bool = false
var _reload_sfx_elapsed: float = 0.0
var _reload_mag_in_played: bool = false
var _reload_bolt_played: bool = false
var played_empty_sound_this_press: bool = false
var shot_index: int = 0
var last_shot_msec: int = -1
var bloom: float = 0.0
var last_bloom_msec: int = 0
var _burst_shots_remaining: int = 0
var _burst_needs_release: bool = false

# References
var main_camera: Camera3D
var weapon_ray_cast: RayCast3D
var ray_cast_origin: Node3D

@onready var cooldown_timer: Timer = $CooldownTimer
@onready var reload_timer: Timer = $ReloadTimer


# Procedural viewmodel state
var aim_blend: float = 0.0
var _equip_elapsed: float = EQUIP_DURATION
var _reload_pose_weight: float = 0.0
var _visual_recoil_pos: Vector3 = Vector3.ZERO
var _visual_recoil_rot: Vector3 = Vector3.ZERO
var _visual_recoil_sign: float = 1.0
var _sway_look_velocity: Vector3 = Vector3.ZERO
var _bob_phase: float = 0.0
var _bob_weight: float = 0.0
var _last_camera_basis: Basis = Basis.IDENTITY
var _has_last_camera_basis: bool = false
var _skeleton: Skeleton3D
var _initial_bone_positions: PackedVector3Array = PackedVector3Array()
var _initial_bone_rotations: Array[Quaternion] = []
var _initial_bone_scales: PackedVector3Array = PackedVector3Array()
var _firing_pool: Array[AudioStreamPlayer3D] = []
var _firing_pool_index: int = 0
var _melee_impact_sfx: AudioStreamPlayer3D

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	Global.aim_mode_changed.connect(_on_aim_mode_changed)
	$TestCamera.visible = false
	$TestTarget.visible = false

	# Initialize magazine
	current_mag = mag_capacity

	if fps_arms_root != null:
		_skeleton = fps_arms_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_snapshot_skeleton_pose()
	if animation_player != null and not animation_player.animation_finished.is_connected(_on_animation_finished):
		animation_player.animation_finished.connect(_on_animation_finished)
	if not Global.player_dead.is_connected(_on_player_dead):
		Global.player_dead.connect(_on_player_dead)

	_configure_sfx(firing_sfx, 80.0, 4)
	_configure_sfx(mag_out_sfx, 20.0)
	_configure_sfx(mag_in_sfx, 20.0)
	_configure_sfx(bolt_sfx, 20.0)
	_configure_sfx(empty_mag_sfx, 20.0)
	_setup_firing_stream()
	_setup_melee_impact_sfx()

func _configure_sfx(player: AudioStreamPlayer3D, max_dist: float, polyphony: int = 1) -> void:
	if player == null:
		return
	if AudioServer.get_bus_index("SFX") >= 0:
		player.bus = &"SFX"
	player.max_distance = max_dist
	player.max_polyphony = polyphony

func _setup_firing_stream() -> void:
	if firing_sfx == null or firing_streams.is_empty():
		return
	var randomizer := AudioStreamRandomizer.new()
	randomizer.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	randomizer.random_pitch = FIRE_PITCH_VARIATION
	randomizer.random_volume_offset_db = FIRE_VOLUME_VARIATION_DB
	var stream_index := 0
	for stream in firing_streams:
		if stream != null:
			randomizer.add_stream(stream_index, stream)
			stream_index += 1
	if randomizer.streams_count == 0:
		return
	firing_sfx.stream = randomizer
	firing_sfx.volume_db = firing_volume_db
	_firing_pool.clear()
	_firing_pool.append(firing_sfx)
	for i in range(1, FIRE_VOICE_POOL_SIZE):
		var voice := AudioStreamPlayer3D.new()
		voice.name = "FiringVoice%d" % i
		voice.stream = randomizer
		voice.volume_db = firing_volume_db
		voice.bus = &"SFX"
		voice.max_distance = 80.0
		voice.max_polyphony = 4
		var parent := firing_sfx.get_parent()
		if parent != null:
			parent.add_child(voice)
			_firing_pool.append(voice)

func _setup_melee_impact_sfx() -> void:
	if not is_melee_weapon or firing_sfx == null or not ResourceLoader.exists(KNIFE_IMPACT_STREAM_PATH):
		return
	var stream := load(KNIFE_IMPACT_STREAM_PATH) as AudioStream
	if stream == null:
		return
	_melee_impact_sfx = AudioStreamPlayer3D.new()
	_melee_impact_sfx.name = "MeleeImpactSFX"
	_melee_impact_sfx.stream = stream
	_melee_impact_sfx.volume_db = -1.0
	_configure_sfx(_melee_impact_sfx, 20.0)
	var parent := firing_sfx.get_parent()
	if parent != null:
		parent.add_child(_melee_impact_sfx)
	else:
		add_child(_melee_impact_sfx)

func _play_firing_sfx() -> void:
	if _firing_pool.is_empty():
		if firing_sfx != null:
			firing_sfx.play()
		return
	var voice := _firing_pool[_firing_pool_index % _firing_pool.size()]
	_firing_pool_index = (_firing_pool_index + 1) % _firing_pool.size()
	if voice != null:
		voice.play()

func initialize(camera: Camera3D, raycast: RayCast3D, raycast_origin: Node3D) -> void:
	main_camera = camera
	weapon_ray_cast = raycast
	ray_cast_origin = raycast_origin
	_has_last_camera_basis = false

func activate(current_aim_mode: bool = false) -> void:
	visible = true
	can_fire = true
	is_reloading = false
	played_empty_sound_this_press = false
	shot_index = 0
	last_shot_msec = -1
	_burst_shots_remaining = 0
	_burst_needs_release = false
	_reset_reload_cue_state(true)
	
	_reset_viewmodel_state()
	_clear_animation_state()
	
	# Update raycast distance for this weapon
	if weapon_ray_cast:
		weapon_ray_cast.target_position = Vector3(0, 0, -firing_distance)
	
	# Snap to the correct aim position for this weapon
	is_aimed = current_aim_mode
	aim_blend = 1.0 if is_aimed else 0.0
	_equip_elapsed = 0.0
	_has_last_camera_basis = false
	if main_camera != null:
		_last_camera_basis = main_camera.global_transform.basis.orthonormalized()
		_has_last_camera_basis = true
	_apply_viewmodel_transform()
	
	# Emit FOV only if weapon is activated while aiming
	if is_aimed:
		Global.active_camera_fov_changed.emit(focused_aim_fov)

func deactivate() -> void:
	visible = false
	_reset_reload_cue_state(true)
	_clear_animation_state()
	_reset_viewmodel_state()
	_has_last_camera_basis = false
	aim_blend = 0.0
	_burst_shots_remaining = 0
	_burst_needs_release = false

func uses_held_fire() -> bool:
	return fire_mode != FireMode.SEMI_AUTO

func is_burst_in_progress() -> bool:
	return fire_mode == FireMode.BURST and _burst_shots_remaining > 0

func notify_trigger_released() -> void:
	if not _burst_needs_release:
		return
	_burst_needs_release = false

func try_fire(is_initial_press: bool = false) -> bool:
	if not visible or Global.in_vehicle:
		return false
	if Global.player and not Global.player.get("is_alive"):
		return false
	# Reset empty sound flag on initial press
	if is_initial_press:
		played_empty_sound_this_press = false
	
	if not can_fire or is_reloading:
		return false
	if is_initial_press and fire_mode == FireMode.BURST and _burst_shots_remaining <= 0 and not _burst_needs_release:
		_burst_shots_remaining = burst_count
		_burst_needs_release = true
	if fire_mode == FireMode.BURST and _burst_shots_remaining <= 0:
		return false
	
	# Melee weapons skip all ammo and reload checks
	if not is_melee_weapon:
		# Check if reload is needed
		if reload_required and current_mag < consume:
			start_reload()
			# Play empty mag sound only once per press
			if empty_mag_sfx and not played_empty_sound_this_press:
				empty_mag_sfx.play()
				played_empty_sound_this_press = true
			return false
		
		# Check ammo in inventory
		if not Bullets._consume_ammo(bullet_type, 0):  # Just check, don't consume yet
			if empty_mag_sfx and not played_empty_sound_this_press:
				empty_mag_sfx.play()
				played_empty_sound_this_press = true
			return false
	
	if fire_mode == FireMode.BURST:
		_burst_shots_remaining -= 1
	fire_weapon()
	return true

func fire_weapon() -> void:
	if is_reloading:
		return
	# Consume ammo from magazine or inventory (melee skips this entirely)
	if not is_melee_weapon:
		if reload_required:
			current_mag -= consume
		else:
			if not Bullets._consume_ammo(bullet_type, consume):
				return
		Global.bullets_changed.emit()
	
	# Play fire animation
	_play_fire_animation()
	_trigger_visual_recoil()
	
	# Play fire SFX
	_play_firing_sfx()
	
	# Muzzle flash VFX (ranged weapons only)
	if not is_melee_weapon and firing_vfx and muzzle_flash_position:
		prune_spawn_group(get_tree(), &"muzzle_flash", MUZZLE_FLASH_CAP)
		var muzzle_instance = firing_vfx.instantiate()
		muzzle_flash_position.add_child(muzzle_instance)
		muzzle_instance.position = Vector3(0.0, 0.0, -MUZZLE_VFX_FORWARD_OFFSET)

	# Perform raycast hit detection
	if weapon_ray_cast and ray_cast_origin:
		# Apply current spread: base angle plus decayed bloom
		var spread_angle := focused_aim_angle if is_aimed else standard_aim_angle
		spread_angle += _current_bloom()
		ray_cast_origin.rotation_degrees = Vector3(
			randf_range(-spread_angle, spread_angle),
			randf_range(-spread_angle, spread_angle),
			0
		)
		
		weapon_ray_cast.force_raycast_update()
		
		# Reset rotation
		ray_cast_origin.rotation = Vector3.ZERO
		
		if weapon_ray_cast.is_colliding():
			var collider = weapon_ray_cast.get_collider()
			var hit_point = weapon_ray_cast.get_collision_point()
			var hit_normal = weapon_ray_cast.get_collision_normal()
			if is_melee_weapon and _melee_impact_sfx != null:
				_melee_impact_sfx.play()
			
			# Bullet decal (ranged weapons only)
			if not is_melee_weapon and bullet_decal:
				prune_spawn_group(get_tree(), &"bullet_decal", BULLET_DECAL_CAP)
				var decal_instance = bullet_decal.instantiate()
				get_tree().root.add_child(decal_instance)
				decal_instance.global_position = hit_point
				# Use a different up vector if hit normal is nearly vertical to avoid colinear vectors
				var up_vector = Vector3.UP
				if abs(hit_normal.dot(Vector3.UP)) > 0.99:
					up_vector = Vector3.FORWARD
				decal_instance.look_at(hit_point + hit_normal, up_vector)
			
			# Check if collider can take damage
			if collider and collider.has_method("get_damage"):
				var direction = (hit_point - global_position).normalized()
				collider.get_damage(damage, direction)
				Global.hit_confirmed.emit(false)
	
	# Start cooldown
	can_fire = false
	cooldown_timer.start(cooldown)
	
	if not is_melee_weapon:
		_apply_bloom()
		_emit_recoil()
		Global.camera_shake.emit()

func _current_bloom() -> float:
	var now := Time.get_ticks_msec()
	var elapsed := float(now - last_bloom_msec) / 1000.0
	bloom = decayed_bloom(bloom, elapsed, spread_decay)
	last_bloom_msec = now
	return bloom

func _apply_bloom() -> void:
	var now := Time.get_ticks_msec()
	var elapsed := float(now - last_bloom_msec) / 1000.0
	var increment := spread_increment * (0.5 if is_aimed else 1.0)
	bloom = next_bloom(decayed_bloom(bloom, elapsed, spread_decay), increment, spread_max)
	last_bloom_msec = now
	Global.weapon_bloom_changed.emit(bloom)

func _emit_recoil() -> void:
	var now := Time.get_ticks_msec()
	if last_shot_msec >= 0 and now - last_shot_msec <= int(recoil_reset_time * 1000.0):
		shot_index += 1
	else:
		shot_index = 0
	last_shot_msec = now
	var kick := recoil_step(shot_index, recoil_kick, recoil_max_pitch, is_aimed)
	Global.weapon_recoil.emit(kick)

func start_reload() -> void:
	if is_melee_weapon or is_reloading or not reload_required or current_mag >= mag_capacity:
		return
	if not visible or Global.in_vehicle:
		return
	if Global.player and not Global.player.get("is_alive"):
		return
	
	# Check if we have ammo to reload
	var available_ammo = Bullets._get_ammo(bullet_type)
	if available_ammo <= 0 and available_ammo != -1:  # -1 is infinite
		return
	
	is_reloading = true
	_burst_shots_remaining = 0

	_reset_reload_cue_state(true)
	_reload_started_empty = current_mag <= 0

	# Play reload animation
	_play_reload_animation()

	# Play reload SFX (magazine out)
	_play_reload_cue(mag_out_sfx, RELOAD_CUE_PITCH_MAG_OUT)

	# Start reload timer
	reload_timer.start(reload_time)

func _update_reload_sfx(delta: float) -> void:
	if not is_reloading:
		return
	_reload_sfx_elapsed += maxf(delta, 0.0)
	var progress := clampf(_reload_sfx_elapsed / maxf(reload_time, 0.0001), 0.0, 1.0)
	if not _reload_mag_in_played and progress >= RELOAD_MAG_IN_PROGRESS:
		_reload_mag_in_played = true
		_play_reload_cue(mag_in_sfx, RELOAD_CUE_PITCH_MAG_IN)
	if _reload_started_empty and not _reload_bolt_played and progress >= RELOAD_BOLT_PROGRESS:
		_reload_bolt_played = true
		_play_reload_cue(bolt_sfx, RELOAD_CUE_PITCH_BOLT)

func _play_reload_cue(player: AudioStreamPlayer3D, pitch: float) -> void:
	if player == null:
		return
	player.pitch_scale = pitch
	player.play()

func _reset_reload_cue_state(stop_players: bool = false) -> void:
	_reload_started_empty = false
	_reload_sfx_elapsed = 0.0
	_reload_mag_in_played = false
	_reload_bolt_played = false
	if stop_players:
		for player in [mag_out_sfx, mag_in_sfx, bolt_sfx]:
			if player != null:
				player.stop()

func _on_cooldown_timer_timeout() -> void:
	can_fire = true

func _on_reload_timer_timeout() -> void:
	is_reloading = false
	_clear_animation_state()
	
	# Calculate ammo needed
	var ammo_needed = mag_capacity - current_mag
	var available_ammo = Bullets._get_ammo(bullet_type)
	
	# Handle infinite ammo
	if available_ammo == -1:
		current_mag = mag_capacity
	else:
		var ammo_to_load = min(ammo_needed, available_ammo)
		Bullets._consume_ammo(bullet_type, ammo_to_load)
		current_mag += ammo_to_load
	
	Global.bullets_changed.emit()
	_reset_reload_cue_state(false)

func get_current_mag() -> int:
	if is_melee_weapon:
		return -1
	return current_mag

func get_current_ammo() -> int:
	if is_melee_weapon:
		return -1
	return Bullets._get_ammo(bullet_type)

func get_max_ammo() -> int:
	if is_melee_weapon:
		return -1
	return Bullets._get_max_ammo(bullet_type)

func _on_aim_mode_changed(aim_mode:bool) -> void:
	# Only respond to aim changes if this weapon is currently active
	if not visible:
		return
	
	is_aimed = aim_mode
	
	# Emit FOV change only when entering aim mode
	if aim_mode:
		Global.active_camera_fov_changed.emit(focused_aim_fov)
		if Global.debug_mode:
			print("AIM MODE: ", aim_mode, " - Weapon: ", name, " - FOV: ", focused_aim_fov)

func _process(delta: float) -> void:
	if not visible:
		return
	if is_reloading:
		_update_reload_sfx(delta)
	if fps_arms_root == null or standard_aim_position == null or focused_aim_position == null:
		return
	_update_viewmodel(delta)

func _update_viewmodel(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	if dt <= 0.0:
		_apply_viewmodel_transform()
		return

	aim_blend = smooth_scalar(aim_blend, 1.0 if is_aimed else 0.0, dt, AIM_BLEND_RESPONSE)
	_equip_elapsed = minf(_equip_elapsed + dt, EQUIP_DURATION)
	_visual_recoil_pos = decayed_vector(_visual_recoil_pos, dt, VISUAL_RECOIL_DECAY)
	_visual_recoil_rot = decayed_vector(_visual_recoil_rot, dt, VISUAL_RECOIL_DECAY)

	var suppressed := Global.in_vehicle or _is_player_dead()
	var motion_scale := 0.0 if (suppressed or is_reloading) else lerpf(1.0, AIM_MOTION_SCALE, clampf(aim_blend, 0.0, 1.0))
	_reload_pose_weight = smooth_scalar(_reload_pose_weight, 1.0 if (is_reloading and not suppressed) else 0.0, dt, RELOAD_POSE_RESPONSE)

	var look_velocity := Vector3.ZERO
	if main_camera != null:
		var cam_basis := main_camera.global_transform.basis.orthonormalized()
		if _has_last_camera_basis:
			var relative := _last_camera_basis.inverse() * cam_basis
			var look_euler := relative.get_euler()
			look_velocity = Vector3(look_euler.x, look_euler.y, 0.0) / dt
		_last_camera_basis = cam_basis
		_has_last_camera_basis = true

	_sway_look_velocity = smooth_vector(_sway_look_velocity, look_velocity * motion_scale, dt, SWAY_LOOK_RESPONSE)
	var sway_pos := Vector3(
		clampf(_sway_look_velocity.y * SWAY_LOOK_POSITION_LAG_TIME, -SWAY_LOOK_MAX_POSITION, SWAY_LOOK_MAX_POSITION),
		clampf(-_sway_look_velocity.x * SWAY_LOOK_POSITION_LAG_TIME, -SWAY_LOOK_MAX_POSITION, SWAY_LOOK_MAX_POSITION),
		0.0
	)
	var sway_rot := Vector3(
		clampf(-_sway_look_velocity.x * SWAY_LOOK_LAG_TIME, -SWAY_LOOK_MAX_ANGLE, SWAY_LOOK_MAX_ANGLE),
		clampf(-_sway_look_velocity.y * SWAY_LOOK_LAG_TIME, -SWAY_LOOK_MAX_ANGLE, SWAY_LOOK_MAX_ANGLE),
		0.0
	)

	var horizontal_speed := 0.0
	if Global.player != null:
		var player_velocity: Vector3 = Global.player.velocity
		horizontal_speed = Vector2(player_velocity.x, player_velocity.z).length()
	var speed_scale := clampf(horizontal_speed / VIEW_BOB_REFERENCE_SPEED, 0.0, VIEW_BOB_MAX_SPEED_SCALE)
	_bob_weight = smooth_scalar(_bob_weight, speed_scale * motion_scale, dt, VIEW_BOB_RESPONSE)
	_bob_phase = fposmod(_bob_phase + horizontal_speed * VIEW_BOB_PHASE_RATE * dt, TAU * 2.0)
	var bob_pos := Vector3(
		sin(_bob_phase) * VIEW_BOB_POSITION_AMP * _bob_weight,
		sin(_bob_phase * 2.0) * VIEW_BOB_VERTICAL_AMP * _bob_weight,
		0.0
	)
	var bob_rot := Vector3(0.0, 0.0, sin(_bob_phase) * VIEW_BOB_ROLL * _bob_weight)

	var equip_weight := equip_offset_weight(_equip_elapsed, EQUIP_DURATION)
	var pos_offset := EQUIP_POSITION_OFFSET * equip_weight
	pos_offset += RELOAD_POSITION_OFFSET * _reload_pose_weight
	pos_offset += _visual_recoil_pos + sway_pos + bob_pos
	var rot_offset := EQUIP_ROTATION_OFFSET * equip_weight
	rot_offset += RELOAD_ROTATION_OFFSET * _reload_pose_weight
	rot_offset += _visual_recoil_rot + sway_rot + bob_rot
	_apply_viewmodel_transform(pos_offset, rot_offset)

func _apply_viewmodel_transform(pos_offset: Vector3 = Vector3.ZERO, rot_offset: Vector3 = Vector3.ZERO) -> void:
	if fps_arms_root == null or standard_aim_position == null or focused_aim_position == null:
		return
	var base := standard_aim_position.transform.interpolate_with(
		focused_aim_position.transform, clampf(aim_blend, 0.0, 1.0)
	)
	base.origin += pos_offset
	base.basis = base.basis * Basis.from_euler(rot_offset)
	fps_arms_root.transform = base

func _trigger_visual_recoil() -> void:
	_visual_recoil_sign = -_visual_recoil_sign
	var recoil_scale := lerpf(1.0, VISUAL_RECOIL_AIM_SCALE, clampf(aim_blend, 0.0, 1.0))
	var pos_kick := VISUAL_RECOIL_POSITION_KICK * recoil_scale
	var rot_kick := Vector3(
		VISUAL_RECOIL_ROTATION_KICK.x,
		VISUAL_RECOIL_ROTATION_KICK.y * _visual_recoil_sign,
		VISUAL_RECOIL_ROTATION_KICK.z * _visual_recoil_sign
	) * recoil_scale
	_visual_recoil_pos = clamp_vector(_visual_recoil_pos + pos_kick, VISUAL_RECOIL_MAX_POSITION)
	_visual_recoil_rot = clamp_vector(_visual_recoil_rot + rot_kick, VISUAL_RECOIL_MAX_ROTATION)

func _is_player_dead() -> bool:
	return Global.player != null and not Global.player.get("is_alive")

func _reset_viewmodel_state() -> void:
	_equip_elapsed = EQUIP_DURATION
	_reload_pose_weight = 0.0
	_visual_recoil_pos = Vector3.ZERO
	_visual_recoil_rot = Vector3.ZERO
	_visual_recoil_sign = 1.0
	_sway_look_velocity = Vector3.ZERO
	_bob_phase = 0.0
	_bob_weight = 0.0

func _clear_animation_state() -> void:
	if animation_player != null:
		animation_player.stop()
	_reset_skeleton_pose()

func _snapshot_skeleton_pose() -> void:
	_initial_bone_positions.clear()
	_initial_bone_rotations.clear()
	_initial_bone_scales.clear()
	if _skeleton == null:
		return
	var bone_count := _skeleton.get_bone_count()
	for bone_idx in range(bone_count):
		_initial_bone_positions.append(_skeleton.get_bone_pose_position(bone_idx))
		_initial_bone_rotations.append(_skeleton.get_bone_pose_rotation(bone_idx))
		_initial_bone_scales.append(_skeleton.get_bone_pose_scale(bone_idx))

func _reset_skeleton_pose() -> void:
	if _skeleton == null or _initial_bone_positions.is_empty():
		return
	for bone_idx in range(_initial_bone_positions.size()):
		_skeleton.set_bone_pose_position(bone_idx, _initial_bone_positions[bone_idx])
		_skeleton.set_bone_pose_rotation(bone_idx, _initial_bone_rotations[bone_idx])
		_skeleton.set_bone_pose_scale(bone_idx, _initial_bone_scales[bone_idx])

func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == StringName(animation_fire) or anim_name == StringName(animation_reload):
		_reset_skeleton_pose()

func _on_player_dead() -> void:
	_reset_reload_cue_state(true)
	_clear_animation_state()
	_reload_pose_weight = 0.0
	_sway_look_velocity = Vector3.ZERO
	_bob_weight = 0.0

func _play_fire_animation() -> void:
	if animation_player == null or animation_fire.is_empty() or not animation_player.has_animation(animation_fire):
		return
	animation_player.stop()
	animation_player.play(animation_fire)

func _play_reload_animation() -> void:
	if animation_player == null or animation_reload.is_empty() or not animation_player.has_animation(animation_reload):
		return
	var clip := animation_player.get_animation(animation_reload)
	var clip_length := clip.length if clip != null else 0.0
	animation_player.stop()
	animation_player.play(animation_reload, 0.0, reload_animation_speed(clip_length, reload_time))
