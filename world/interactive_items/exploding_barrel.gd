extends StaticBody3D

const MIN_DAMAGE_FRACTION: float = 0.25
const BLAST_COLLISION_MASK: int = 5
const SHAKE_RADIUS_MULTIPLIER: float = 2.5

var destroyable_items_in_range:Array = []
var damage:float = 200.0
var destroyed: bool = false
var _blast_pending: bool = false
@onready var blast_radius: Area3D = $BlastRadius
@onready var blast_shape: CollisionShape3D = $BlastRadius/CollisionShape3D
@onready var explosion_vfx: Node3D = $ExplosionVFX

static func compute_falloff(distance: float, radius: float) -> float:
	if radius <= 0.0:
		return 1.0
	var t := clampf(distance / radius, 0.0, 1.0)
	return lerpf(1.0, MIN_DAMAGE_FRACTION, t)

func get_damage(_damage,_direction) -> void:
	destroy()

func destroy() -> void:
	if destroyed:
		return
	destroyed = true
	$barrel.visible = false
	$CollisionShape3D.disabled = true
	explosion_vfx.call("activate")
	_emit_camera_shake()
	_blast_pending = true
	await get_tree().create_timer(2.0).timeout
	queue_free()

func _physics_process(_delta: float) -> void:
	if _blast_pending:
		_blast_pending = false
		_apply_blast_damage()

func _blast_radius() -> float:
	if blast_shape != null and blast_shape.shape is SphereShape3D:
		return (blast_shape.shape as SphereShape3D).radius
	return 3.0

func _emit_camera_shake() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if global_position.distance_to(player.global_position) <= _blast_radius() * SHAKE_RADIUS_MULTIPLIER:
		Global.camera_shake.emit()

func _apply_blast_damage() -> void:
	if blast_shape == null or blast_shape.shape == null:
		return
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = blast_shape.shape
	params.transform = blast_shape.global_transform
	params.collision_mask = BLAST_COLLISION_MASK
	params.exclude = [get_rid()]
	params.collide_with_bodies = true
	params.collide_with_areas = false
	var hits := get_world_3d().direct_space_state.intersect_shape(params, 64)
	var radius := _blast_radius()
	var seen := {}
	for hit in hits:
		var collider = hit.get("collider")
		if collider == null or collider == self:
			continue
		var id: int = collider.get_instance_id()
		if seen.has(id):
			continue
		seen[id] = true
		if not collider.has_method("get_damage"):
			continue
		var target: Node3D = collider as Node3D
		if target == null:
			continue
		var dist := global_position.distance_to(target.global_position)
		var amount := damage * compute_falloff(dist, radius)
		var direction := global_position.direction_to(target.global_position)
		if direction.length_squared() < 0.0001:
			direction = Vector3.UP
		if target.is_in_group("player"):
			collider.call("get_damage", amount, direction, true)
		else:
			collider.call("get_damage", amount, direction)
