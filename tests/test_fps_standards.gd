extends Node

const WeaponScript := preload("res://common/weapon/weapon.gd")
const PlayerScript := preload("res://player/player.gd")

var failures: int = 0


func _ready() -> void:
	await get_tree().process_frame
	_run_tests()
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
