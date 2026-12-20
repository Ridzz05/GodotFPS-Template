extends Control

const CLAW_HOLD_TIME: float = 2.0
const CLAW_FADE_TIME: float = 0.3
const OVERLAY_FADE_TIME: float = 1.0
const OVERLAY_PEAK_ALPHA: float = 0.75
const ENEMY_OVERLAY_PEAK_ALPHA: float = 0.85
const HURT_SFX_PATH: String = "res://resources/sfx/hud/player_hurt.wav"

@onready var claw_rect: TextureRect = $ClawRect
@onready var damage_overlay: ColorRect = $DamageOverlay
@onready var hurt_sound: AudioStreamPlayer = $HurtSound

var damage_tween: Tween
var claw_tween: Tween


func _ready() -> void:
	claw_rect.visible = false
	damage_overlay.visible = false
	damage_overlay.modulate.a = 0.0
	_setup_hurt_sound()
	Global.player_health_changed.connect(_on_player_health_changed)


func _setup_hurt_sound() -> void:
	if AudioServer.get_bus_index("SFX") >= 0:
		hurt_sound.bus = &"SFX"
	if ResourceLoader.exists(HURT_SFX_PATH):
		var stream := load(HURT_SFX_PATH) as AudioStream
		if stream != null:
			hurt_sound.stream = stream


func _on_player_health_changed(health_change: float, _current_health: float, _max_health: float, is_enemy_damage: bool) -> void:
	if health_change >= 0.0:
		return

	if is_enemy_damage:
		# Random rotation for scratch mark effect (full 360 degrees)
		claw_rect.rotation_degrees = randf_range(0, 360)

		# Random offset from center, at least 15 pixels in both axes
		var random_offset_x = randf_range(-40, 40)
		var random_offset_y = randf_range(-40, 40)
		if abs(random_offset_x) < 15.0:
			random_offset_x = 15.0 if random_offset_x >= 0 else -15.0
		if abs(random_offset_y) < 15.0:
			random_offset_y = 15.0 if random_offset_y >= 0 else -15.0
		claw_rect.position = size * 0.5 + Vector2(random_offset_x, random_offset_y)

		# Random scale for varied scratch marks (0.7-1.5 for more variation)
		claw_rect.scale.x = randf_range(0.7, 1.5)
		claw_rect.scale.y = randf_range(0.7, 1.5)
		claw_rect.modulate.a = 1.0
		claw_rect.visible = true

		if claw_tween:
			claw_tween.kill()
		claw_tween = create_tween()
		claw_tween.tween_interval(CLAW_HOLD_TIME)
		claw_tween.tween_property(claw_rect, "modulate:a", 0.0, CLAW_FADE_TIME)
		claw_tween.tween_callback(func() -> void: claw_rect.visible = false)

		if hurt_sound.stream != null:
			hurt_sound.play()

	damage_overlay.modulate.a = ENEMY_OVERLAY_PEAK_ALPHA if is_enemy_damage else OVERLAY_PEAK_ALPHA
	damage_overlay.visible = true
	if damage_tween:
		damage_tween.kill()
	damage_tween = create_tween()
	damage_tween.tween_property(damage_overlay, "modulate:a", 0.0, OVERLAY_FADE_TIME)
	damage_tween.tween_callback(func() -> void:
		damage_overlay.modulate.a = 0.0
		damage_overlay.visible = false
	)
