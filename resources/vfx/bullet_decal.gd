extends Node3D

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	add_to_group("bullet_decal")
	await get_tree().create_timer(5.0).timeout
	queue_free()
