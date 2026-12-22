class_name AimAssist
extends RefCounted
## Touch aim assist (same role as the aim assist in the strongest mobile
## shooters). Presentation only: it changes the look input a touch player
## produces, never the simulation.
## - Slowdown: look sensitivity drops to SLOWDOWN while the crosshair is on
##   an enemy that is in sight (one ray against the world).
## - Magnetism: while the trigger is held, the look follows a small share of
##   the target's angular motion. No snapping and no pull through walls.
## The target list is refreshed at 12 Hz (the nearest enemy in a cone ahead).

const CONE_DEGREES := 7.0
const CONE_KEEP_DEGREES := 11.0
const BODY_RADIUS := 0.42  ## metres around the chest that count as "on target"
const SLOWDOWN := 0.62
const MAGNETISM := 0.22
const MAX_PULL := 0.045  ## radians per frame
const REFRESH_SECONDS := 0.08
const RANGE_CAP := 55.0

var slowdown: float = 1.0  ## multiply touch look sensitivity by this

var _target: int = -1
var _refresh: float = 0.0
var _last_angles := Vector2.INF


## `targets`: net id -> enemy chest position. Returns the extra look delta
## (yaw, pitch) that magnetism adds this frame.
func update(delta: float, eye: Transform3D, weapon: WeaponData, firing: bool, targets: Dictionary,
		space: PhysicsDirectSpaceState3D) -> Vector2:
	slowdown = 1.0
	if weapon == null or space == null or targets.is_empty():
		clear()
		return Vector2.ZERO
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = REFRESH_SECONDS
		_target = _pick(eye, weapon, targets)
	if _target < 0 or not targets.has(_target):
		clear()
		return Vector2.ZERO
	var chest: Vector3 = targets[_target]
	var to := chest - eye.origin
	var dist := to.length()
	var forward := -eye.basis.z
	var max_range := minf(weapon.max_range, RANGE_CAP)
	if dist > max_range or rad_to_deg(forward.angle_to(to)) > CONE_KEEP_DEGREES:
		clear()
		return Vector2.ZERO
	# In sight right now? A wall always wins.
	var query := PhysicsRayQueryParameters3D.create(eye.origin, chest, Sim.LAYER_WORLD)
	if not space.intersect_ray(query).is_empty():
		clear()
		return Vector2.ZERO
	var angle := forward.angle_to(to)
	if angle < atan2(BODY_RADIUS, maxf(dist, 0.5)):
		slowdown = SLOWDOWN
	# Magnetism: a share of how the target moves across the view, while firing.
	var angles := Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	var pull := Vector2.ZERO
	if firing and _last_angles != Vector2.INF:
		pull = Vector2(angle_difference(_last_angles.x, angles.x), angles.y - _last_angles.y) * MAGNETISM
		pull = pull.limit_length(MAX_PULL)
	_last_angles = angles
	return pull


func clear() -> void:
	slowdown = 1.0
	_target = -1
	_last_angles = Vector2.INF


func _pick(eye: Transform3D, weapon: WeaponData, targets: Dictionary) -> int:
	var forward := -eye.basis.z
	var max_range := minf(weapon.max_range, RANGE_CAP)
	var best := -1
	var best_score := INF
	for id: int in targets:
		var to: Vector3 = (targets[id] as Vector3) - eye.origin
		var dist := to.length()
		var angle := rad_to_deg(forward.angle_to(to))
		if angle > CONE_DEGREES or dist > max_range:
			continue
		var score := angle * (1.0 + dist / 30.0)
		if score < best_score:
			best_score = score
			best = id
	return best
