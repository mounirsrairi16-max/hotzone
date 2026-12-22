class_name GyroAim
extends RefCounted
## Gyroscope aiming for the local player (phone, landscape). Presentation
## only: it changes the look input, never the simulation.
## Godot's Android backend rotates the gyroscope reading to the screen axes,
## so `rate.x` is the turn rate around screen-right and `rate.y` around
## screen-up (radians per second):
## - turning the phone left (rate.y > 0) turns the view left (yaw grows);
## - tilting the top of the phone away (rate.x > 0) looks up (pitch grows).
## At sensitivity 1.0 the view turns as much as the phone (1:1). The zoom
## scale keeps the on-screen turn the same while scoped. A small dead zone
## drops sensor drift when the phone is still, and spikes are clamped.

const MIN_SENS := 0.1
const MAX_SENS := 3.0
const SENS_STEP := 0.01
const DEADZONE := 0.02  ## rad/s ignored around zero (sensor drift)
const MAX_RATE := 12.0  ## rad/s; anything above is a spike, not a hand

## Overrides the sensor reading (tests). null = read the real gyroscope.
var override_rate: Variant = null


## Look delta (yaw, pitch) in radians for one frame. `invert_h` and
## `invert_v` flip the horizontal and vertical axes (the player's choice).
static func delta_angles(rate: Vector3, delta: float, sens: float, zoom_scale: float = 1.0,
		invert_h: bool = false, invert_v: bool = false) -> Vector2:
	if delta <= 0.0:
		return Vector2.ZERO
	var v := Vector2(rate.x, rate.y).limit_length(MAX_RATE)
	var mag := v.length()
	if mag <= DEADZONE:
		return Vector2.ZERO
	v = v * ((mag - DEADZONE) / mag)
	var k := clampf(sens, MIN_SENS, MAX_SENS) * maxf(zoom_scale, 0.05) * delta
	return Vector2(v.y * k * (-1.0 if invert_h else 1.0), v.x * k * (-1.0 if invert_v else 1.0))


## Applies the gyroscope to the look angles of `adapter` for this frame.
## Returns the delta it added.
func update(adapter: InputAdapter, delta: float, sens: float, invert_h: bool = false, invert_v: bool = false) -> Vector2:
	if adapter == null or not adapter.enabled:
		return Vector2.ZERO
	var rate: Vector3 = override_rate if override_rate != null else Input.get_gyroscope()
	var d := delta_angles(rate, delta, sens, adapter.look_scale, invert_h, invert_v)
	if d != Vector2.ZERO:
		adapter.add_look(d.x, d.y)
	return d
