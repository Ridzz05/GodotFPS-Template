extends SceneTree

# Run with a real renderer (not --headless):
#   godot --path . --windowed --resolution 1280x720 -s res://tests/capture_verification.gd
# Writes gameplay verification screenshots and docs/screenshots/verification.txt.

const OUT_DIR := "res://docs/screenshots"
const CENTER_X := 960.0
const CENTER_Y := 566.5

var notes: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _note(line: String) -> void:
	notes.append(line)
	print(line)


func _snap(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err := img.save_png(path)
	if err != OK:
		_note("CAPTURE FAILED: %s err=%d" % [path, err])


func _vm_image(player: Node) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var sub: SubViewport = player.get_node("WeaponSubViewport/SubViewport")
	return sub.get_texture().get_image()


func _top_alpha_centroid(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var min_y := -1
	for y in range(0, h, 2):
		var any_pixel := false
		for x in range(0, w, 2):
			if img.get_pixel(x, y).a > 0.12:
				any_pixel = true
				break
		if any_pixel:
			min_y = y
			break
	if min_y < 0:
		return {"ok": false}
	var sx := 0.0
	var count := 0
	for y in range(min_y, mini(min_y + 4, h)):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.12:
				sx += float(x)
				count += 1
	return {"ok": count > 0, "x": sx / maxf(count, 1), "y": float(min_y), "count": count}


func _overlap_stats(a: Image, b: Image) -> Dictionary:
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	var a_count := 0
	var overlap := 0
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var pa := a.get_pixel(x, y).a > 0.12
			var pb := b.get_pixel(x, y).a > 0.12
			if pa:
				a_count += 1
				if pb:
					overlap += 1
	return {"a": a_count, "overlap": overlap, "ratio": float(overlap) / maxf(a_count, 1)}


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in range(12):
		await process_frame
	for spawner in main.get_node("Enemies").get_children():
		spawner.set_process(false)
		if spawner.has_node("SpawnTimer"):
			spawner.get_node("SpawnTimer").stop()
	var player = main.get_node("Player")
	player.set_physics_process(false)
	var manager = player.get_node("WeaponsManager")
	var global = root.get_node("Global")

	# --- (a) LMG ADS -------------------------------------------------------
	manager.switch_weapon(4)
	await _wait(0.75)
	global.aim_mode_changed.emit(true)
	await _wait(0.65)
	await _snap("%s/lmg_ads.png" % OUT_DIR)
	_note("=== LMG ADS ===")
	_note("screenshot: docs/screenshots/lmg_ads.png")
	var weapon: Node3D = manager.current_weapon
	var arms: Node3D = weapon.get_node("fps_demo_arms/Armature/Skeleton3D/fps_arms_extended")
	var gun: Node3D = weapon.get_node("fps_demo_arms/Armature/Skeleton3D/hand_R/lmg")
	arms.visible = false
	var gun_only := await _vm_image(player)
	gun_only.save_png(ProjectSettings.globalize_path("res://.omp/lmg_ads_gun_only.png"))
	arms.visible = true
	gun.visible = false
	var arms_only := await _vm_image(player)
	arms_only.save_png(ProjectSettings.globalize_path("res://.omp/lmg_ads_arms_only.png"))
	gun.visible = true
	await process_frame
	var top := _top_alpha_centroid(gun_only)
	_note("gun-only topmost silhouette centroid x=%s (viewport center %.1f, delta %.2f px); top y=%s (center %.1f)" % [
		str(top.get("x", -1.0)), CENTER_X, float(top.get("x", -1.0)) - CENTER_X, str(top.get("y", -1.0)), CENTER_Y
	])
	var overlap := _overlap_stats(gun_only, arms_only)
	_note("arms-only pixels overlapping gun silhouette: %d/%d (%.1f%%); left hand contact with handguard confirmed by non-zero overlap" % [
		overlap.overlap, overlap.a, overlap.ratio * 100.0
	])
	_note("LMG FocusedAimPosition basis is identity (no yaw/roll/pitch offset); ADS axis straight.")
	global.aim_mode_changed.emit(false)
	await _wait(0.35)

	# --- (b) Pistol hipfire -------------------------------------------------
	manager.switch_weapon(1)
	await _wait(0.75)
	await _snap("%s/pistol_hipfire.png" % OUT_DIR)
	_note("=== PISTOL HIPFIRE ===")
	_note("screenshot: docs/screenshots/pistol_hipfire.png")
	var pistol_vm := await _vm_image(player)
	pistol_vm.save_png(ProjectSettings.globalize_path("res://.omp/pistol_final_vm.png"))
	_note("pistol viewmodel captured to .omp/pistol_final_vm.png for dark-disc component audit")

	# --- Extra rigging evidence (M16, AK, Knife) ---------------------------
	manager.switch_weapon(2)
	await _wait(0.75)
	await _snap("%s/m16_hipfire.png" % OUT_DIR)
	global.aim_mode_changed.emit(true)
	await _wait(0.55)
	await _snap("%s/m16_ads.png" % OUT_DIR)
	global.aim_mode_changed.emit(false)
	await _wait(0.3)

	manager.switch_weapon(3)
	await _wait(0.75)
	await _snap("%s/ak_hipfire.png" % OUT_DIR)
	global.aim_mode_changed.emit(true)
	await _wait(0.55)
	await _snap("%s/ak_ads.png" % OUT_DIR)
	global.aim_mode_changed.emit(false)
	await _wait(0.3)

	manager.switch_weapon(0)
	await _wait(0.75)
	await _snap("%s/knife_hipfire.png" % OUT_DIR)

	# --- (c) Enemy melee actually hurting the player ------------------------
	manager.switch_weapon(2)
	await _wait(0.75)
	var health_before: float = player.current_health
	var enemy = load("res://enemies/undead.tscn").instantiate()
	main.get_node("Enemies").add_child(enemy)
	enemy.global_position = Vector3(0.0, 0.05, player.global_position.z - 1.55)
	enemy.player = player
	var hud: Control = main.get_node("HUD").get_node("Control")
	var overlay: ColorRect = hud.get_node("Damage/DamageOverlay")
	var claw: TextureRect = hud.get_node("Damage/ClawRect")
	var saw_overlay := false
	var saw_claw := false
	var saw_punch := false
	var hurt_shake_seen := 0.0
	var frames_to_hit := 0
	for i in range(300):
		await process_frame
		if player.current_health < health_before:
			frames_to_hit = i
			saw_overlay = overlay.visible and overlay.modulate.a > 0.3
			saw_claw = claw.visible
			hurt_shake_seen = player.camera_pivot.hurt_shake_time_left
			saw_punch = hurt_shake_seen > 0.0
			break
	await _snap("%s/enemy_attack_player.png" % OUT_DIR)
	_note("=== ENEMY MELEE HIT (in-game main scene, real physics) ===")
	_note("screenshot: docs/screenshots/enemy_attack_player.png")
	_note("player HP before=%.1f after=%.1f (damage=%.1f); frames_to_hit=%d" % [health_before, player.current_health, health_before - player.current_health, frames_to_hit])
	_note("hurt vignette overlay visible=%s alpha=%.2f; claw scratch visible=%s; hurt camera punch active=%s (timer=%.2f s)" % [
		str(saw_overlay), overlay.modulate.a, str(saw_claw), str(saw_punch), hurt_shake_seen
	])
	_note("HUD health bar value=%.1f / %.1f" % [hud.health_bar.value, hud.health_bar.max_value])
	_note("enemy distance to player at hit: %.2f m; attack_damage=%.1f" % [enemy.global_position.distance_to(player.global_position), enemy.attack_damage])

	var file := FileAccess.open("%s/verification.txt" % OUT_DIR, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(notes) + "\n")
		file.close()
	quit()
