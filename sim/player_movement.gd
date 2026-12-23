class_name PlayerMovement
extends RefCounted
## One tick of realistic infantry movement. Adapted from IONFALL's
## PlayerMovement: walk, sprint, crouch and a single jump. The slide, double
## jump, mantle and jump pads are removed for a grounded, modern-military feel.

const Move := PlayerSimState.Move
const Stance := PlayerSimState.Stance
const Held := PlayerCommand.Held

static var _probe_shapes: Dictionary = {}
static var _probe_query: PhysicsShapeQueryParameters3D = null


static func step(p: SimPlayer, cmd: PlayerCommand, executed: int) -> void:
	var s := p.state
	var cfg := p.config
	s.yaw = cmd.yaw_radians()
	s.pitch = cmd.pitch_radians()
	if not s.alive:
		return
	var fwd := Vector3(-sin(s.yaw), 0.0, -cos(s.yaw))
	var right := Vector3(cos(s.yaw), 0.0, -sin(s.yaw))
	var mv := cmd.move_vector()
	var wish := right * mv.x + fwd * mv.y
	var wish_len := wish.length()
	var wish_dir := wish / wish_len if wish_len > 0.001 else Vector3.ZERO
	var crouch_held := cmd.is_held(Held.CROUCH)
	s.aiming = cmd.is_held(Held.AIM)
	var scoped := WeaponSim.is_scoped(s, cmd)
	var jump_pressed := ActionInput.has(executed, PlayerCommand.Action.JUMP)

	if jump_pressed:
		s.jump_buffer_ticks = cfg.jump_buffer_ticks
	elif s.jump_buffer_ticks > 0:
		s.jump_buffer_ticks -= 1

	if s.is_on_floor():
		s.sprinting = cmd.is_held(Held.SPRINT) and mv.y > 0.5 and not crouch_held and not scoped
	elif mv.y <= 0.5:
		s.sprinting = false

	if crouch_held:
		s.stance = Stance.CROUCH
	elif s.stance != Stance.STAND and _fits(p, s.position, cfg.stand_height):
		s.stance = Stance.STAND
	p.apply_stance_shape(s.stance)

	var can_ground_jump := s.is_on_floor() \
			or (s.move_state == Move.AIR and s.ticks_since_floor <= cfg.coyote_ticks)
	if s.jump_buffer_ticks > 0 and can_ground_jump:
		s.velocity.y = cfg.jump_velocity
		s.jump_buffer_ticks = 0
		s.ticks_since_floor = cfg.coyote_ticks + 1
		s.sprinting = false
		s.move_state = Move.AIR
		s.air_jumps_left = 0

	var dt := Sim.TICK_DT
	match s.move_state:
		Move.GROUND:
			s.velocity.y = 0.0
			_apply_friction(s, cfg.friction, cfg.stop_speed, dt)
			var max_speed := cfg.walk_speed
			if s.sprinting:
				max_speed = cfg.sprint_speed
			elif s.stance == Stance.CROUCH:
				max_speed = cfg.crouch_speed
			if scoped:
				max_speed = minf(max_speed, cfg.walk_speed * s.weapon().scope_move_speed)
			_accelerate(s, wish_dir, max_speed * wish_len, cfg.ground_accel, dt)
		Move.AIR:
			s.velocity.y -= cfg.gravity * dt
			_accelerate(s, wish_dir, minf(cfg.walk_speed * wish_len, cfg.air_wish_speed_cap), cfg.air_accel, dt)
		_:
			# Any leftover state (dead, old slide/mantle saves) falls back to ground.
			s.move_state = Move.GROUND
			s.velocity = Vector3.ZERO

	_move_and_collide(p)


static func _apply_friction(s: PlayerSimState, friction: float, stop_speed: float, dt: float) -> void:
	var h := Vector3(s.velocity.x, 0.0, s.velocity.z)
	var speed := h.length()
	if speed < 0.0001:
		s.velocity.x = 0.0
		s.velocity.z = 0.0
		return
	var drop := maxf(speed, stop_speed) * friction * dt
	var scale := maxf(speed - drop, 0.0) / speed
	s.velocity.x *= scale
	s.velocity.z *= scale


## Quake-style acceleration: only adds speed along `dir` up to `wish_speed`.
static func _accelerate(s: PlayerSimState, dir: Vector3, wish_speed: float, accel: float, dt: float) -> void:
	if wish_speed <= 0.0:
		return
	var add := wish_speed - s.velocity.dot(dir)
	if add <= 0.0:
		return
	s.velocity += dir * minf(accel * dt * wish_speed, add)


static func _move_and_collide(p: SimPlayer) -> void:
	var s := p.state
	var cfg := p.config
	var floor_cos := cos(deg_to_rad(cfg.max_floor_angle_deg))
	var was_on_floor := s.is_on_floor()
	var motion := s.velocity * Sim.TICK_DT
	# On the ground, move along the floor plane at full horizontal speed, so
	# ramps and stairs do not slow the walk.
	var grounded_move := was_on_floor and s.move_state != Move.AIR
	if grounded_move:
		motion = _along_floor(motion, s.floor_normal)
	for i in 4:
		if motion.length_squared() < 1e-10:
			break
		var col := p.move_and_collide(motion)
		if col == null:
			break
		var n := col.get_normal()
		if grounded_move and n.y >= floor_cos:
			motion = _along_floor(col.get_remainder(), n)
			continue
		motion = col.get_remainder().slide(n)
		if s.velocity.dot(n) < 0.0:
			s.velocity = s.velocity.slide(n)

	var grounded := false
	if s.velocity.y <= 0.01:
		var probe := cfg.snap_length if was_on_floor else 0.05
		var col := p.move_and_collide(Vector3.DOWN * probe, true)
		if col != null and col.get_normal().y >= floor_cos:
			grounded = true
			s.floor_normal = col.get_normal()
			p.global_position += col.get_travel()

	if grounded:
		if s.move_state == Move.AIR:
			s.move_state = Move.GROUND
		s.velocity.y = 0.0
		s.ticks_since_floor = 0
		s.air_jumps_left = 0
	else:
		if s.move_state == Move.GROUND:
			s.move_state = Move.AIR
		s.ticks_since_floor = mini(s.ticks_since_floor + 1, 1000)
		s.floor_normal = Vector3.UP
	s.position = p.global_position


## `motion`'s horizontal part, tilted onto the plane with normal `n`
## (horizontal distance unchanged).
static func _along_floor(motion: Vector3, n: Vector3) -> Vector3:
	if n.y > 0.9999:
		return Vector3(motion.x, 0.0, motion.z)
	return Vector3(motion.x, -(n.x * motion.x + n.z * motion.z) / n.y, motion.z)


## True if a standing/crouched capsule of `height` fits with its feet at `feet`.
static func _fits(p: SimPlayer, feet: Vector3, height: float) -> bool:
	var shape: CapsuleShape3D = _probe_shapes.get(height)
	if shape == null:
		shape = CapsuleShape3D.new()
		shape.radius = p.config.capsule_radius - 0.02
		shape.height = height
		_probe_shapes[height] = shape
	if _probe_query == null:
		_probe_query = PhysicsShapeQueryParameters3D.new()
		_probe_query.collision_mask = Sim.LAYER_WORLD
	_probe_query.shape = shape
	_probe_query.transform = Transform3D(Basis.IDENTITY, feet + Vector3(0.0, height * 0.5 + 0.02, 0.0))
	return p.get_world_3d().direct_space_state.intersect_shape(_probe_query, 1).is_empty()
