extends Node3D

@onready var ray_cast_origin: Node3D = $RayCastOrigin
@onready var weapon_ray_cast: RayCast3D = $RayCastOrigin/WeaponRayCast
@onready var main_camera: Camera3D = %MainCamera

# Smooth follow settings
@export var follow_speed: float = 60.0 

# Weapon index for switching
#INFO: AVAILABLE_WEAPONS - Knife is index 0 (default starting weapon)
@export var weapons_array: Array[Node3D] = []
@export var switch_sfx: AudioStreamPlayer
const WEAPON_DISPLAY_NAMES := {
	"Knife": "Knife",
	"Pistol": "Pistol",
	"AssualtRifle": "Assault Rifle",
	"AssualtBurstRifle": "Burst Rifle",
	"LMG": "LMG",
}
var current_weapon_index: int = 0
var current_weapon: Node3D

# Track aim mode state
var current_aim_mode: bool = false

# Weapon switch state
var is_switching: bool = false
var switch_tween: Tween

func _ready() -> void:
	# Start with default weapon (index 0: Knife)
	current_weapon_index = 0
	_setup_current_weapon()
	if switch_sfx != null and AudioServer.get_bus_index("SFX") >= 0:
		switch_sfx.bus = &"SFX"
	
	# Connect to input signals
	Global.fire_input.connect(_on_fire_input)
	Global.reload_input.connect(_on_reload_input)
	Global.weapon_switch_next.connect(switch_to_next_weapon)
	Global.weapon_switch_prev.connect(switch_to_previous_weapon)
	Global.weapon_select_requested.connect(select_weapon)
	Global.aim_mode_changed.connect(_on_aim_mode_changed)

func _setup_current_weapon() -> void:
	current_weapon = weapons_array[current_weapon_index]
	
	# Initialize all weapons
	for weapon in weapons_array:
		weapon.initialize(main_camera, weapon_ray_cast, ray_cast_origin)
		weapon.deactivate()
	
	# Activate current weapon with current aim mode
	current_weapon.activate(current_aim_mode)
	Global.weapon_selected.emit(current_weapon_index, get_weapon_display_name())

func _process(delta: float) -> void:
	# Smoothly interpolate position and rotation to follow camera
	var target_transform = main_camera.global_transform
	var weight := 1.0 - exp(-follow_speed * delta)
	
	# Lerp position
	global_position = global_position.lerp(target_transform.origin, weight)
	
	# Slerp rotation (spherical linear interpolation for smooth rotation)
	var current_basis = global_transform.basis
	var target_basis = target_transform.basis
	global_transform.basis = current_basis.slerp(target_basis, weight)
	
	# Held-trigger fire for full-auto and burst weapons.
	if current_weapon and not is_switching and not Global.in_vehicle:
		var burst_followup: bool = current_weapon.is_burst_in_progress()
		if (Input.is_action_pressed("fire") and current_weapon.uses_held_fire()) or burst_followup:
			current_weapon.try_fire(false)
		if not Input.is_action_pressed("fire"):
			current_weapon.notify_trigger_released()

func _on_fire_input() -> void:
	if is_switching or Global.in_vehicle:
		return
	# This is called on initial press, so pass true
	current_weapon.try_fire(true)

func _on_reload_input() -> void:
	if is_switching or Global.in_vehicle or current_weapon.is_melee_weapon:
		return
	current_weapon.start_reload()

func _on_aim_mode_changed(aim_mode: bool) -> void:
	# Update tracked aim mode
	current_aim_mode = aim_mode
	
	# The weapon will handle its own animation through its connected signal
	# No need to do anything else here as each weapon is connected to the global signal

# Weapon switching functions
func switch_to_next_weapon() -> void:
	if is_switching or Global.in_vehicle or current_weapon.is_reloading:
		return
	var next_index = (current_weapon_index + 1) % weapons_array.size()
	switch_weapon(next_index)

func switch_to_previous_weapon() -> void:
	if is_switching or Global.in_vehicle or current_weapon.is_reloading:
		return
	var prev_index = (current_weapon_index - 1 + weapons_array.size()) % weapons_array.size()
	switch_weapon(prev_index)

func switch_weapon(index: int) -> void:
	if index < 0 or index >= weapons_array.size():
		return
	if index == current_weapon_index and not is_switching:
		return
	
	# Kill any in-progress tween to prevent stale callbacks running
	if switch_tween:
		switch_tween.kill()
	if switch_sfx:
		switch_sfx.stop()
	
	# Deactivate ALL weapons immediately — prevents double-visibility on rapid scroll
	for weapon in weapons_array:
		weapon.deactivate()
	
	# Update the reference now so rapid calls always operate on the correct weapon
	current_weapon_index = index
	current_weapon = weapons_array[current_weapon_index]
	is_switching = true
	
	switch_tween = create_tween()
	switch_tween.set_ease(Tween.EASE_IN_OUT)
	switch_tween.set_trans(Tween.TRANS_SINE)
	
	# Rotate down to -30 degrees (0.2s)
	switch_tween.tween_property(self, "rotation_degrees:x", -30.0, 0.2)
	
	# Activate the new weapon at the lowest point of the animation
	switch_tween.tween_callback(func():
		current_weapon.activate(current_aim_mode)
		if switch_sfx:
			switch_sfx.play()
		Global.bullets_changed.emit()
		Global.weapon_selected.emit(current_weapon_index, get_weapon_display_name())
	)
	
	# Rotate up to 10 degrees (0.2s)
	switch_tween.tween_property(self, "rotation_degrees:x", 10.0, 0.2)
	
	# Return to 0 degrees (0.1s)
	switch_tween.tween_property(self, "rotation_degrees:x", 0.0, 0.1)
	
	switch_tween.tween_callback(func():
		is_switching = false
	)

# Helper functions to get weapon state
func get_current_mag() -> int:
	return current_weapon.get_current_mag()

func get_current_ammo() -> int:
	return current_weapon.get_current_ammo()

func get_max_ammo() -> int:
	return current_weapon.get_max_ammo()


func get_weapon_display_name(index: int = -1) -> String:
	if index < 0:
		index = current_weapon_index
	if index < 0 or index >= weapons_array.size():
		return ""
	var weapon_node: Node = weapons_array[index]
	if weapon_node == null:
		return ""
	var node_name := String(weapon_node.name)
	return String(WEAPON_DISPLAY_NAMES.get(node_name, node_name))


func select_weapon(index: int) -> void:
	if index < 0 or index >= weapons_array.size():
		return
	if index == current_weapon_index and not is_switching:
		return
	if is_switching or Global.in_vehicle or (current_weapon and current_weapon.is_reloading):
		return
	switch_weapon(index)
