extends Control

const FALLBACK_WEAPON_NAMES: Array[String] = ["Knife", "Pistol", "Assault Rifle", "Assault Burst Rifle", "LMG"]

@onready var enemies_label: Label = $EnemiesLabel
@onready var bullets_label: Label = $BulletsLabel
@onready var weapon_selector: Label = $WeaponSelector
@onready var health_bar: ProgressBar = $HealthBar
@onready var hitmarker: Label = $Hitmarker

var weapons_manager = null
var hitmarker_tween: Tween


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	Global.bullets_changed.connect(_on_bullets_changed)
	Global.weapon_selected.connect(_on_weapon_selected)
	Global.player_health_changed.connect(_on_player_health_changed)
	Global.enemy_count_changed.connect(_on_enemy_count_changed)
	Global.hit_confirmed.connect(_on_hit_confirmed)
	hitmarker.modulate.a = 0.0
	
	# Get weapons manager from player
	_resolve_weapons_manager()
	
	# Initial display updates
	_on_bullets_changed()
	_on_enemy_count_changed(Global.enemies_killed)
	_refresh_weapon_selector()


static func format_weapon_selector(active_index: int, weapon_names: Array) -> String:
	var lines := PackedStringArray()
	for i in range(weapon_names.size()):
		var marker := ">" if i == active_index else " "
		lines.append("%s [%d] %s" % [marker, i + 1, String(weapon_names[i])])
	return "\n".join(lines)


func _resolve_weapons_manager() -> void:
	if weapons_manager or not Global.player:
		return
	weapons_manager = Global.player.get_node_or_null("WeaponsManager")


func _refresh_weapon_selector(active_index: int = -1) -> void:
	_resolve_weapons_manager()
	if weapons_manager:
		if active_index < 0:
			active_index = weapons_manager.current_weapon_index
		var names: Array = []
		for i in range(weapons_manager.weapons_array.size()):
			names.append(weapons_manager.get_weapon_display_name(i))
		weapon_selector.text = format_weapon_selector(active_index, names)
		return
	weapon_selector.text = format_weapon_selector(maxi(active_index, 0), FALLBACK_WEAPON_NAMES)


func _on_weapon_selected(index: int, _weapon_name: String) -> void:
	_refresh_weapon_selector(index)


func _on_bullets_changed() -> void:
	var had_manager := weapons_manager != null
	_resolve_weapons_manager()
	if not had_manager and weapons_manager:
		_refresh_weapon_selector()
	if not weapons_manager or not weapons_manager.current_weapon:
		bullets_label.text = "AMMO: --/--"
		return
	
	var current_mag = weapons_manager.get_current_mag()
	var current_ammo = weapons_manager.get_current_ammo()
	
	# Handle infinite ammo display (-1)
	if current_ammo == -1:
		if weapons_manager.current_weapon.reload_required:
			bullets_label.text = str("AMMO: ", current_mag, "/∞")
		else:
			bullets_label.text = "AMMO: ∞"
	else:
		if weapons_manager.current_weapon.reload_required:
			bullets_label.text = str("AMMO: ", current_mag, "/", current_ammo)
		else:
			bullets_label.text = str("AMMO: ", current_ammo)


func _on_enemy_count_changed(count: int) -> void:
	enemies_label.text = str("ENEMIES KILLED: ", count)


func _on_hit_confirmed(_headshot: bool) -> void:
	if hitmarker_tween:
		hitmarker_tween.kill()
	hitmarker.modulate.a = 1.0
	hitmarker_tween = create_tween()
	hitmarker_tween.tween_property(hitmarker, "modulate:a", 0.0, 0.2)


func _on_player_health_changed(_health_change:float,current_health:float,max_health:float, _is_enemy_damage:bool) -> void:
	update_health_bar(current_health,max_health)
		

func update_health_bar(current_health,max_health) -> void:
	health_bar.value = current_health
	health_bar.max_value = max_health
