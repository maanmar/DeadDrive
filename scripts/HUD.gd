extends CanvasLayer
## Dead Drive HUD - Hull / Fuel / Ammo / Score

@onready var health_bar:  ProgressBar = $MarginContainer/VBox/HealthRow/HealthBar
@onready var stamina_bar: ProgressBar = $MarginContainer/VBox/StaminaRow/StaminaBar
@onready var ammo_label:  Label       = $MarginContainer/VBox/AmmoRow/AmmoLabel
@onready var score_label: Label       = $MarginContainer/VBox/ScoreRow/ScoreLabel
@onready var reload_label: Label      = $ReloadLabel
@onready var night_warning: Label     = $NightWarning
@onready var pickup_popup: Label      = $PickupPopup

# Damage state label
var damage_label: Label = null

var night_warning_timer: float = 0.0
var pickup_popup_timer: float = 0.0
var _last_score: int = -1

func _ready() -> void:
	# Add damage state indicator
	damage_label = Label.new()
	damage_label.name = "DamageLabel"
	damage_label.add_theme_font_size_override("font_size", 13)
	damage_label.position = Vector2(16, 180)
	damage_label.text = "🚽 PRISTINE"
	damage_label.modulate = Color(0.5, 1.0, 0.5, 1.0)
	add_child(damage_label)

	# Rebrand labels
	var stam_label_nodes := get_tree().get_nodes_in_group("stamina_icon_label")
	# Relabel stamina bar as FUEL
	_try_relabel("StaminaIcon", "⛽")
	_try_relabel("HealthIcon", "🚽")

func _try_relabel(node_name: String, text: String) -> void:
	var n := find_child(node_name, true, false)
	if n and n is Label:
		n.text = text

func _process(delta: float) -> void:
	if night_warning_timer > 0.0:
		night_warning_timer -= delta
		night_warning.modulate.a = min(1.0, night_warning_timer * 2.0)
	else:
		night_warning.modulate.a = max(0.0, night_warning.modulate.a - delta * 0.5)
	if pickup_popup_timer > 0.0:
		pickup_popup_timer -= delta
		pickup_popup.modulate.a = min(1.0, pickup_popup_timer * 2.0)
		pickup_popup.position.y -= delta * 18.0
	else:
		pickup_popup.modulate.a = max(0.0, pickup_popup.modulate.a - delta * 1.5)

## hull_changed replaces health_changed
func update_health(current: float, maximum: float) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	var pct := current / maximum
	if pct > 0.5: health_bar.modulate = Color(0.4, 0.9, 0.4, 1.0)
	elif pct > 0.25: health_bar.modulate = Color(1.0, 0.8, 0.1, 1.0)
	else: health_bar.modulate = Color(1.0, 0.2, 0.1, 1.0)

## fuel replaces stamina
func update_stamina(current: float, maximum: float) -> void:
	stamina_bar.max_value = maximum
	stamina_bar.value = current
	var pct := current / maximum
	if pct < 0.2: stamina_bar.modulate = Color(1.0, 0.3, 0.1, 1.0)
	elif pct < 0.4: stamina_bar.modulate = Color(1.0, 0.8, 0.1, 1.0)
	else: stamina_bar.modulate = Color(0.4, 0.8, 1.0, 1.0)

func update_ammo(current: int, reserve: int) -> void:
	ammo_label.text = "%d / %d" % [current, reserve]
	if current == 0: ammo_label.modulate = Color.RED
	elif current <= 3: ammo_label.modulate = Color.YELLOW
	else: ammo_label.modulate = Color.WHITE

func update_score(score: int) -> void:
	if score != _last_score:
		_last_score = score
		score_label.text = "%d" % score

func show_reload(reloading: bool) -> void:
	reload_label.visible = reloading
	if reloading:
		reload_label.text = "RELOADING..."

func update_damage_state(state: int) -> void:
	if not damage_label: return
	match state:
		0: damage_label.text = "🚽 PRISTINE";  damage_label.modulate = Color(0.5, 1.0, 0.5, 1.0)
		1: damage_label.text = "🚽 SCRATCHED"; damage_label.modulate = Color(1.0, 1.0, 0.4, 1.0)
		2: damage_label.text = "🚽 DAMAGED";   damage_label.modulate = Color(1.0, 0.55, 0.1, 1.0)
		3: damage_label.text = "🚽 CRITICAL";  damage_label.modulate = Color(1.0, 0.15, 0.05, 1.0)

func show_pickup_message(msg: String, col: Color) -> void:
	pickup_popup.text = msg
	pickup_popup.modulate = col
	pickup_popup.modulate.a = 1.0
	pickup_popup.position = Vector2(get_viewport().get_visible_rect().size / 2.0) + Vector2(-60, 80)
	pickup_popup_timer = 2.0

func show_night_warning() -> void:
	night_warning_timer = 4.0
	night_warning.text = "THEY COME AT NIGHT..."
	night_warning.modulate = Color(0.9, 0.2, 0.05, 1.0)

func show_day_message() -> void:
	night_warning_timer = 3.0
	night_warning.text = "DAWN. STILL ROLLING."
	night_warning.modulate = Color(0.8, 1.0, 0.8, 1.0)

func show_low_fuel() -> void:
	show_pickup_message("⛽ LOW FUEL!", Color(1.0, 0.5, 0.1, 1.0))
