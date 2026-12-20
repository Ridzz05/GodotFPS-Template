extends Node

const WeaponScript := preload("res://common/weapon/weapon.gd")
const PlayerScript := preload("res://player/player.gd")
const WeaponsManagerScript := preload("res://common/managers/weapons_manager.gd")
const HudScript := preload("res://common/hud/hud.gd")
const BarrelScript := preload("res://world/interactive_items/exploding_barrel.gd")

var failures: int = 0


func _ready() -> void:
	await get_tree().process_frame
	await _run_tests()
	get_tree().quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: %s" % message)


func _run_tests() -> void:
	_test_recoil()
	_test_bloom()
	_test_jump_window()
	_test_spawn_pruning()
	_test_settings_and_buses()
	_test_hud_and_ammo()
	_test_skeleton_pose_restore()
	_test_barrel_falloff()
	_test_weapon_selection()
	_test_player_recoil_and_respawn()
	await _test_audio()
	if failures == 0:
		print("FPS_STANDARDS_TESTS_OK")
	else:
		print("FPS_STANDARDS_TESTS_FAILED: ", failures)


func _test_recoil() -> void:
	var kick := Vector2(0.4, 0.5)
	var first := WeaponScript.recoil_step(0, kick, 5.0, false)
	_check(is_equal_approx(first.x, 0.24), "recoil first yaw")
	_check(is_equal_approx(first.y, 0.5), "recoil first pitch")

	var second := WeaponScript.recoil_step(1, kick, 5.0, false)
	_check(is_equal_approx(second.x, -0.36), "recoil rotating yaw pattern")
	_check(is_equal_approx(second.y, 0.6), "recoil pitch grows with shot index")

	var capped := WeaponScript.recoil_step(60, kick, 5.0, false)
	_check(is_equal_approx(capped.y, 5.0), "recoil pitch cap")

	var aimed := WeaponScript.recoil_step(0, kick, 5.0, true)
	_check(is_equal_approx(aimed.x, 0.156), "aimed recoil yaw scale")
	_check(is_equal_approx(aimed.y, 0.325), "aimed recoil pitch scale")


func _test_bloom() -> void:
	_check(is_equal_approx(WeaponScript.next_bloom(1.0, 0.5, 3.0), 1.5), "bloom increments")
	_check(is_equal_approx(WeaponScript.next_bloom(2.8, 0.5, 3.0), 3.0), "bloom cap")
	_check(is_equal_approx(WeaponScript.decayed_bloom(2.0, 0.1, 6.0), 1.4), "bloom decays linearly")
	_check(is_equal_approx(WeaponScript.decayed_bloom(1.0, 0.25, 6.0), 0.0), "bloom decay floor")
	_check(is_equal_approx(WeaponScript.decayed_bloom(2.0, -1.0, 6.0), 2.0), "bloom ignores negative elapsed time")


func _test_jump_window() -> void:
	_check(PlayerScript.should_jump(true, 0.0, 0.1), "grounded with buffered jump")
	_check(PlayerScript.should_jump(false, 0.05, 0.1), "coyote jump after leaving ledge")
	_check(PlayerScript.should_jump(true, 0.0, 0.05), "buffered jump on floor")
	_check(not PlayerScript.should_jump(false, 0.0, 0.1), "no jump without floor or coyote time")
	_check(not PlayerScript.should_jump(true, 0.0, 0.0), "no jump without buffer")
	_check(not PlayerScript.should_jump(false, 0.05, 0.0), "no air jump without buffer")


func _test_spawn_pruning() -> void:
	var test_group: StringName = &"test_prune_group"
	var nodes: Array[Node] = []
	for i in range(3):
		var node := Node.new()
		get_tree().root.add_child(node)
		node.add_to_group(test_group)
		nodes.append(node)

	WeaponScript.prune_spawn_group(get_tree(), test_group, 3)
	_check(get_tree().get_nodes_in_group(test_group).size() == 2, "spawn group picks up count")
	_check(not nodes[0].is_in_group(test_group), "oldest spawn removed from group")
	_check(nodes[0].is_queued_for_deletion(), "oldest spawn queued for deletion")
	_check(nodes[1].is_in_group(test_group), "newer spawn kept")

	WeaponScript.prune_spawn_group(get_tree(), test_group, 3)
	_check(get_tree().get_nodes_in_group(test_group).size() == 2, "spawn group under cap untouched")

	for node in nodes:
		node.remove_from_group(test_group)
		node.queue_free()


func _test_settings_and_buses() -> void:
	_check(get_node_or_null("/root/Global") != null, "Global autoload exists")
	for bus_name in ["Music", "SFX", "UI"]:
		_check(AudioServer.get_bus_index(bus_name) >= 0, "audio bus exists: %s" % bus_name)

	Global.set_mouse_sensitivity(0.01)
	_check(is_equal_approx(Global.mouse_sensitivity, Global.MIN_SENSITIVITY), "sensitivity minimum clamp")
	Global.set_mouse_sensitivity(99.0)
	_check(is_equal_approx(Global.mouse_sensitivity, Global.MAX_SENSITIVITY), "sensitivity maximum clamp")

	Global.set_base_fov(10.0)
	_check(is_equal_approx(Global.base_fov, Global.MIN_FOV), "FOV minimum clamp")
	Global.set_base_fov(200.0)
	_check(is_equal_approx(Global.base_fov, Global.MAX_FOV), "FOV maximum clamp")

	Global.set_camera_shake_scale(-1.0)
	_check(is_equal_approx(Global.camera_shake_scale, 0.0), "camera shake minimum clamp")
	Global.set_camera_shake_scale(9.0)
	_check(is_equal_approx(Global.camera_shake_scale, Global.MAX_SHAKE_SCALE), "camera shake maximum clamp")

	Global.set_master_volume(0.0)
	_check(AudioServer.is_bus_mute(0), "zero volume mutes master bus")
	Global.set_master_volume(0.5)
	_check(not AudioServer.is_bus_mute(0), "positive volume unmutes master bus")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.5)), "master volume maps through linear_to_db")


func _test_hud_and_ammo() -> void:
	_check(HudScript.format_ammo(true, -1, -1) == "MELEE", "melee HUD hides ammo counts")
	_check(HudScript.format_ammo(false, 100, 200) == "AMMO: 100/200", "ranged HUD shows mag and reserve")
	_check(HudScript.format_ammo(false, 40, -1) == "AMMO: 40/∞", "infinite reserve HUD format preserved")
	var bullets = get_node_or_null("/root/Bullets")
	_check(bullets != null, "Bullets autoload exists")
	if bullets != null:
		var lmg_ammo: Dictionary = bullets.ammo_inventory.get(5, {})
		_check(lmg_ammo.get("current", 0) == 200 and lmg_ammo.get("max", 0) == 400, "LMG reserve inventory sensible")


func _test_skeleton_pose_restore() -> void:
	for scene_path in ["res://weapons/lmg.tscn", "res://weapons/assualt_burst.tscn"]:
		var weapon = load(scene_path).instantiate()
		add_child(weapon)
		var skel: Skeleton3D = weapon._skeleton
		_check(skel != null, "skeleton available: %s" % scene_path)
		if skel != null:
			var expected_pos := skel.get_bone_pose_position(32)
			var expected_rot := skel.get_bone_pose_rotation(32)
			var expected_scale := skel.get_bone_pose_scale(32)
			_check(expected_scale.is_equal_approx(Vector3.ONE), "left holder bone not collapsed: %s" % scene_path)
			skel.reset_bone_poses()
			weapon._reset_skeleton_pose()
			_check(skel.get_bone_pose_position(32).is_equal_approx(expected_pos), "skeleton restores snapshot position: %s" % scene_path)
			_check(skel.get_bone_pose_rotation(32).is_equal_approx(expected_rot), "skeleton restores snapshot rotation: %s" % scene_path)
			_check(skel.get_bone_pose_scale(32).is_equal_approx(expected_scale), "skeleton restores snapshot scale: %s" % scene_path)
		remove_child(weapon)
		weapon.free()


func _test_barrel_falloff() -> void:
	_check(is_equal_approx(BarrelScript.compute_falloff(0.0, 3.0), 1.0), "barrel blast full damage at center")
	_check(is_equal_approx(BarrelScript.compute_falloff(3.0, 3.0), BarrelScript.MIN_DAMAGE_FRACTION), "barrel blast edge floor")
	_check(is_equal_approx(BarrelScript.compute_falloff(1.5, 3.0), 0.625), "barrel blast midpoint falloff")
	_check(is_equal_approx(BarrelScript.compute_falloff(99.0, 3.0), BarrelScript.MIN_DAMAGE_FRACTION), "barrel blast falloff clamped")
	_check(is_equal_approx(BarrelScript.compute_falloff(1.0, 0.0), 1.0), "degenerate barrel radius safe")


func _test_player_recoil_and_respawn() -> void:
	var capped := PlayerScript.clamp_recoil(Vector2(3.5, 7.5), Vector2(2.0, 2.0), 8.0, 4.0)
	_check(is_equal_approx(capped.x, 4.0), "camera recoil yaw cap")
	_check(is_equal_approx(capped.y, 8.0), "camera recoil pitch cap")
	var floored := PlayerScript.clamp_recoil(Vector2(0.0, 1.0), Vector2(0.0, -5.0), 8.0, 4.0)
	_check(is_equal_approx(floored.y, 0.0), "camera recoil cannot pitch below horizon")

	var player = (load("res://player/player.tscn") as PackedScene).instantiate()
	add_child(player)
	player.set_physics_process(false)
	var spawn_origin: Vector3 = player.global_position
	var spawn_yaw: float = player.camera_pivot.rotation.y
	var spawn_pitch: float = player.camera_holder.rotation.x

	player.camera_pivot.rotate_y(0.25)
	player.camera_holder.rotation.x = 0.15
	var before_kick_yaw: float = player.camera_pivot.rotation.y
	var before_kick_pitch: float = player.camera_holder.rotation.x
	player._on_weapon_recoil(Vector2(100.0, 100.0))
	_check(is_equal_approx(player.recoil_applied.x, PlayerScript.MAX_RECOIL_YAW_DEG), "player recoil yaw clamps")
	_check(is_equal_approx(player.recoil_applied.y, PlayerScript.MAX_RECOIL_PITCH_DEG), "player recoil pitch clamps")
	player._update_recoil(0.05)
	_check(is_equal_approx(player.recoil_applied.y, PlayerScript.MAX_RECOIL_PITCH_DEG), "recoil holds during recovery delay")
	player._update_recoil(0.1)
	player._update_recoil(1.0)
	_check(player.recoil_applied.is_zero_approx(), "recoil recovers to zero")
	_check(absf(angle_difference(player.camera_pivot.rotation.y, before_kick_yaw)) < 0.001, "recoil recovery restores yaw")
	_check(is_equal_approx(player.camera_holder.rotation.x, before_kick_pitch), "recoil recovery restores pitch")

	player.get_damage(1000.0, Vector3.ZERO, true)
	_check(not player.is_alive, "lethal damage marks player dead")
	_check(player.respawn_timer > 0.0, "death arms respawn timer")
	player._respawn()
	_check(player.is_alive, "respawn restores alive state")
	_check(is_equal_approx(player.current_health, player.MAX_HEALTH), "respawn restores full health")
	_check(player.global_position.is_equal_approx(spawn_origin), "respawn restores spawn position")
	_check(absf(angle_difference(player.camera_pivot.rotation.y, spawn_yaw)) < 0.001, "respawn restores camera yaw")
	_check(is_equal_approx(player.camera_holder.rotation.x, spawn_pitch), "respawn restores camera pitch")

	if Global.player == player:
		Global.player = null
	remove_child(player)
	player.free()


func _test_weapon_selection() -> void:
	var expected_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
	for i in range(expected_keys.size()):
		var action := "weapon_select_%d" % (i + 1)
		_check(InputMap.has_action(action), "input action exists: %s" % action)
		var bound := false
		if InputMap.has_action(action):
			for event in InputMap.action_get_events(action):
				if event is InputEventKey and (event.physical_keycode == expected_keys[i] or event.keycode == expected_keys[i]):
					bound = true
		_check(bound, "input action key binding: %s" % action)

	var manager = WeaponsManagerScript.new()
	var weapon_nodes: Array[Node3D] = []
	var node_names := ["Knife", "Pistol", "AssualtRifle", "AssualtBurstRifle", "LMG"]
	var expected_names := ["Knife", "Pistol", "Assault Rifle", "Assault Burst Rifle", "LMG"]
	for node_name in node_names:
		var node := Node3D.new()
		node.name = node_name
		weapon_nodes.append(node)
	manager.weapons_array = weapon_nodes
	for i in range(expected_names.size()):
		_check(manager.get_weapon_display_name(i) == expected_names[i], "weapon display name slot %d" % (i + 1))

	manager.current_weapon_index = 2
	_check(manager.get_weapon_display_name() == "Assault Rifle", "weapon display name defaults to active slot")
	_check(manager.get_weapon_display_name(5) == "", "weapon display name rejects out-of-range slot")

	manager.current_weapon_index = 0
	manager.select_weapon(-1)
	manager.select_weapon(5)
	manager.select_weapon(0)
	_check(manager.current_weapon_index == 0, "select_weapon keeps active slot on invalid or same slot")
	_check(not manager.is_switching, "select_weapon same-slot no-op does not start switch")

	var names := ["Knife", "Pistol", "Assault Rifle", "Assault Burst Rifle", "LMG"]
	var selector_text: String = HudScript.format_weapon_selector(1, names)
	var lines := selector_text.split("\n")
	_check(lines.size() == 5, "weapon selector shows five slots")
	_check(lines[0] == "  [1] Knife", "weapon selector marks inactive slot")
	_check(lines[1] == "> [2] Pistol", "weapon selector marks active slot")
	_check(lines[4] == "  [5] LMG", "weapon selector shows final slot")
	_check(HudScript.format_weapon_selector(0, names).begins_with("> [1] Knife"), "weapon selector initial Knife active")

	manager.free()
	for node in weapon_nodes:
		node.free()


func _test_audio() -> void:
	var cases := [
		["res://weapons/knife.tscn", -0.5, true],
		["res://weapons/pistol.tscn", 0.0, false],
		["res://weapons/assualt_rifle.tscn", -1.5, false],
		["res://weapons/assualt_burst.tscn", -2.0, false],
		["res://weapons/lmg.tscn", -3.5, false],
	]
	for audio_case in cases:
		var scene_path: String = audio_case[0]
		var expected_volume: float = audio_case[1]
		var is_melee: bool = audio_case[2]
		var weapon = load(scene_path).instantiate()
		add_child(weapon)

		var firing: AudioStreamPlayer3D = weapon.firing_sfx
		_check(firing != null, "firing sfx wired: %s" % scene_path)
		if firing != null:
			_check(firing.bus == &"SFX", "firing sfx bus: %s" % scene_path)
			_check(is_equal_approx(firing.max_distance, 80.0), "firing max distance: %s" % scene_path)
			_check(firing.max_polyphony >= 3, "firing polyphony: %s" % scene_path)
			_check(is_equal_approx(firing.volume_db, expected_volume), "weapon loudness distinct: %s" % scene_path)
			_check(weapon.firing_streams.size() >= 2, "two firing variants exported: %s" % scene_path)
			for stream in weapon.firing_streams:
				_check(stream != null, "firing variant loaded: %s" % scene_path)
			_check(weapon._firing_pool.size() == WeaponScript.FIRE_VOICE_POOL_SIZE, "firing voice pool created: %s" % scene_path)
			var randomizer := firing.stream as AudioStreamRandomizer
			_check(randomizer != null, "firing stream is randomizer: %s" % scene_path)
			if randomizer != null:
				_check(randomizer.streams_count == weapon.firing_streams.size(), "randomizer uses variants: %s" % scene_path)
				_check(randomizer.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, "firing no immediate repeats: %s" % scene_path)
				_check(randomizer.random_pitch >= 1.03 and randomizer.random_pitch <= 1.06, "firing pitch variation: %s" % scene_path)
				_check(is_equal_approx(randomizer.random_pitch, WeaponScript.FIRE_PITCH_VARIATION), "firing pitch matches configured variation: %s" % scene_path)
				_check(randomizer.random_volume_offset_db >= 1.0 and randomizer.random_volume_offset_db <= 2.0, "firing volume variation: %s" % scene_path)

		for cue_name in ["mag_out_sfx", "mag_in_sfx", "bolt_sfx", "empty_mag_sfx"]:
			var cue: AudioStreamPlayer3D = weapon.get(cue_name)
			_check(cue != null and cue.stream != null, "reload/empty cue wired: %s %s" % [scene_path, cue_name])
			if cue != null:
				_check(cue.bus == &"SFX", "cue sfx bus: %s %s" % [scene_path, cue_name])
				_check(is_equal_approx(cue.max_distance, 20.0), "cue max distance: %s %s" % [scene_path, cue_name])

		if is_melee:
			weapon.current_mag = weapon.mag_capacity
			weapon.start_reload()
			_check(not weapon.is_reloading, "melee reload rejected: %s" % scene_path)
		else:
			if scene_path.ends_with("lmg.tscn"):
				_check(is_equal_approx(weapon.reload_time, 4.0), "lmg reload duration")
				_check(weapon.mag_capacity == 100, "lmg magazine capacity")
			else:
				_check(weapon.reload_time >= 1.3 and weapon.reload_time <= 2.5, "ranged reload duration: %s" % scene_path)

			weapon.current_mag = weapon.mag_capacity - 1
			weapon.start_reload()
			_check(weapon.is_reloading, "tactical reload starts: %s" % scene_path)
			_check(not weapon._reload_started_empty, "tactical reload not empty: %s" % scene_path)
			_check(weapon.reload_timer.wait_time == weapon.reload_time, "reload timer matches duration: %s" % scene_path)
			_check(weapon.mag_out_sfx.playing, "mag out cue plays: %s" % scene_path)
			_check(weapon.mag_out_sfx.pitch_scale >= 0.91 and weapon.mag_out_sfx.pitch_scale <= 1.16, "mag out pitch range: %s" % scene_path)

			var reload_clip: Animation = null
			if weapon.animation_player != null:
				reload_clip = weapon.animation_player.get_animation(StringName(weapon.animation_reload))
			_check(reload_clip != null, "reload animation clip exists: %s" % scene_path)
			if reload_clip != null:
				_check(weapon.animation_player.current_animation == StringName(weapon.animation_reload), "reload animation plays: %s" % scene_path)
				var expected_speed := WeaponScript.reload_animation_speed(reload_clip.length, weapon.reload_time)
				_check(is_equal_approx(weapon.animation_player.get_playing_speed(), expected_speed), "reload animation speed matches timer: %s" % scene_path)

			weapon._update_reload_sfx(0.29 * weapon.reload_time)
			_check(not weapon._reload_mag_in_played, "mag in waits for staged progress: %s" % scene_path)
			weapon._update_reload_sfx(0.02 * weapon.reload_time)
			_check(weapon._reload_mag_in_played, "mag in cue plays at stage: %s" % scene_path)
			_check(weapon.mag_in_sfx.playing, "mag in player active: %s" % scene_path)
			_check(weapon.mag_in_sfx.pitch_scale >= 0.91 and weapon.mag_in_sfx.pitch_scale <= 1.16, "mag in pitch range: %s" % scene_path)
			weapon._update_reload_sfx(0.25 * weapon.reload_time)
			_check(not weapon._reload_bolt_played, "tactical reload skips bolt cue: %s" % scene_path)
			_check(not weapon.bolt_sfx.playing, "bolt player silent on tactical reload: %s" % scene_path)

			weapon.reload_timer.stop()
			weapon.is_reloading = false
			weapon._reset_reload_cue_state(true)
			weapon.current_mag = 0
			weapon.start_reload()
			_check(weapon.is_reloading and weapon._reload_started_empty, "empty reload starts: %s" % scene_path)
			_check(weapon.reload_timer.wait_time == weapon.reload_time, "empty reload timer duration: %s" % scene_path)
			weapon._update_reload_sfx(0.31 * weapon.reload_time)
			weapon._update_reload_sfx(0.22 * weapon.reload_time)
			_check(weapon._reload_mag_in_played and weapon._reload_bolt_played, "empty reload plays bolt cue: %s" % scene_path)
			_check(weapon.bolt_sfx.playing, "bolt player active on empty reload: %s" % scene_path)
			_check(weapon.bolt_sfx.pitch_scale >= 0.91 and weapon.bolt_sfx.pitch_scale <= 1.16, "bolt pitch range: %s" % scene_path)

			weapon.current_mag = 3
			weapon.deactivate()
			weapon.activate(false)
			_check(weapon.current_mag == 3, "slot ammo persists across activate/deactivate: %s" % scene_path)

		weapon.reload_timer.stop()
		remove_child(weapon)
		weapon.free()

	await _test_switch_sfx()


func _test_switch_sfx() -> void:
	var player_scene := load("res://player/player.tscn") as PackedScene
	var player = player_scene.instantiate()
	add_child(player)
	player.set_physics_process(false)
	var manager = player.get_node("WeaponsManager")
	var switch_player: AudioStreamPlayer = manager.switch_sfx
	_check(switch_player != null, "weapons manager switch sfx wired")
	if switch_player != null:
		_check(switch_player.stream != null and switch_player.stream.resource_path.ends_with("switch_weapon.wav"), "switch sfx stream assigned")
		_check(switch_player.bus == &"SFX", "switch sfx uses SFX bus")
		_check(not switch_player.playing, "switch sfx idle before switching")
		_check(manager.weapons_array.size() == 5, "switch test has five weapon slots")

		var next_weapon = manager.weapons_array[1]
		next_weapon.current_mag = 3
		var selected := [false]
		var on_selected := func(_index: int, _weapon_name: String) -> void:
			selected[0] = true
		Global.weapon_selected.connect(on_selected)
		manager.switch_weapon(1)
		_check(manager.is_switching, "weapon switch starts")
		_check(not next_weapon.visible, "new weapon not equipped immediately")
		_check(not switch_player.playing, "switch sfx waits for equip timing")

		var waited := 0.0
		while not selected[0] and waited < 1.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		Global.weapon_selected.disconnect(on_selected)
		_check(selected[0], "weapon equip callback fires")
		_check(next_weapon.visible, "new weapon activates at equip callback")
		_check(next_weapon.current_mag == 3, "slot ammo persists across weapon switch")
		_check(switch_player.playing, "switch sfx plays at equip timing")

		waited = 0.0
		while manager.is_switching and waited < 1.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		_check(not manager.is_switching, "weapon switch completes")

		waited = 0.0
		while switch_player.playing and waited < 1.0:
			await get_tree().process_frame
			waited += get_process_delta_time()

	if switch_player != null and switch_player.playing:
		switch_player.stop()
	if Global.player == player:
		Global.player = null
	remove_child(player)
	player.free()
	await get_tree().create_timer(0.1).timeout
