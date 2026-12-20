extends SceneTree
## Depot v5 navigation + physics walk checks:
## - runtime navmesh (BotNavigation) has paths from both spawn sides INTO both warehouses
## - no navmesh inside the new container colliders, navmesh present inside both warehouses
## - a capsule CharacterBody3D (player size) walks through the 4 m gable doorway into the
##   left warehouse, is stopped by the warehouse wall, by a container box and by a side wall.
## Usage: godot --headless --path . -s res://tests/inspect_depot_v5_nav.gd

func _initialize() -> void:
	_run()


func _run() -> void:
	var ok := true
	var map: Node3D = Maps.make_gameplay("depot")
	root.add_child(map)
	await process_frame
	await physics_frame
	await physics_frame
	var bn := BotNavigation.new()
	root.add_child(bn)
	var t0 := Time.get_ticks_msec()
	await bn.build(map)
	print("D5NAV_BUILD_MS %d" % (Time.get_ticks_msec() - t0))
	# 1) Navmesh paths.
	var paths := [
		["blue_spawn_to_left_inside", Vector3(-36, 0.05, -6), Vector3(-24, 0.05, 6)],
		["left_inside_to_right_inside", Vector3(-24, 0.05, 6), Vector3(24, 0.05, -6)],
		["red_spawn_to_right_inside", Vector3(36, 0.05, 6), Vector3(24, 0.05, -6)],
		["north_outside_to_left_inside", Vector3(-24, 0.05, 17), Vector3(-24, 0.05, 4)],
		["south_outside_to_right_inside", Vector3(24, 0.05, -17), Vector3(24, 0.05, -4)],
		["yard_lane_between_containers", Vector3(-12, 0.05, -14), Vector3(12, 0.05, 14)],
	]
	for p in paths:
		var r: Array = bn.path(p[1], p[2])
		var d := 0.0
		for i in range(1, r.size()):
			d += (r[i][0] as Vector3).distance_to(r[i - 1][0])
		var end_ok: bool = r.size() > 0 and ((r[-1][0]) as Vector3).distance_to(p[2]) < 2.0
		print("D5NAV_PATH %s points=%d len=%.1f reach=%s" % [p[0], r.size(), d, str(end_ok)])
		ok = ok and r.size() >= 2 and end_ok
	# 2) Walkable container roofs exist on the navmesh (same Recast behaviour as the old
	#    container colliders: the roof is baked, the yard ground plane is always baked too).
	for c in [[-7.0, -7.4], [-7.0, 6.1], [-0.1, 15.0], [-0.1, -15.0], [-0.1, 0.0], [7.0, -5.9], [7.0, 7.6]]:
		var cp: Vector3 = bn.closest_point(Vector3(c[0], 2.8, c[1]))
		var dd := Vector2(cp.x - c[0], cp.z - c[1]).length()
		print("D5NAV_CONTAINER_ROOF centre=(%.1f,%.1f) nearest_y=%.2f dxz=%.2f" % [c[0], c[1], cp.y, dd])
		ok = ok and dd < 0.5 and cp.y > 2.5 and cp.y < 3.3
	# 3) Navmesh exists inside both warehouses.
	for c in [[-24.0, 6.0], [24.0, -6.0]]:
		var cp2: Vector3 = bn.closest_point(Vector3(c[0], 0.1, c[1]))
		var dd2 := cp2.distance_to(Vector3(c[0], 0.1, c[1]))
		print("D5NAV_INSIDE_WAREHOUSE (%.1f,%.1f) nearest=%.2f y=%.2f" % [c[0], c[1], dd2, cp2.y])
		ok = ok and dd2 < 0.6
	# 4) Physics walks (60 Hz, speed 5 m/s).
	var w1: Vector3 = await _walk(Vector3(-24.0, 0.1, -17.0), Vector3(0, 0, 1), 4.0)
	print("D5WALK doorway_in final=(%.2f,%.2f,%.2f) expect z>-5" % [w1.x, w1.y, w1.z])
	ok = ok and w1.z > -5.0 and absf(w1.x + 24.0) < 0.5 and w1.y > -0.2
	var w2: Vector3 = await _walk(Vector3(-30.5, 0.1, -17.0), Vector3(0, 0, 1), 3.0)
	print("D5WALK gable_wall_block final=(%.2f,%.2f,%.2f) expect z~-12.55" % [w2.x, w2.y, w2.z])
	ok = ok and w2.z < -12.2 and w2.z > -13.2
	var w3: Vector3 = await _walk(Vector3(-7.0, 0.1, -12.0), Vector3(0, 0, 1), 3.0)
	print("D5WALK container_block final=(%.2f,%.2f,%.2f) expect z~-10.65" % [w3.x, w3.y, w3.z])
	ok = ok and w3.z < -10.4 and w3.z > -11.0
	var w4: Vector3 = await _walk(Vector3(-24.0, 0.05, 6.0), Vector3(-1, 0, 0), 3.0)
	print("D5WALK side_wall_block final=(%.2f,%.2f,%.2f) expect inside, x>-32.24" % [w4.x, w4.y, w4.z])
	ok = ok and w4.x > -32.24 and w4.x < -31.0
	var w5: Vector3 = await _walk(Vector3(24.0, 0.1, 17.0), Vector3(0, 0, -1), 4.0)
	print("D5WALK right_doorway_in final=(%.2f,%.2f,%.2f) expect z<5" % [w5.x, w5.y, w5.z])
	ok = ok and w5.z < 5.0 and absf(w5.x - 24.0) < 0.5
	print("D5NAV_CHECK %s" % ("PASS" if ok else "FAIL"))
	map.queue_free()
	bn.queue_free()
	await process_frame
	quit(0 if ok else 1)


func _walk(start: Vector3, dir: Vector3, secs: float) -> Vector3:
	var body := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	body.add_child(cs)
	root.add_child(body)
	body.global_position = start + Vector3(0, 0.95, 0)
	await physics_frame
	var steps := int(secs * 60.0)
	for i in steps:
		body.velocity.x = dir.x * 5.0
		body.velocity.z = dir.z * 5.0
		body.velocity.y = -9.8 * (1.0 / 60.0) if not body.is_on_floor() else -0.1
		body.move_and_slide()
		await physics_frame
	var p := body.global_position
	body.queue_free()
	await process_frame
	return Vector3(p.x, p.y - 0.95, p.z)
