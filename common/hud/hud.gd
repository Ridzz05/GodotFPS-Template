extends Control

const FALLBACK_WEAPON_NAMES: Array[String] = ["Knife", "Pistol", "Assault Rifle", "Assault Burst Rifle", "LMG"]
const SELECTOR_HOLD_TIME: float = 2.5
const SELECTOR_FADE_TIME: float = 0.35
const HITMARKER_SFX_PATH: String = "res://resources/sfx/hud/hitmarker.wav"
const KILL_CONFIRM_SFX_PATH: String = "res://resources/sfx/hud/kill_confirm.wav"

@onready var enemies_label: Label = $EnemiesLabel
@onready var bullets_label: Label = $BulletsLabel
@onready var weapon_selector: Label = $WeaponSelector
@onready var health_bar: ProgressBar = $HealthBar
@onready var hitmarker: Label = $Hitmarker
@onready var hitmarker_sound: AudioStreamPlayer = $HitmarkerSound
@onready var kill_confirm_sound: AudioStreamPlayer = $KillConfirmSound
@onready var death_overlay: Control = $DeathOverlay

var weapons_manager = null
var hitmarker_tween: Tween
var selector_tween: Tween


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	Global.bullets_changed.connect(_on_bullets_changed)
	Global.weapon_selected.connect(_on_weapon_selected)
	Global.player_health_changed.connect(_on_player_health_changed)
	Global.enemy_count_changed.connect(_on_enemy_count_changed)
	Global.hit_confirmed.connect(_on_hit_confirmed)
	Global.enemy_killed.connect(_on_enemy_killed)
	Global.player_dead.connect(_on_player_dead)
	hitmarker.modulate.a = 0.0
	death_overlay.visible = false
	hitmarker.pivot_offset = hitmarker.size / 2.0
	hitmarker.resized.connect(_center_hitmarker_pivot)
	_setup_sfx_player(hitmarker_sound, HITMARKER_SFX_PATH)
	_setup_sfx_player(kill_confirm_sound, KILL_CONFIRM_SFX_PATH)
	
	# Get weapons manager from player
	_resolve_weapons_manager()
	
	# Initial display updates
	_on_bullets_changed()
	_on_enemy_count_changed(Global.enemies_killed)
	_refresh_weapon_selector()
	_restart_weapon_selector_fade()


static func format_weapon_selector(active_index: int, weapon_names: Array) -> String:
	var lines := PackedStringArray()
	for i in range(weapon_names.size()):
		var marker := ">" if i == active_index else " "
		lines.append("%s [%d] %s" % [marker, i + 1, String(weapon_names[i])])
	return "\n".join(lines)


static func format_ammo(is_melee: bool, mag_count: int, reserve_count: int) -> String:
	if is_melee:
		return "MELEE"
	if reserve_count < 0:
		return "AMMO: %d/∞" % mag_count
	return "AMMO: %d/%d" % [mag_count, reserve_count]


func _setup_sfx_player(player: AudioStreamPlayer, path: String) -> void:
	if AudioServer.get_bus_index("SFX") >= 0:
		player.bus = &"SFX"
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream != null:
		player.stream = stream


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
	_restart_weapon_selector_fade()


func _restart_weapon_selector_fade() -> void:
	if selector_tween:
		selector_tween.kill()
	weapon_selector.visible = true
	weapon_selector.modulate.a = 1.0
	selector_tween = create_tween()
	selector_tween.tween_interval(SELECTOR_HOLD_TIME)
	selector_tween.tween_property(weapon_selector, "modulate:a", 0.0, SELECTOR_FADE_TIME)
	selector_tween.tween_callback(func() -> void: weapon_selector.visible = false)


func _on_bullets_changed() -> void:
	var had_manager := weapons_manager != null
	_resolve_weapons_manager()
	if not had_manager and weapons_manager:
		_refresh_weapon_selector()
	if not weapons_manager or not weapons_manager.current_weapon:
		bullets_label.text = "AMMO: --/--"
		return
	
	var weapon = weapons_manager.current_weapon
	bullets_label.text = format_ammo(
		weapon.is_melee_weapon,
		weapons_manager.get_current_mag(),
		weapons_manager.get_current_ammo()
	)


func _on_enemy_count_changed(count: int) -> void:
	enemies_label.text = str("ENEMIES KILLED: ", count)


func _center_hitmarker_pivot() -> void:
	hitmarker.pivot_offset = hitmarker.size / 2.0


func _show_hitmarker(color: Color, start_scale: float, fade_time: float) -> void:
	if hitmarker_tween:
		hitmarker_tween.kill()
	hitmarker.visible = true
	hitmarker.modulate = Color(color.r, color.g, color.b, 1.0)
	hitmarker.scale = Vector2(start_scale, start_scale)
	hitmarker_tween = create_tween()
	hitmarker_tween.set_parallel(true)
	hitmarker_tween.tween_property(hitmarker, "scale", Vector2.ONE, minf(fade_time, 0.2))
	hitmarker_tween.tween_property(hitmarker, "modulate:a", 0.0, fade_time)


func _on_hit_confirmed(headshot: bool) -> void:
	if hitmarker_sound.stream != null:
		hitmarker_sound.play()
	if headshot:
		_show_hitmarker(Color(1.0, 0.82, 0.18), 1.4, 0.3)
	else:
		_show_hitmarker(Color.WHITE, 1.05, 0.22)


func _on_enemy_killed() -> void:
	if kill_confirm_sound.stream != null:
		kill_confirm_sound.play()
	_show_hitmarker(Color(1.0, 0.18, 0.12), 1.75, 0.45)


func _on_player_dead() -> void:
	death_overlay.visible = true
	death_overlay.modulate.a = 1.0


func _on_player_health_changed(_health_change:float,current_health:float,max_health:float, _is_enemy_damage:bool) -> void:
	update_health_bar(current_health,max_health)
	if current_health > 0.0 and death_overlay.visible:
		death_overlay.visible = false
		

func update_health_bar(current_health,max_health) -> void:
	health_bar.value = current_health
	health_bar.max_value = max_health
