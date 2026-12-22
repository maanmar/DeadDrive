extends CharacterBody2D
## Doublegoose - Ranged enemy.
## Keeps its distance from the player, strafe-circles, and fires bursts.
## Rendered top-down via DoublegooseViewport3D.gd in a SubViewport.

enum State { IDLE, PATROL, APPROACH, STRAFE, SHOOT, HURT, DEAD }

# -- Stats ----------------------------------------------------------------------
var max_health: float = 60.0
var health: float = 60.0
var move_speed: float = 110.0
var strafe_speed: float = 90.0

## Distance it wants to maintain from the player
var preferred_range: float = 260.0
var min_range: float = 160.0
var max_engage_range: float = 420.0

## Shooting
var shoot_cooldown: float = 1.8   # seconds between bursts
var burst_count: int = 3          # bullets per burst
var burst_interval: float = 0.18  # seconds between shots in a burst
var bullet_damage: float = 18.0
var bullet_speed: float = 520.0

## Detection
var sight_range: float = 380.0
var noise_detect_range: float = 300.0
var noise_level: float = 0.0      # set by Main each frame
var night_aggro_multiplier: float = 1.0

# -- State vars -----------------------------------------------------------------
var state: int = State.PATROL
var target: Node = null
var patrol_points: Array = []
var patrol_index: int = 0
var patrol_timer: float = 0.0
var patrol_wait: float = 2.5

var _shoot_timer: float = 0.0
var _can_shoot: bool = true
var _burst_remaining: int = 0
var _burst_timer: float = 0.0
var _strafe_dir: float = 1.0   # +1 or -1 clockwise strafe
var _strafe_switch_timer: float = 0.0
var _hurt_timer: float = 0.0
var _damage_state: int = 0

signal enemy_died(pos)

# -- Node refs ------------------------------------------------------------------
@onready var sprite: Sprite2D = $Sprite2D
@onready var detection_area: Area2D = $DetectionArea
@onready var health_bar: ProgressBar = $HealthBar
@onready var sfx_death: AudioStreamPlayer2D = $SFXDeath
@onready var sfx_shoot: AudioStreamPlayer2D = $SFXShoot

var bullet_scene: PackedScene
var _vp = null  # DoublegooseViewport3D instance (untyped to allow script methods)
var _sfx_hit: AudioStreamPlayer2D = null
var _sfx_alert: AudioStreamPlayer2D = null

func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	health_bar.max_value = max_health
	health_bar.value = max_health
	health_bar.visible = false
	bullet_scene = load("res://scenes/Bullet.tscn")
	_sfx_hit = AudioStreamPlayer2D.new()
	var hs := load("res://assets/audio/sfx_enemy_hit.ogg") as AudioStream
	if hs: _sfx_hit.stream = hs
	_sfx_hit.volume_db = -2.0
	add_child(_sfx_hit)
	_sfx_alert = AudioStreamPlayer2D.new()
	var as_s := load("res://assets/audio/sfx_goose_alert.ogg") as AudioStream
	if as_s: _sfx_alert.stream = as_s
	_sfx_alert.volume_db = -2.0
	add_child(_sfx_alert)
	_generate_patrol_points()
	detection_area.body_entered.connect(_on_body_entered)
	_setup_viewport()

func _setup_viewport() -> void:
	var vp_script := load("res://scripts/DoublegooseViewport3D.gd") as GDScript
	if not vp_script:
		push_warning("Doublegoose: DoublegooseViewport3D.gd not found - using fallback sprite")
		_build_fallback_sprite()
		return
	_vp = SubViewport.new()
	_vp.set_script(vp_script)
	add_child(_vp)
	_vp.setup()
	sprite.texture = _vp.get_texture()
	sprite.scale = Vector2(0.55, 0.55)
	sprite.offset = Vector2.ZERO

func _build_fallback_sprite() -> void:
	var img := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.3, 0.65, 0.85, 1.0))
	for x in range(9, 19):
		for y in range(2, 10):
			img.set_pixel(x, y, Color(0.8, 0.75, 0.6, 1.0))
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.scale = Vector2(1.4, 1.4)

func _generate_patrol_points() -> void:
	for i in range(4):
		var angle := (PI * 2.0 / 4.0) * float(i)
		patrol_points.append(global_position + Vector2(cos(angle), sin(angle)) * 90.0)

# -- Main loop ------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_handle_timers(delta)
	_update_facing()
	match state:
		State.IDLE:    _idle_state(delta)
		State.PATROL:  _patrol_state()
		State.APPROACH: _approach_state()
		State.STRAFE:  _strafe_state(delta)
		State.SHOOT:   _shoot_state(delta)
		State.HURT:    _hurt_state()

func _handle_timers(delta: float) -> void:
	if _shoot_timer > 0.0:
		_shoot_timer -= delta
		if _shoot_timer <= 0.0:
			_can_shoot = true
	if _burst_timer > 0.0:
		_burst_timer -= delta
		if _burst_timer <= 0.0 and _burst_remaining > 0:
			_fire_bullet()
	if _hurt_timer > 0.0:
		_hurt_timer -= delta
	if _strafe_switch_timer > 0.0:
		_strafe_switch_timer -= delta
		if _strafe_switch_timer <= 0.0:
			_strafe_dir *= -1.0
			_strafe_switch_timer = randf_range(1.2, 2.4)

func _update_facing() -> void:
	var aim_target: Vector2
	if is_instance_valid(target):
		aim_target = target.global_position
	elif velocity.length() > 5.0:
		aim_target = global_position + velocity
	else:
		return
	rotation = (aim_target - global_position).angle()
	if _vp:
		_vp.set_facing_angle(rotation)

# -- States ---------------------------------------------------------------------
func _idle_state(delta: float) -> void:
	velocity = velocity.lerp(Vector2.ZERO, 0.15)
	move_and_slide()
	patrol_timer += delta
	if patrol_timer >= patrol_wait:
		patrol_timer = 0.0
		state = State.PATROL
	_check_detection()

func _patrol_state() -> void:
	if patrol_points.is_empty():
		state = State.IDLE
		return
	var dest: Vector2 = patrol_points[patrol_index]
	if global_position.distance_to(dest) < 14.0:
		patrol_index = (patrol_index + 1) % patrol_points.size()
		state = State.IDLE
		return
	var dir := (dest - global_position).normalized()
	velocity = dir * move_speed
	move_and_slide()
	_check_detection()

func _approach_state() -> void:
	if not is_instance_valid(target):
		state = State.PATROL
		return
	var dist := global_position.distance_to(target.global_position)
	if dist > max_engage_range * 1.5:
		target = null
		state = State.PATROL
		return
	if dist <= preferred_range:
		state = State.STRAFE
		_strafe_switch_timer = randf_range(1.0, 2.0)
		return
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * move_speed * night_aggro_multiplier
	move_and_slide()

func _strafe_state(delta: float) -> void:
	if not is_instance_valid(target):
		state = State.PATROL
		return
	var dist := global_position.distance_to(target.global_position)
	# If target got too close, back away
	if dist < min_range:
		var away := (global_position - target.global_position).normalized()
		velocity = away * move_speed
		move_and_slide()
		return
	# If too far, approach again
	if dist > max_engage_range:
		state = State.APPROACH
		return
	# Strafe perpendicular to the target
	var to_target := (target.global_position - global_position).normalized()
	var perp := Vector2(-to_target.y, to_target.x) * _strafe_dir
	velocity = perp * strafe_speed * night_aggro_multiplier
	move_and_slide()
	# Trigger shoot if cooldown is ready
	if _can_shoot:
		state = State.SHOOT

func _shoot_state(delta: float) -> void:
	if not is_instance_valid(target):
		state = State.PATROL
		return
	# Stand still during burst
	velocity = velocity.lerp(Vector2.ZERO, 0.25)
	move_and_slide()
	if _can_shoot:
		_can_shoot = false
		_shoot_timer = shoot_cooldown
		_burst_remaining = burst_count
		_fire_bullet()
	# Return to strafe once burst is done
	if _burst_remaining <= 0 and _burst_timer <= 0.0:
		state = State.STRAFE

func _hurt_state() -> void:
	velocity = velocity.lerp(Vector2.ZERO, 0.2)
	move_and_slide()
	if _hurt_timer <= 0.0:
		state = State.STRAFE if is_instance_valid(target) else State.PATROL

# -- Shooting -------------------------------------------------------------------
func _fire_bullet() -> void:
	_burst_remaining -= 1
	if _burst_remaining > 0:
		_burst_timer = burst_interval
	if not is_instance_valid(target) or not bullet_scene:
		return
	# Slight aim jitter so it's beatable
	var aim_angle: float = (target.global_position - global_position).angle()
	aim_angle += randf_range(-0.08, 0.08)

	var bullet: Node = bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = global_position + Vector2(20, 0).rotated(aim_angle)
	bullet.rotation = aim_angle
	bullet.damage = bullet_damage * night_aggro_multiplier
	# Override bullet speed so it matches this enemy's faster projectile
	if "speed" in bullet:
		bullet.speed = bullet_speed

	if sfx_shoot and sfx_shoot.stream:
		sfx_shoot.pitch_scale = randf_range(1.1, 1.3)
		sfx_shoot.play()

	# Muzzle flash
	var mf := ColorRect.new()
	mf.size = Vector2(10, 10)
	mf.position = Vector2(16, -5)
	mf.color = Color(0.4, 0.9, 1.0, 0.9)
	add_child(mf)
	await get_tree().create_timer(0.05).timeout
	if is_instance_valid(mf): mf.queue_free()

# -- Detection ------------------------------------------------------------------
func _check_detection() -> void:
	if is_instance_valid(target): return
	# Sight
	var bodies: Array = detection_area.get_overlapping_bodies()
	for body in bodies:
		if body.is_in_group("player"):
			target = body
			state = State.APPROACH
			return
	# Noise
	var players := get_tree().get_nodes_in_group("player")
	for p in players:
		var dist := global_position.distance_to(p.global_position)
		if dist < noise_detect_range * noise_level:
			target = p
			state = State.APPROACH
			return

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		target = body
		if state in [State.PATROL, State.IDLE]:
			state = State.APPROACH
			if _sfx_alert and _sfx_alert.stream:
				_sfx_alert.pitch_scale = randf_range(0.95, 1.2)
				_sfx_alert.play()

# -- Damage / Death -------------------------------------------------------------
func take_damage(amount: float) -> void:
	if state == State.DEAD: return
	health = max(0.0, health - amount)
	health_bar.value = health
	health_bar.visible = true
	if _sfx_hit and _sfx_hit.stream:
		_sfx_hit.pitch_scale = randf_range(0.9, 1.15)
		_sfx_hit.play()
	if health <= 0.0:
		die()
		return
	_hurt_timer = 0.3
	state = State.HURT
	_damage_state = int((1.0 - health / max_health) * 3.0)
	if _vp: _vp.set_damage_tint(_damage_state)
	sprite.modulate = Color(1.0, 0.2, 0.2, 1.0)
	if not is_instance_valid(target):
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0: target = players[0]
	await get_tree().create_timer(0.15).timeout
	if is_instance_valid(self) and state != State.DEAD:
		sprite.modulate = Color.WHITE

func die() -> void:
	GameManager.register_kill()
	state = State.DEAD
	sprite.modulate = Color(0.2, 0.4, 0.5, 0.4)
	if sfx_death and sfx_death.stream:
		sfx_death.pitch_scale = randf_range(0.8, 1.1)
		var sfx_copy: AudioStreamPlayer2D = sfx_death.duplicate()
		get_tree().current_scene.add_child(sfx_copy)
		sfx_copy.global_position = global_position
		sfx_copy.play()
		var sfx_len: float = sfx_copy.stream.get_length() if sfx_copy.stream else 1.0
		await get_tree().create_timer(sfx_len + 0.1).timeout
		if is_instance_valid(sfx_copy): sfx_copy.queue_free()
	enemy_died.emit(global_position)
	set_physics_process(false)
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(self): queue_free()
