extends CharacterBody3D

@export_group("node connections")
@export var character_root: Node3D
@export var collision_shape: CollisionShape3D
@export var animation_tree: AnimationTree
@export var damage_body:PhysicalBoneSimulator3D

@export_group("settings")
@export var move_speed: float = 1.0
@export var rotate_speed: float = 2.0
@export var max_health: float = 100.0
var current_health: float = 100.0
@export var show_health_bar:bool = true
@export var can_open_doors: bool = false

@export_group("attack")
@export var attack_damage: float = 10.0
@export var attack_range: float = 2.0
@export var attack_reach: float = 1.2
@export var attack_lunge_speed: float = 5.0
@export var vision_range: float = 10.0
@export var chase_time: float = 5.0
var is_chasing:bool = false

@export_group("sfx")
@export var spawn_sfx:AudioStreamPlayer3D
@export var idle_sfx:AudioStreamPlayer3D
@export var alert_sfx:AudioStreamPlayer3D
@export var hit_sfx:AudioStreamPlayer3D
@export var attack_sfx:AudioStreamPlayer3D
@export var death_sfx:AudioStreamPlayer3D

@export_group("vfx")
@export var spawn_vfx:Node3D
@export var attack_vfx:Node3D
@export var hit_vfx:Node3D
@export var death_vfx:Node3D

const GRAVITY = -20.0
const ATTACK_WINDUP: float = 0.45
const ATTACK_COOLDOWN: float = 1.0
const STRAFE_INTERVAL: float = 1.2
const STRAFE_SPEED_FACTOR: float = 0.65
# World walls are collision_layer 5 (layers 1 and 3); character RIDs are excluded below.
const LOS_COLLISION_MASK: int = 5
enum AttackPhase { READY, WINDUP, COOLDOWN }

var state_machine:AnimationNodeStateMachinePlayback
var current_state
var previous_state

var is_alive: bool = true
var player = null
var attack_phase: int = AttackPhase.READY
var attack_timer: float = 0.0
var strafe_direction: float = 1.0
var strafe_timer: float = 0.0
var _death_started: bool = false

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var debug_label: Label3D = $DebugLabel
@onready var chase_timer: Timer = $ChaseTimer
@onready var health_bar: MeshInstance3D = $HealthBar



func _ready() -> void:
	chase_timer.timeout.connect(_on_chase_timer_timeout)
	current_health = max_health
	health_bar.visible = show_health_bar
	
	# Make the health bar material unique for this instance
	if health_bar.get_surface_override_material_count() > 0:
		health_bar.set_surface_override_material(0, health_bar.get_active_material(0).duplicate())
	
	update_health_bar()
	
	if can_open_doors:
		add_to_group("door_access")
	debug_label.visible = Global.debug_mode
	state_machine = animation_tree.get("parameters/playback")
	
	var bone_array: Array = damage_body.get_children()
	for col_bone in bone_array:
		col_bone.update_damage.connect(get_damage)
		col_bone.collision_layer = 2
		col_bone.collision_mask = 2
	
	_configure_sfx(spawn_sfx)
	_configure_sfx(idle_sfx)
	_configure_sfx(alert_sfx)
	_configure_sfx(hit_sfx)
	_configure_sfx(attack_sfx)
	_configure_sfx(death_sfx)
	play_sfx(spawn_sfx)
	play_vfx(spawn_vfx)

func _configure_sfx(sfx: AudioStreamPlayer3D) -> void:
	if sfx == null:
		return
	if AudioServer.get_bus_index("SFX") >= 0:
		sfx.bus = &"SFX"
	sfx.max_distance = 40.0

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += GRAVITY * delta

	if player == null:
		player = Global.player

	if not is_alive:
		return

	if player != null and player.is_alive and _player_in_vision_range():
		is_chasing = true
		chase_timer.start(chase_time)

	if player == null or not player.is_alive:
		current_state = "idle"
		is_chasing = false
	elif _player_in_attack_range() or attack_phase == AttackPhase.WINDUP:
		current_state = "attack"
	elif _chasing_player():
		current_state = "move"
	else:
		current_state = "idle"

	if current_state != previous_state:
		_change_state(current_state)
		previous_state = current_state

	match current_state:
		"idle":
			velocity.x = 0.0
			velocity.z = 0.0
		"move":
			var to_player: Vector3 = player.global_position - global_position
			to_player.y = 0.0
			if to_player.length_squared() > 0.0001 and to_player.length() > attack_range:
				nav_agent.set_target_position(player.global_position)
				var next_nav_point := nav_agent.get_next_path_position()
				var to_next := next_nav_point - global_position
				to_next.y = 0.0
				if to_next.length_squared() > 0.0001:
					to_next = to_next.normalized()
					velocity.x = to_next.x * move_speed
					velocity.z = to_next.z * move_speed
					_look_at_target(next_nav_point, delta)
			else:
				velocity.x = 0.0
				velocity.z = 0.0
		"attack":
			_look_at_target(player.global_position, delta)
			_update_attack(delta)
			if attack_phase == AttackPhase.WINDUP:
				var to_player: Vector3 = player.global_position - global_position
				to_player.y = 0.0
				if to_player.length_squared() > 0.0001:
					var lunge := to_player.normalized() * attack_lunge_speed
					velocity.x = lunge.x
					velocity.z = lunge.z
			else:
				var lateral := _strafe_velocity(delta)
				velocity.x = lateral.x
				velocity.z = lateral.z
		"dead":
			velocity.x = 0.0
			velocity.z = 0.0

	move_and_slide()

func _change_state(new_state: String) -> void:
	if new_state != "attack":
		attack_phase = AttackPhase.READY
	# Reset all conditions
	animation_tree.set("parameters/conditions/idle", false)
	animation_tree.set("parameters/conditions/move", false)
	animation_tree.set("parameters/conditions/attack", false)
	animation_tree.set("parameters/conditions/dead", false)
	
	# Set the new state condition and update debug label
	match new_state:
		"idle":
			animation_tree.set("parameters/conditions/idle", true)
			play_sfx(idle_sfx)
			debug_label.text = "IDLE"
		"move":
			animation_tree.set("parameters/conditions/move", true)
			play_sfx(alert_sfx)
			debug_label.text = "MOVE"
		"attack":
			animation_tree.set("parameters/conditions/attack", true)
			attack_phase = AttackPhase.READY
			debug_label.text = "ATTACK"
		"dead":
			animation_tree.set("parameters/conditions/dead", true)
			debug_label.text = "DEAD"

func _look_at_target(target: Vector3, delta: float) -> void:
	var dir = target - global_position
	dir.y = 0
	dir = dir.normalized()

	var target_yaw = atan2(-dir.x, -dir.z)
	character_root.rotation.y = lerp_angle(
		character_root.rotation.y,
		target_yaw,
		rotate_speed * delta
	)


func _player_in_attack_range() -> bool:
	return _player_within_reach(0.0)

func _player_within_reach(grace: float) -> bool:
	if player == null or not player.is_alive:
		return false
	var offset: Vector3 = player.global_position - global_position
	if absf(offset.y) > 1.6:
		return false
	if Vector2(offset.x, offset.z).length() > minf(attack_range + grace, vision_range):
		return false
	return _has_line_of_sight()

func _chasing_player() -> bool:
	return is_chasing and player != null and player.is_alive

func _player_in_vision_range() -> bool:
	if player == null or not player.is_alive:
		return false
	if global_position.distance_to(player.global_position) > vision_range:
		return false
	return _has_line_of_sight()

func _has_line_of_sight() -> bool:
	if player == null:
		return false
	var from := global_position + Vector3.UP * 1.0
	var to: Vector3 = player.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, to, LOS_COLLISION_MASK)
	query.exclude = _los_exclude_rids()
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _los_exclude_rids() -> Array[RID]:
	var rids: Array[RID] = []
	rids.append(get_rid())
	if player is CollisionObject3D:
		var player_rid: RID = player.get_rid()
		if not rids.has(player_rid):
			rids.append(player_rid)
	for node in get_tree().get_nodes_in_group("character"):
		if node is CollisionObject3D:
			var rid: RID = node.get_rid()
			if not rids.has(rid):
				rids.append(rid)
	for node in get_tree().get_nodes_in_group("player"):
		if node is CollisionObject3D:
			var rid: RID = node.get_rid()
			if not rids.has(rid):
				rids.append(rid)
	return rids

func _strafe_velocity(delta: float) -> Vector3:
	strafe_timer -= delta
	if strafe_timer <= 0.0:
		strafe_timer = STRAFE_INTERVAL
		strafe_direction = -strafe_direction

	var to_player: Vector3 = player.global_position - global_position
	to_player.y = 0.0
	if to_player.length_squared() < 0.0001:
		return Vector3.ZERO
	var lateral: Vector3 = to_player.normalized().cross(Vector3.UP) * strafe_direction * move_speed * STRAFE_SPEED_FACTOR
	if test_move(global_transform, lateral * 0.1):
		strafe_direction = -strafe_direction
		lateral = -lateral
		if test_move(global_transform, lateral * 0.1):
			return Vector3.ZERO
	return lateral

func _update_attack(delta: float) -> void:
	if player == null or not player.is_alive:
		attack_phase = AttackPhase.READY
		return
	match attack_phase:
		AttackPhase.READY:
			_start_attack_windup()
		AttackPhase.WINDUP:
			attack_timer -= delta
			if attack_timer <= 0.0:
				_deal_damage()
				attack_phase = AttackPhase.COOLDOWN
				attack_timer = ATTACK_COOLDOWN
		AttackPhase.COOLDOWN:
			attack_timer -= delta
			if attack_timer <= 0.0:
				if _player_in_attack_range():
					_start_attack_windup()
				else:
					attack_phase = AttackPhase.READY

func _start_attack_windup() -> void:
	attack_phase = AttackPhase.WINDUP
	attack_timer = ATTACK_WINDUP
	play_sfx(attack_sfx)
	play_vfx(attack_vfx)

func _on_chase_timer_timeout() -> void:
	is_chasing = false

func _deal_damage():
	if not is_alive or player == null or not player.is_alive:
		return
	if not _player_within_reach(attack_reach):
		return
	var direction := global_position.direction_to(player.global_position)
	player.get_damage(attack_damage, direction, true)


func get_damage(damage: float, _direction: Vector3) -> void:
	if not is_alive or _death_started:
		return
	current_health = maxf(0.0, current_health - damage)
	update_health_bar()
	play_sfx(hit_sfx)
	play_vfx(hit_vfx)
	
	if current_health <= 0.0:
		is_alive = false
		die()


func update_health_bar() -> void:
	var health_mat := health_bar.get_active_material(0)
	health_mat.uv1_offset.x = -((current_health/ max_health) - 1 ) / 2

func die() -> void:
	if _death_started:
		return
	_death_started = true
	is_chasing = false
	if chase_timer:
		chase_timer.stop()
	current_state = "dead"
	previous_state = "dead"
	if animation_tree:
		_change_state("dead")
	Global.enemy_killed.emit()
	
	play_vfx(death_vfx)
	play_sfx(death_sfx)
	
	character_root.visible = false
	collision_shape.disabled = true
	health_bar.visible = false
	debug_label.visible = false
	
	await get_tree().create_timer(5.0).timeout
	queue_free()

func play_sfx(sfx:AudioStreamPlayer3D):
	if sfx:
		sfx.play()

func play_vfx(vfx:Node3D):
	if vfx:
		if vfx.is_class("GPUParticles3D"):
			vfx.restart()
		elif vfx.has_method("activate"):
			vfx.activate()
