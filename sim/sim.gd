class_name Sim
extends RefCounted
## Simulation-wide constants (PLAN §3.2). All gameplay timings are integer
## ticks at 60 Hz; seconds are only for readability.

const TICK_RATE := 60
const TICK_DT := 1.0 / 60.0

## Physics layers. World geometry is layer 1 (the maps' `-col` bodies).
## Fighters are layer 2 capsules: movement collides with both layers, so
## fighters block each other with real capsule collisions. Map queries,
## navmesh baking, line-of-sight rays and projectiles' cover tests only look
## at LAYER_WORLD; bullets use the analytic hitboxes (Hitbox), not bodies.
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
## Jump pad trigger zones (JumpPads): only queried, never collided with.
const LAYER_PAD := 4


static func ticks(seconds: float) -> int:
	return int(round(seconds * TICK_RATE))


## Deterministic 32-bit hash used to seed per-shot randomness.
static func hash_ints(values: Array[int]) -> int:
	var h := 2166136261
	for v in values:
		for i in 4:
			h = ((h ^ ((v >> (i * 8)) & 0xFF)) * 16777619) & 0xFFFFFFFF
	return h
