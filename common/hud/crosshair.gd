extends Control

# Dynamic crosshair elements
@onready var crosshair_top: ColorRect = $CrosshairTop
@onready var crosshair_bottom: ColorRect = $CrosshairBottom
@onready var crosshair_left: ColorRect = $CrosshairLeft
@onready var crosshair_right: ColorRect = $CrosshairRight
@onready var crosshair_center: ColorRect = $CrosshairCenter


# Crosshair settings
const LINE_WIDTH: float = 3.0
const LINE_LENGTH: float = 10.0
const CENTER_DOT_SIZE: float = 2.0

const MIN_SPREAD: float = 10.0  # Minimum distance from center when aiming
const MAX_SPREAD: float = 50.0  # Maximum distance from center when moving fast
const BASE_SPREAD: float = 25.0  # Default spread
const BLOOM_SPREAD_SCALE: float = 5.0
const BLOOM_DECAY: float = 6.0
const SPREAD_SMOOTH_SPEED: float = 10.0
const AIM_FADE_SPEED: float = 12.0

var current_spread: float = BASE_SPREAD
var target_spread: float = BASE_SPREAD
var velocity_spread: float = BASE_SPREAD
var weapon_bloom: float = 0.0
var is_aiming: bool = false
var target_alpha: float = 1.0
var current_alpha: float = 1.0


func _ready() -> void:
	Global.aim_mode_changed.connect(_on_aim_mode_changed)
	Global.player_velocity_changed.connect(_on_player_velocity_changed)
	Global.weapon_bloom_changed.connect(_on_weapon_bloom_changed)
	resized.connect(_update_crosshair_positions)
	_setup_crosshair()


func _setup_crosshair() -> void:
	modulate.a = 1.0
	for line: ColorRect in [crosshair_top, crosshair_bottom, crosshair_left, crosshair_right, crosshair_center]:
		line.visible = true
	_update_crosshair_positions()


func _process(delta: float) -> void:
	weapon_bloom = maxf(0.0, weapon_bloom - BLOOM_DECAY * delta)
	target_spread = clampf(velocity_spread + weapon_bloom * BLOOM_SPREAD_SCALE, MIN_SPREAD, MAX_SPREAD)
	current_spread = lerpf(current_spread, target_spread, 1.0 - exp(-SPREAD_SMOOTH_SPEED * delta))
	target_alpha = 0.0 if is_aiming else 1.0
	current_alpha = lerpf(current_alpha, target_alpha, 1.0 - exp(-AIM_FADE_SPEED * delta))
	if current_alpha < 0.01 and target_alpha == 0.0:
		current_alpha = 0.0
	modulate.a = current_alpha
	_update_crosshair_positions()


func _on_player_velocity_changed(velocity: Vector3) -> void:
	# Calculate horizontal velocity magnitude
	var horizontal_velocity = Vector2(velocity.x, velocity.z).length()
	
	# Map velocity to spread (0-10 units -> BASE to MAX spread)
	var velocity_factor = clamp(horizontal_velocity / 10.0, 0.0, 1.0)
	velocity_spread = lerp(BASE_SPREAD, MAX_SPREAD, velocity_factor)


func _on_weapon_bloom_changed(bloom: float) -> void:
	weapon_bloom = maxf(weapon_bloom, bloom)


func _update_crosshair_positions() -> void:
	var bounds := size
	if bounds.x <= 0.0 or bounds.y <= 0.0:
		bounds = get_viewport_rect().size
	var center_x = bounds.x / 2.0
	var center_y = bounds.y / 2.0
	
	# Top line
	crosshair_top.position = Vector2(center_x - LINE_WIDTH / 2.0, center_y - current_spread - LINE_LENGTH)
	crosshair_top.size = Vector2(LINE_WIDTH, LINE_LENGTH)
	
	# Bottom line
	crosshair_bottom.position = Vector2(center_x - LINE_WIDTH / 2.0, center_y + current_spread)
	crosshair_bottom.size = Vector2(LINE_WIDTH, LINE_LENGTH)
	
	# Left line
	crosshair_left.position = Vector2(center_x - current_spread - LINE_LENGTH, center_y - LINE_WIDTH / 2.0)
	crosshair_left.size = Vector2(LINE_LENGTH, LINE_WIDTH)
	
	# Right line
	crosshair_right.position = Vector2(center_x + current_spread, center_y - LINE_WIDTH / 2.0)
	crosshair_right.size = Vector2(LINE_LENGTH, LINE_WIDTH)
	
	# Center dot
	crosshair_center.position = Vector2(center_x - CENTER_DOT_SIZE / 2.0, center_y - CENTER_DOT_SIZE / 2.0)
	crosshair_center.size = Vector2(CENTER_DOT_SIZE, CENTER_DOT_SIZE)


func _on_aim_mode_changed(aim_mode: bool) -> void:
	is_aiming = aim_mode
