extends SubViewport
## ToiletViewport3D
## Renders Toilet_Tank.glb top-down inside a SubViewport.
## The ViewportTexture is fed to a Sprite2D in the 2D world,
## giving the player a 3D toilet that rotates to face movement direction.
##
## Call setup() once after add_child(), then set_facing_angle() every frame.

const MODEL := "res://assets/models/Toilet_Tank.glb"
const VP_SIZE := 128

var _root3d  : Node3D = null
var _camera  : Camera3D = null
var _pivot   : Node3D = null   # rotated to face movement direction
var _ok      : bool = false

# Damage-state tints: pristine - scratched - damaged - critical
const DAMAGE_TINTS := [
	Color(1.0, 1.0, 1.0, 1.0),    # pristine  - white (no tint)
	Color(1.0, 0.85, 0.7, 1.0),   # scratched - slight warmth
	Color(0.8, 0.55, 0.3, 1.0),   # damaged   - orange-brown
	Color(0.6, 0.18, 0.08, 1.0),  # critical  - deep red
]

func setup() -> void:
	size = Vector2i(VP_SIZE, VP_SIZE)
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

	_root3d = Node3D.new()
	_root3d.name = "Root3D"
	add_child(_root3d)

	# -- Top-down camera ---------------------------------------------------
	_camera = Camera3D.new()
	_camera.position = Vector3(0, 6, 0)
	_camera.rotation_degrees = Vector3(-90, 0, 0)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 3.0
	_camera.near = 0.1
	_camera.far = 30.0
	_root3d.add_child(_camera)

	# -- Ambient light ------------------------------------------------------
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 1.2
	env.environment = e
	_root3d.add_child(env)

	# A directional light so the tank has some shading depth
	var dlight := DirectionalLight3D.new()
	dlight.rotation_degrees = Vector3(-50, 30, 0)
	dlight.light_energy = 0.6
	_root3d.add_child(dlight)

	# -- Pivot: we rotate this to face direction of travel -----------------
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_root3d.add_child(_pivot)

	# -- Load the GLB -------------------------------------------------------
	_ok = _boot_toilet()
	if not _ok:
		_boot_fallback_box()

func _boot_toilet() -> bool:
	if not ResourceLoader.exists(MODEL):
		push_warning("ToiletViewport3D: model not found at " + MODEL)
		return false
	var ps := load(MODEL) as PackedScene
	if not ps:
		push_warning("ToiletViewport3D: failed to load PackedScene")
		return false
	var body := ps.instantiate() as Node3D
	if not body:
		return false

	# Fit and center the toilet tank in the viewport
	# The GLB may be large - scale it down to fit the 3-unit camera view
	body.scale = Vector3(0.018, 0.018, 0.018)
	# Rotate so it faces "forward" (positive X in 2D = right)
	body.rotation_degrees = Vector3(0, 0, 0)
	_pivot.add_child(body)

	# Centre the model by computing AABB after adding to scene
	# (we'll do a rough Y-offset so the tank sits at ground level)
	body.position = Vector3(0, 0, 0)
	return true

func _boot_fallback_box() -> void:
	push_warning("ToiletViewport3D: using box fallback")
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 0.8, 0.6)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.9, 0.95)
	mi.set_surface_override_material(0, mat)
	mi.position = Vector3(0, 0, 0)
	_pivot.add_child(mi)

# -- Public API -----------------------------------------------------------------

func set_facing_angle(angle_rad: float) -> void:
	## angle_rad is the CharacterBody2D.rotation (2D, right=0).
	## In 3D top-down: rotate pivot around Y so "forward" = +X in 2D world.
	if _pivot:
		_pivot.rotation.y = -angle_rad - PI * 0.5

func set_damage_state(state: int) -> void:
	## state: 0=pristine, 1=scratched, 2=damaged, 3=critical
	var idx: int = clampi(state, 0, DAMAGE_TINTS.size() - 1)
	var tint := DAMAGE_TINTS[idx]
	_tint_all(_pivot, tint)

func _tint_all(node: Node, col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.get_surface_override_material_count():
			var m := mi.get_active_material(i)
			if m is BaseMaterial3D:
				var m2 := m.duplicate() as StandardMaterial3D
				if m2:
					m2.albedo_color = m2.albedo_color * col
					mi.set_surface_override_material(i, m2)
	for c in node.get_children():
		_tint_all(c, col)
