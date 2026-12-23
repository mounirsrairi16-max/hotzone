extends Node3D
## One offline match on screen: the map, the OfflineSession (simulation +
## bots), the first-person view, effects and the HUD. No networking.

const MENU_SCENE := "res://ui/main_menu.tscn"

var cfg: Dictionary
var session: OfflineSession
var input := InputAdapter.new()
var assist := AimAssist.new()
var gyro := GyroAim.new()
var view := FirstPersonView.new()
var effects := Effects.new()
var audio: MatchAudio
var hud: Hud
var touch: TouchControls

var _map: Node3D
var _visuals: Dictionary = {}  ## net id -> SoldierVisual
var _prev: Dictionary = {}  ## net id -> PlayerSimState at the previous tick
var _time: float = 0.0
var _go_until: float = 0.0
var _started: bool = false
var _paused: bool = false
var _finished: bool = false
var _touch_mode: bool = false
var _last_reload: int = 0
var _step_dist: float = 0.0
var _bot_step: Dictionary = {}
var _loading: CanvasLayer


func _ready() -> void:
	cfg = Game.take_match()
	_touch_mode = OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()
	_loading = _make_loading_overlay(str(cfg.get("map", Maps.DEFAULT)))
	add_child(_loading)
	_map = Maps.make_gameplay(str(cfg.get("map", Maps.DEFAULT)))
	_map.name = "Map"
	add_child(_map)

	add_child(input)
	input.touch_mode = _touch_mode
	add_child(effects)
	audio = MatchAudio.new()
	audio.name = "Audio"
	add_child(audio)
	add_child(view)

	hud = Hud.new()
	add_child(hud)
	hud.bind_input(input)
	hud.set_touch_mode(_touch_mode)
	hud.pause_pressed.connect(func() -> void: _set_paused(true))
	hud.resume_pressed.connect(func() -> void: _set_paused(false))
	hud.again_pressed.connect(_on_again)
	hud.menu_pressed.connect(_on_menu)
	hud.edit_layout_pressed.connect(_on_edit_layout)

	var touch_layer := CanvasLayer.new()
	touch_layer.layer = 3
	add_child(touch_layer)
	touch = TouchControls.new()
	touch.input = input
	touch.hud = hud
	touch.visible = _touch_mode
	touch_layer.add_child(touch)
	touch.set_active(_touch_mode)
	touch.editing_changed.connect(_on_editing_changed)
	hud.bind_touch(touch)

	session = OfflineSession.new()
	session.name = "Session"
	add_child(session)
	session.phase_changed.connect(_on_phase)
	session.match_ended.connect(_on_match_ended)
	await session.start(_map, cfg)
	input.look_yaw = session.local_player().state.yaw
	if not _touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Keep the loading card up until the map has actually been drawn once, so
	# the player never sees the unfinished world or an empty HUD. Headless runs
	# (tests) draw no frames, so they skip this wait.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if is_instance_valid(_loading):
		_loading.queue_free()
	_loading = null
	_started = true


## Dark full-screen card shown while the map, its lighting and the collision
## bake load: title, map name and a short "loading" note.
func _make_loading_overlay(map_id: String) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "Loading"
	layer.layer = 10
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.04, 0.045, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.theme = Game.ui_theme()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	var title := Label.new()
	title.text = "HOTZONE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.94, 0.9, 0.82))
	box.add_child(title)
	var map_lbl := Label.new()
	map_lbl.text = Game.t(Maps.name_key(map_id))
	map_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_lbl.add_theme_font_size_override("font_size", 34)
	map_lbl.add_theme_color_override("font_color", Color(0.86, 0.72, 0.42))
	box.add_child(map_lbl)
	var tip := Label.new()
	tip.text = Game.t("LOADING")
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 24)
	tip.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
	box.add_child(tip)
	return layer


func _exit_tree() -> void:
	get_tree().paused = false


# --- Simulation input ---

func _physics_process(_delta: float) -> void:
	if not _started or _paused or _finished:
		return
	_prev.clear()
	for id in session.world.players:
		_prev[id] = session.world.get_player(id).state.copy()
	session.local_command = input.build_command(session.world.tick)


# --- Rendering ---

func _process(delta: float) -> void:
	if not _started or _finished:
		return
	_time += delta
	for e in session.drain_events():
		_handle_event(e)
	_render(delta)
	_update_hud()


func _render(delta: float) -> void:
	var world := session.world
	var alpha := Engine.get_physics_interpolation_fraction()
	var me := session.local_player()
	var s := me.state
	var prev: PlayerSimState = _prev.get(me.net_id)
	var from: PlayerSimState = prev if prev != null and prev.discontinuity_gen == s.discontinuity_gen else s
	if s.alive:
		input.confirm_slot(s.weapon_slot)
	elif _touch_mode:
		# Dead: let go of every held touch control so the respawn starts clean.
		touch.reset()
	# Touch aim assist (presentation only): slows the look on a target in sight
	# and adds a little magnetism while firing.
	touch.assist_scale = 1.0
	if _touch_mode and s.alive and bool(Game.touch.get("aim_assist", true)) and session.phase == MatchPhase.PLAYING:
		var pull := assist.update(delta, view.camera.global_transform, me.current_weapon(), input.fire_held(),
				_assist_targets(), view.get_world_3d().direct_space_state)
		touch.assist_scale = assist.slowdown
		if pull != Vector2.ZERO:
			input.add_look(pull.x, pull.y)
	else:
		assist.clear()
	# Scope / aim down sights.
	var scoped := input.aim_held() and WeaponSim.can_scope(s)
	view.set_scoped(s.weapon() if scoped else null, scoped)
	hud.set_scope(view.scope_overlay_visible())
	var zoom := 1.0
	if scoped and s.weapon() != null:
		zoom = maxf(lerpf(1.0, s.weapon().scope_zoom, view.scope_amount), 1.0)
	input.look_scale = 1.0 / zoom
	# Gyroscope aim (phone): the phone's rotation turns the view while the
	# option is on (always, or only while aiming). It adds to the touch look;
	# pausing stops _process.
	if _touch_mode and s.alive and session.phase == MatchPhase.PLAYING and touch.gyro() \
			and (not touch.gyro_scope_only() or input.aim_held()):
		gyro.update(input, delta, touch.gyro_sensitivity(), touch.gyro_invert_h(), touch.gyro_invert_v())
	var kick := from.recoil.lerp(s.recoil, alpha)
	view.update_view(from.position.lerp(s.position, alpha), me.config.eye_for(s.stance),
			input.look_yaw + kick.x, input.look_pitch + kick.y, s, me.current_weapon(), delta)
	# Every other fighter.
	var seen := {}
	for id in world.players:
		if id == me.net_id:
			continue
		var p: SimPlayer = world.players[id]
		seen[id] = true
		if not _visuals.has(id):
			var v := SoldierVisual.new()
			add_child(v)
			v.setup(p.display_name, GameMode.team_color(p.team))
			_visuals[id] = v
		_visuals[id].update_from(_prev.get(id), p.state, alpha)
	for id in _visuals.keys():
		if not seen.has(id):
			_visuals[id].queue_free()
			_visuals.erase(id)
	_footsteps(delta, me, seen)


## Distance between two footfalls (one step) for the state's gait, matching the
## foot-contact timing of the character clips: walk 1.54 m (22 frames at
## 4.2 m/s), sprint 1.86 m (18 frames at 6.2 m/s), crouch 0.73 m (20 frames at
## 2.2 m/s).
func _step_stride(s: PlayerSimState) -> float:
	if s.stance != PlayerSimState.Stance.STAND:
		return 0.73
	return 1.86 if s.sprinting else 1.54


## Local and nearby fighters' footsteps, and the local reload click.
func _footsteps(delta: float, me: SimPlayer, seen: Dictionary) -> void:
	var s := me.state
	if s.alive and s.is_on_floor():
		var hsp := Vector2(s.velocity.x, s.velocity.z).length()
		if hsp > 1.2:
			_step_dist += hsp * delta
			var stride := _step_stride(s)
			if _step_dist >= stride:
				_step_dist = 0.0
				audio.step(true, s.position, s.sprinting)
		else:
			_step_dist = 0.0
	else:
		_step_dist = 0.0
	if s.alive and s.weapon_slot >= 0 and s.weapon_slot < s.reload.size():
		var rl: int = s.reload[s.weapon_slot]
		if rl > 0 and _last_reload == 0:
			audio.reload(true, s.position)
		_last_reload = rl
	for id in seen:
		if not _bot_step.has(id):
			_bot_step[id] = 0.0
		var p: SimPlayer = session.world.players[id]
		var st := p.state
		if st.alive and st.is_on_floor():
			var v := Vector2(st.velocity.x, st.velocity.z).length()
			if v > 1.2:
				_bot_step[id] += v * delta
				if _bot_step[id] >= _step_stride(st):
					_bot_step[id] = 0.0
					audio.step(false, st.position, st.sprinting)
			else:
				_bot_step[id] = 0.0
		else:
			_bot_step[id] = 0.0


func _update_hud() -> void:
	var world := session.world
	var me := session.local_player()
	var s := me.state
	var phase := session.phase
	var now := world.tick
	var left := maxi(session.phase_ends_tick - now, 0) / Sim.TICK_RATE
	hud.set_top(phase, left, world.team_scores[0], world.team_scores[1], session.time_limit_ticks / Sim.TICK_RATE)
	hud.refresh_local(s, me.current_weapon(), s.weapon_slot)
	match phase:
		MatchPhase.COUNTDOWN:
			hud.set_banner(Game.t("GET_READY"), Color(0.96, 0.95, 0.9))
			hud.set_sub(str(ceili(maxf(session.phase_ends_tick - now, 0) / float(Sim.TICK_RATE))))
		MatchPhase.PLAYING:
			if not s.alive:
				hud.set_banner(Game.t("YOU_DIED"), Color(1.0, 0.45, 0.4))
				var wait := ceili(maxf(s.respawn_tick - now, 0) / float(Sim.TICK_RATE))
				hud.set_sub(Game.t("RESPAWN_IN") % wait if wait > 0 else "")
			elif _time < _go_until:
				hud.set_banner(Game.t("GO"), Color(1.0, 0.86, 0.4))
				hud.set_sub("")
			else:
				hud.set_banner("")
				hud.set_sub("")
		_:
			hud.set_banner("")
			hud.set_sub("")
	# Scoreboard while Tab is held (desktop).
	var want_board := Input.is_action_pressed("scoreboard") and phase == MatchPhase.PLAYING
	hud.set_board(session.roster(), OfflineSession.LOCAL_ID, want_board)


func _handle_event(e: Dictionary) -> void:
	var local_id := OfflineSession.LOCAL_ID
	match e.type:
		"fire":
			var shooter: int = e.shooter
			var wid: StringName = e.weapon
			var origin: Vector3 = e.origin
			if shooter == local_id:
				var w := Weapons.by_id(wid)
				# Only a firearm has a muzzle flash and a kick: the knife swing and
				# the grenade throw raise a "fire" event too (sim/weapon_sim.gd),
				# and the viewmodel used to flash its muzzle on them.
				if w != null and w.id != &"melee" and w.id != &"frag_grenade":
					var strength := clampf(0.45 + w.recoil_kick_degrees * 0.14, 0.35, 1.7)
					view.on_fire(wid, strength)
					origin = view.muzzle_position()
			else:
				# Third person: the tracer and the shot sound leave the visible
				# weapon muzzle of the shooter, not the simulation's eye point.
				var sv: SoldierVisual = _visuals.get(shooter)
				if sv != null:
					origin = sv.muzzle_position()
					# Muzzle flash on the third-person weapon (firearms only: the knife
					# and the grenade raise the same event).
					var sw := Weapons.by_id(wid)
					if sw != null and sw.id != &"melee" and sw.id != &"frag_grenade":
						sv.flash()
			audio.shot(wid, origin, shooter == local_id)
			if e.has("end"):
				effects.tracer(origin, e.end)
				if e.get("hit_world", false):
					effects.impact(e.end)
					audio.impact(e.end)
		"hit":
			if e.attacker == local_id:
				hud.hit_marker(e.get("headshot", false), e.get("killed", false))
				audio.hit_confirm(e.get("headshot", false))
			if e.target == local_id:
				hud.damage_flash()
			else:
				# Hit flinch for a fighter seen in third person: the bullet travel
				# direction (attacker -> target) decides which way the body jerks.
				var tv: SoldierVisual = _visuals.get(e.target)
				if tv != null:
					var dir := Vector3.ZERO
					var att: SimPlayer = session.world.players.get(e.get("attacker", 0))
					if att != null:
						dir = tv.global_position - att.state.position
					tv.on_hit(dir)
		"explosion":
			effects.explosion(e.position)
			audio.explosion(e.position)
		"death":
			var killer: int = e.killer
			var victim: int = e.victim
			var suicide: bool = e.get("suicide", false)
			var killer_name := "" if suicide else _name_of(killer)
			var weapon := Weapons.by_id(e.weapon) if not suicide else null
			hud.add_kill(killer_name, session.team_of(killer), weapon, _name_of(victim),
					session.team_of(victim), e.get("headshot", false), killer == local_id and not suicide,
					victim == local_id)


func _name_of(id: int) -> String:
	if id == OfflineSession.LOCAL_ID:
		return Game.t("YOU")
	var p: SimPlayer = session.world.players.get(id)
	return p.display_name if p != null else "?"


## Enemy chest positions for touch aim assist (alive enemies only).
func _assist_targets() -> Dictionary:
	var out := {}
	var me := session.local_player()
	if me == null or session.world == null:
		return out
	for id in session.world.players:
		if id == me.net_id:
			continue
		var p: SimPlayer = session.world.players[id]
		if not p.state.alive or p.team == me.team:
			continue
		out[id] = p.state.position + Vector3(0.0, p.config.eye_for(p.state.stance) - 0.30, 0.0)
	return out


# --- Match flow ---

func _on_phase(phase: int) -> void:
	if phase == MatchPhase.PLAYING:
		_go_until = _time + 1.1
	elif phase == MatchPhase.COUNTDOWN:
		touch.reset()
		input.reset_held()
		_last_reload = 0
		_step_dist = 0.0
		_bot_step.clear()


func _on_match_ended(results: Dictionary) -> void:
	_finished = true
	_paused = false
	get_tree().paused = false
	input.enabled = false
	input.release_mouse()
	touch.set_active(false)
	touch.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_results(results)


func _unhandled_input(event: InputEvent) -> void:
	if not _started or _finished:
		return
	if event.is_action_pressed("ui_cancel") and not _touch_mode and not _paused:
		_set_paused(true)
		get_viewport().set_input_as_handled()


func _set_paused(paused: bool) -> void:
	if _finished or _paused == paused:
		return
	_paused = paused
	get_tree().paused = paused
	input.reset_held()
	input.release_mouse()
	touch.reset()
	touch.set_active(not paused)
	hud.show_pause(paused)
	if not _touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED


## Opens the button layout editor from the pause panel (the match stays
## paused while the player drags and resizes buttons).
func _on_edit_layout() -> void:
	if not _touch_mode or _finished:
		return
	if not _paused:
		_set_paused(true)
	hud.show_pause(false)
	touch.start_editing()


func _on_editing_changed(on: bool) -> void:
	if not on and _paused and not _finished:
		hud.show_pause(true)


func _on_again() -> void:
	get_tree().paused = false
	Game.set_match(cfg)
	get_tree().reload_current_scene()


func _on_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)
