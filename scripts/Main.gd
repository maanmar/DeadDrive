extends Node2D
## Dead Drive - Main scene controller.
## Connects player signals to HUD, manages night spawns,
## broadcasts engine noise level to all enemies each frame.

@onready var hud: CanvasLayer = $HUD
@onready var day_night: Node = $DayNightCycle
@onready var world: Node = $World
@onready var game_over_screen: CanvasLayer = $GameOverScreen
@onready var pause_screen: CanvasLayer = $PauseScreen
@onready var final_score_label: Label = $GameOverScreen/VBox/FinalScore
@onready var touch_controls: CanvasLayer = $TouchControls

var _camera: Camera2D = null
var _shake_intensity: float = 0.0
const SHAKE_DECAY: float = 10.0
var _paused: bool = false

var _player: Node = null
var _low_fuel_warned: bool = false
var _ambience: AudioStreamPlayer = null
var _sfx_night_horn: AudioStreamPlayer = null
var _sfx_ui: AudioStreamPlayer = null

func _ready() -> void:
	add_to_group("main")
	hud.add_to_group("hud")
	_setup_global_audio()

	var players: Array = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_player = players[0]
		# Hull / fuel / ammo - HUD
		_player.hull_changed.connect(hud.update_health)
		_player.fuel_changed.connect(hud.update_stamina)
		_player.fuel_changed.connect(_on_fuel_changed)
		_player.ammo_changed.connect(hud.update_ammo)
		_player.reload_state_changed.connect(hud.show_reload)
		_player.damage_state_changed.connect(hud.update_damage_state)
		_player.player_died.connect(_on_player_died)
		_player.camera_shake.connect(_on_camera_shake)
		_camera = _player.get_node_or_null("Camera2D")

	day_night.night_started.connect(_on_night_started)
	day_night.day_started.connect(_on_day_started)

	touch_controls.visible = DisplayServer.is_touchscreen_available()
	pause_screen.visible = false
	game_over_screen.visible = false

func _setup_global_audio() -> void:
	_ambience = AudioStreamPlayer.new()
	var amb_stream := load("res://assets/audio/ambient_forest_night.wav") as AudioStream
	if amb_stream:
		if amb_stream is AudioStreamWAV:
			(amb_stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(amb_stream as AudioStreamWAV).loop_end = int((amb_stream as AudioStreamWAV).mix_rate * amb_stream.get_length())
		_ambience.stream = amb_stream
		_ambience.volume_db = -10.0
		_ambience.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_ambience)
		_ambience.play()

	_sfx_night_horn = AudioStreamPlayer.new()
	var horn := load("res://assets/audio/sfx_night_horn.ogg") as AudioStream
	if horn: _sfx_night_horn.stream = horn
	_sfx_night_horn.volume_db = -3.0
	add_child(_sfx_night_horn)

	_sfx_ui = AudioStreamPlayer.new()
	var ui_s := load("res://assets/audio/sfx_ui_click.ogg") as AudioStream
	if ui_s: _sfx_ui.stream = ui_s
	_sfx_ui.volume_db = -2.0
	_sfx_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_sfx_ui)

func _process(delta: float) -> void:
	hud.update_score(GameManager.score)
	# Broadcast engine noise to all enemies
	if _player and is_instance_valid(_player):
		var noise: float = _player.engine_noise
		_broadcast_noise(noise)
	# Camera shake
	if _camera and _shake_intensity > 0.0:
		_shake_intensity = max(0.0, _shake_intensity - delta * SHAKE_DECAY)
		_camera.offset = Vector2(
			randf_range(-_shake_intensity, _shake_intensity),
			randf_range(-_shake_intensity, _shake_intensity)
		)
		if _shake_intensity <= 0.0:
			_camera.offset = Vector2.ZERO

func _broadcast_noise(noise: float) -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("_check_noise_detection") and "noise_level" in e:
			e.noise_level = noise

func _on_fuel_changed(current: float, _maximum: float) -> void:
	if current / _maximum < 0.2 and not _low_fuel_warned:
		_low_fuel_warned = true
		hud.show_low_fuel()
	elif current / _maximum > 0.3:
		_low_fuel_warned = false

func _on_camera_shake(intensity: float) -> void:
	_shake_intensity = max(_shake_intensity, intensity)

func _on_player_died() -> void:
	game_over_screen.visible = true
	hud.update_score(GameManager.score)
	final_score_label.text = "SCORE: %d" % GameManager.score

func _on_night_started() -> void:
	hud.show_night_warning()
	if _sfx_night_horn and _sfx_night_horn.stream:
		_sfx_night_horn.play()
	if _ambience:
		var tw := create_tween()
		tw.tween_property(_ambience, "volume_db", -5.5, 2.0)
	world.spawn_night_enemies()
	for e in get_tree().get_nodes_in_group("enemy"):
		e.night_aggro_multiplier = day_night.get_night_multiplier()

func _on_day_started() -> void:
	GameManager.register_day_survived()
	hud.show_day_message()
	if _ambience:
		var tw := create_tween()
		tw.tween_property(_ambience, "volume_db", -10.5, 2.0)
	for e in get_tree().get_nodes_in_group("enemy"):
		e.night_aggro_multiplier = 1.0

func _on_restart_pressed() -> void:
	if _sfx_ui and _sfx_ui.stream: _sfx_ui.play()
	GameManager.score = 0
	get_tree().paused = false
	_paused = false
	get_tree().reload_current_scene()

func _on_pause_btn_pressed() -> void: _toggle_pause()
func _on_resume_pressed() -> void: _toggle_pause()

func _toggle_pause() -> void:
	if _sfx_ui and _sfx_ui.stream: _sfx_ui.play()
	_paused = not _paused
	get_tree().paused = _paused
	pause_screen.visible = _paused

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_toggle_pause()
