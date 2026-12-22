extends SceneTree
## Headless check of the collision system: capsule-vs-capsule fighters, walls
## and floors, swept projectiles, grenade bounces and blast cover.
## Usage: godot --headless --path projects/hotzone -s res://tests/collision_check.gd

const MOVEMENT: MovementConfig = preload("res://data/movement.tres")
const RIFLE: WeaponData = preload("res://data/weapons/ak47.tres")
const FRAG: WeaponData = preload("res://data/weapons/frag_grenade.tres")
## The repo has no rocket launcher weapon, so the projectile checks build one
## here: a straight-flying warhead with direct and splash damage.
var LAUNCHER: WeaponData = _make_rocket()


static func _make_rocket() -> WeaponData:
	var w := WeaponData.new()
	w.id = &"test_rocket"
	w.fire_mode = WeaponData.FireMode.PROJECTILE
	w.projectile_speed = 35.0
	w.projectile_lifetime_ticks = 300
	w.direct_damage = 180.0
	w.splash_damage = 130.0
	w.splash_radius = 5.0
	w.self_damage_multiplier = 0.35
	w.gravity = 0.0
	w.fuse_ticks = 0
	return w

var world: SimWorld
var arena: Node3D
var _fails: int = 0


func _initialize() -> void:
	_run()


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_fails += 1
	print("  %s %s %s" % ["PASS" if ok else "FAIL", label, detail])


func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	_box(Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 80.0))   # floor, top at y = 0
	_box(Vector3(4.0, 1.5, 0.0), Vector3(0.4, 3.0, 6.0))      # tall wall: x 3.8..4.2, z -3..3
	_box(Vector3(5.2, 0.5, 12.0), Vector3(0.4, 1.0, 6.0))     # low cover: x 5.0..5.4, top y = 1, z 9..15
	await physics_frame
	await physics_frame
	world = SimWorld.new()
	world.name = "World"
	root.add_child(world)
	world.movement_config = MOVEMENT
	var spawns: Array[Transform3D] = []
	for i in 6:
		spawns.append(Transform3D(Basis.IDENTITY, Vector3(-20.0 - i, 0.05, -25.0)))
	world.configure(7, MOVEMENT, spawns)
	world.teams_enabled = false
	world.friendly_fire = false
	world.respawn_ticks = 1000000
	world.damage_enabled = true
	var a := world.add_player(1, [RIFLE], "A", true)
	var b := world.add_player(2, [RIFLE], "B", true)
	var c := world.add_player(3, [RIFLE], "C", true)
	var d := world.add_player(4, [RIFLE], "D", true)
	var e := world.add_player(5, [RIFLE], "E", true)
	await physics_frame
	var t0 := Time.get_ticks_msec()
	await _test_wall(a)
	await _test_fighters(a, b)
	await _test_stand_on_head(a, b)
	await _test_hitscan(a, b, c)
	await _test_grenades(a, b)
	await _test_rocket(a, b, c, d)
	await _test_blast_cover(b, d, e)
	print("COLLISION_CHECK %s fails=%d wall_ms=%d" % ["PASS" if _fails == 0 else "FAIL", _fails, Time.get_ticks_msec() - t0])
	quit(0 if _fails == 0 else 1)


func _box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Sim.LAYER_WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = center
	arena.add_child(body)


## Fresh standing fighter at `pos` (feet), facing `yaw`, with no spawn protection.
func _place(p: SimPlayer, pos: Vector3, yaw: float = 0.0, airborne: bool = false) -> void:
	var s := p.state
	s.position = pos
	s.velocity = Vector3.ZERO
	s.yaw = yaw
	s.pitch = 0.0
	s.stance = PlayerSimState.Stance.STAND
	s.move_state = PlayerSimState.Move.AIR if airborne else PlayerSimState.Move.GROUND
	s.floor_normal = Vector3.UP
	s.spawn_protection_ticks = 0
	s.health_delay_ticks = 0
	s.alive = true
	Health.reset(s, p.max_shield)
	p.apply_stance_shape(s.stance)
	p.set_collidable(true)
	p.global_position = pos


func _forward_cmd(yaw: float) -> PlayerCommand:
	var cmd := PlayerCommand.new()
	cmd.set_look(yaw, 0.0)
	cmd.set_move(Vector2(0.0, 1.0))
	return cmd


func _tick(commands: Dictionary = {}) -> void:
	await physics_frame
	world.step(commands)


func _spawn_projectile(w: WeaponData, pos: Vector3, vel: Vector3, owner_id: int = 0) -> SimWorld.Projectile:
	var proj := SimWorld.Projectile.new()
	proj.owner_id = owner_id
	proj.weapon = w
	proj.position = pos
	proj.velocity = vel
	world.projectiles.append(proj)
	return proj


# --- Tests ---

func _test_wall(a: SimPlayer) -> void:
	print("wall: walking into a wall stops at the capsule radius")
	_place(a, Vector3(-2.0, 0.0, 0.0), -PI * 0.5)  # walking +X
	var cmd := _forward_cmd(a.state.yaw)
	var max_x := -INF
	for i in 120:
		cmd.tick = world.tick
		await _tick({a.net_id: cmd})
		max_x = maxf(max_x, a.state.position.x)
	var x := a.state.position.x
	_check("stops at the wall face", absf(x - 3.45) < 0.04, "x=%.4f (expected 3.45)" % x)
	_check("never enters the wall", max_x <= 3.46, "max x=%.4f (wall face 3.8)" % max_x)
	_check("stays on the floor", a.state.move_state == PlayerSimState.Move.GROUND and absf(a.state.position.y) < 0.02, "y=%.4f" % a.state.position.y)


func _test_fighters(a: SimPlayer, b: SimPlayer) -> void:
	print("fighters: capsules block each other")
	_place(a, Vector3(0.0, 0.0, -8.0), -PI * 0.5)
	_place(b, Vector3(2.0, 0.0, -8.0), 0.0)
	var cmd := _forward_cmd(a.state.yaw)
	var min_gap := INF
	for i in 100:
		cmd.tick = world.tick
		await _tick({a.net_id: cmd})
		min_gap = minf(min_gap, a.state.position.distance_to(b.state.position))
	_check("walker stops at the other capsule", absf(a.state.position.x - 1.30) < 0.05, "x=%.4f (expected 1.30)" % a.state.position.x)
	_check("never closer than the radii sum", min_gap >= 0.69, "min gap=%.4f (0.70)" % min_gap)
	_check("standing fighter is not shoved", b.state.position.distance_to(Vector3(2.0, 0.0, -8.0)) < 0.02, "moved %.4f" % b.state.position.distance_to(Vector3(2.0, 0.0, -8.0)))
	# Both walk into each other: they stop 0.70 apart and neither goes through.
	_place(a, Vector3(0.0, 0.0, -10.0), -PI * 0.5)
	_place(b, Vector3(2.0, 0.0, -10.0), PI * 0.5)
	var ca := _forward_cmd(a.state.yaw)
	var cb := _forward_cmd(b.state.yaw)
	min_gap = INF
	for i in 100:
		ca.tick = world.tick
		cb.tick = world.tick
		await _tick({a.net_id: ca, b.net_id: cb})
		min_gap = minf(min_gap, a.state.position.distance_to(b.state.position))
	var gap := a.state.position.distance_to(b.state.position)
	_check("head-on: both stop apart", gap > 0.69 and gap < 0.85, "gap=%.4f" % gap)
	_check("head-on: never closer than the radii sum", min_gap >= 0.69, "min gap=%.4f" % min_gap)
	_check("head-on: no pass-through", a.state.position.x < b.state.position.x, "a.x=%.3f b.x=%.3f" % [a.state.position.x, b.state.position.x])


func _test_stand_on_head(a: SimPlayer, b: SimPlayer) -> void:
	print("fighters: a fighter can land on another (capsule top is solid)")
	_place(a, Vector3(0.0, 0.0, -14.0), 0.0)
	_place(b, Vector3(0.0, 2.2, -14.0), 0.0, true)
	for i in 60:
		await _tick()
	var top := a.state.position.y + MOVEMENT.stand_height
	_check("lands on the capsule top", b.state.move_state == PlayerSimState.Move.GROUND and absf(b.state.position.y - top) < 0.08, "b.y=%.4f (top %.2f)" % [b.state.position.y, top])
	_check("does not sink into the body", b.state.position.y >= top - 0.02, "b.y=%.4f" % b.state.position.y)


func _shoot(shooter: SimPlayer, w: WeaponData, at: Vector3) -> void:
	var shot := WeaponSim.Shot.new()
	shot.weapon = w
	shot.origin = shooter.eye_position()
	shot.direction = (at - shot.origin).normalized()
	shot.pellets.append(shot.direction)
	shooter.state.action_seq += 1
	shot.action_seq = shooter.state.action_seq
	world._resolve_shot(shooter, shot)


func _test_hitscan(a: SimPlayer, b: SimPlayer, c: SimPlayer) -> void:
	print("hitscan: hits the body in the open, a wall blocks the shot")
	# A at (-2,0,0) shoots +X; B is behind the tall wall at (6,0,0).
	_place(a, Vector3(-2.0, 0.0, 0.0), -PI * 0.5)
	_place(b, Vector3(6.0, 0.0, 0.0), 0.0)
	_shoot(a, RIFLE, b.state.position + Vector3(0.0, 1.15, 0.0))
	_check("wall blocks the shot", is_equal_approx(b.state.health, 100.0), "b.health=%.2f" % b.state.health)
	# C in the open at (2,0,-16).
	_place(c, Vector3(2.0, 0.0, -16.0), 0.0)
	var torso := c.state.position + Vector3(0.0, 1.15, 0.0)
	_shoot(a, RIFLE, torso)
	var expect_c := 100.0 - RIFLE.damage_at(a.eye_position().distance_to(torso))
	_check("open shot hits the torso", absf(c.state.health - expect_c) < 0.5, "c.health=%.2f (expected %.2f)" % [c.state.health, expect_c])


func _test_grenades(a: SimPlayer, b: SimPlayer) -> void:
	print("grenade: swept bounce off the wall and the floor, rolls, rests, explodes")
	_place(a, Vector3(-14.0, 0.0, -20.0), 0.0)
	_place(b, Vector3(6.0, 0.0, 0.0), 0.0)  # behind the tall wall
	var g1 := _spawn_projectile(FRAG, Vector3(-2.0, 1.5, 0.0), Vector3(17.0, 2.0, 0.0))
	var g2 := _spawn_projectile(FRAG, Vector3(0.0, 0.4, -20.0), Vector3(2.4, 0.0, 0.0))
	var max_x := -INF
	var min_y := INF
	var min_vx := INF
	for i in 70:
		await _tick()
		max_x = maxf(max_x, g1.position.x)
		min_y = minf(min_y, g1.position.y)
		if i > 10:
			min_vx = minf(min_vx, g1.velocity.x)
		min_y = minf(min_y, g2.position.y)
	var limit_x := 3.8 - SimWorld.GRENADE_RADIUS + 0.01
	_check("bounces back off the wall", g1.position.x < 0.0 and min_vx < -2.0, "x=%.2f min vx=%.2f" % [g1.position.x, min_vx])
	_check("never enters the wall", max_x <= limit_x, "max x=%.4f (limit %.3f)" % [max_x, limit_x])
	_check("never enters the floor", min_y >= SimWorld.GRENADE_RADIUS - 0.002, "min y=%.4f" % min_y)
	_check("slow grenade rests on the floor", g2.resting and absf(g2.position.y - (SimWorld.GRENADE_RADIUS + 0.002)) < 0.01, "resting=%s y=%.4f x=%.2f" % [str(g2.resting), g2.position.y, g2.position.x])
	for i in 25:
		await _tick()
	var exploded := false
	for ev in world.drain_events():
		if ev.type == "explosion":
			exploded = true
	_check("fuse explodes and removes both grenades", exploded and world.projectiles.is_empty(), "projectiles=%d" % world.projectiles.size())
	_check("blast far away hurts nobody", is_equal_approx(a.state.health, 100.0) and is_equal_approx(b.state.health, 100.0), "a=%.1f b=%.1f" % [a.state.health, b.state.health])


func _test_rocket(a: SimPlayer, b: SimPlayer, c: SimPlayer, d: SimPlayer) -> void:
	print("rocket: swept hit on a wall explodes at the face, direct hit kills, dead bodies do not block")
	# Rocket into the tall wall; B behind it must be safe, D in the open hit by the blast.
	_place(a, Vector3(-14.0, 0.0, -20.0), 0.0)
	_place(b, Vector3(6.0, 0.0, 0.0), 0.0)
	_place(d, Vector3(1.5, 0.0, -3.0), 0.0)
	_place(c, Vector3(2.0, 0.0, -16.0), 0.0)
	var rocket := _spawn_projectile(LAUNCHER, Vector3(-2.0, 1.5, 0.0), Vector3(35.0, 0.0, 0.0))
	var exploded_at := Vector3.INF
	var max_x := -INF
	for i in 20:
		await _tick()
		max_x = maxf(max_x, rocket.position.x)
		for ev in world.drain_events():
			if ev.type == "explosion":
				exploded_at = ev.position
		if exploded_at != Vector3.INF:
			break
	_check("rocket explodes on the wall face", exploded_at != Vector3.INF and exploded_at.x > 3.6 and exploded_at.x < 3.8, "at=%s max x=%.3f" % [str(exploded_at), max_x])
	_check("rocket removed", world.projectiles.is_empty(), "projectiles=%d" % world.projectiles.size())
	_check("wall covers the fighter behind it", absf(b.state.health - 100.0) < 0.01, "b.health=%.2f" % b.state.health)
	var d_head := d.state.position + Vector3(0.0, 1.62, 0.0)
	var expect_d := 100.0 - LAUNCHER.splash_damage * (1.0 - exploded_at.distance_to(d_head) / LAUNCHER.splash_radius)
	_check("open fighter near the blast takes falloff damage", absf(d.state.health - expect_d) < 0.6, "d.health=%.2f (expected %.2f)" % [d.state.health, expect_d])
	# Direct hit on C in the open: 180 direct damage kills a 100-health fighter.
	_place(c, Vector3(2.0, 0.0, -16.0), 0.0)
	var c_eye := c.state.position + Vector3(0.0, 1.2, 0.0)
	_spawn_projectile(LAUNCHER, Vector3(-2.0, 1.2, -16.0), (c_eye - Vector3(-2.0, 1.2, -16.0)).normalized() * 35.0)
	for i in 12:
		await _tick()
		if not c.state.alive:
			break
	_check("direct rocket hit kills the target", not c.state.alive, "c.health=%.1f alive=%s" % [c.state.health, str(c.state.alive)])
	# A walks through the dead fighter's position: a corpse does not block.
	_place(a, Vector3(0.0, 0.0, -16.0), -PI * 0.5)
	var cmd := _forward_cmd(a.state.yaw)
	for i in 60:
		cmd.tick = world.tick
		await _tick({a.net_id: cmd})
	_check("corpse does not block movement", a.state.position.x > 2.4, "a.x=%.3f (corpse at x=2.0)" % a.state.position.x)


func _test_blast_cover(b: SimPlayer, d: SimPlayer, e: SimPlayer) -> void:
	print("blast: only exposed body parts take damage; near wall = more damage")
	# 1. Open fighter 2.0 m away (D at (0,0,0.5)); blast at (2,0.3,0).
	_place(b, Vector3(6.0, 0.0, 0.0), 0.0)
	_place(d, Vector3(0.0, 0.0, 0.5), 0.0)
	_place(e, Vector3(-14.0, 0.0, -20.0), 0.0)
	var at := Vector3(2.0, 0.3, 0.0)
	var nearest := INF
	for part in Hitbox.part_centers(d.state.position, d.state.stance):
		nearest = minf(nearest, at.distance_to(part))
	var expect_d := 100.0 - LAUNCHER.splash_damage * (1.0 - nearest / LAUNCHER.splash_radius)
	world._explode(_ghost_blast(), at, null)
	_check("blast behind a tall wall does nothing", absf(b.state.health - 100.0) < 0.01, "b.health=%.2f" % b.state.health)
	_check("open fighter takes the nearest-part falloff", absf(d.state.health - expect_d) < 0.6, "d.health=%.2f (expected %.2f)" % [d.state.health, expect_d])
	# 2. Fighter behind low cover: chest and legs covered, head exposed over it.
	_place(e, Vector3(6.0, 0.0, 12.0), 0.0)
	Health.reset(e.state, e.max_shield)
	var at2 := Vector3(2.0, 0.3, 12.0)
	var head := e.state.position + Vector3(0.0, 1.62, 0.0)
	var expect_e := 100.0 - LAUNCHER.splash_damage * (1.0 - at2.distance_to(head) / LAUNCHER.splash_radius)
	world._explode(_ghost_blast(), at2, null)
	_check("low cover: only the exposed head counts", absf(e.state.health - expect_e) < 0.6, "e.health=%.2f (expected %.2f)" % [e.state.health, expect_e])
	_check("low cover reduces the damage", e.state.health > 100.0 - (100.0 - expect_e) - 0.01 and e.state.health > 70.0, "e.health=%.2f (open at chest would be %.1f)" % [e.state.health, 100.0 - LAUNCHER.splash_damage * (1.0 - at2.distance_to(e.state.position + Vector3(0.0, 1.15, 0.0)) / LAUNCHER.splash_radius)])


func _ghost_blast() -> SimWorld.Projectile:
	var proj := SimWorld.Projectile.new()
	proj.owner_id = 0
	proj.weapon = LAUNCHER
	return proj
