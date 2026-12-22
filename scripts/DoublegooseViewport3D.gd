extends SubViewport
## DoublegooseViewport3D
## Renders Doublegoose.glb top-down inside a SubViewport.
## Call setup() once after add_child(), then set_facing_angle() every frame.

const MODEL := "res://assets/models/Doublegoose.glb"
const VP_SIZE := 96

var _root3d  : Node3D = null
var _camera  : Camera3D = null
var _pivot   : Node3D = null
var _ok      : bool = false

const DAMAGE_TINTS := [
	Color(1.0, 1.0, 1.0, 1.0),    # pristine
	Color(1.0, 0.75, 0.55, 1.0),  # hurt
	Color(0.75, 0.3, 0.2, 1.0),   # damaged
	Color(0.5, 0.1, 0.05, 1.0),   # critical
]

func setup() -> void:
	size = Vector2i(VP_SIZE, VP_SIZE)
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

	_root3d = Node3D.new()
	_root3d.name = "Root3D"
	add_child(_root3d)

	_camera = Camera3D.new()
	_camera.position = Vector3(0, 6, 0)
	_camera.rotation_degrees = Vector3(-90, 0, 0)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.8
	_camera.near = 0.1
	_camera.far = 30.0
	_root3d.add_child(_camera)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 1.2
	env.environment = e
	_root3d.add_child(env)

	var dlight := DirectionalLight3D.new()
	dlight.rotation_degrees = Vector3(-50, 30, 0)
	dlight.light_energy = 0.7
	_root3d.add_child(dlight)

	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_root3d.add_child(_pivot)

	_ok = _boot_model()
	if not _ok:
		_boot_fallback()

func _boot_model() -> bool:
	if not ResourceLoader.exists(MODEL):
		push_warning("DoublegooseViewport3D: model not found at " + MODEL)
		return false
	var ps := load(MODEL) as PackedScene
	if not ps:
		push_warning("DoublegooseViewport3D: failed to load PackedScene")
		return false
	var body := ps.instantiate() as Node3D
	if not body:
		return false
	body.scale = Vector3(0.022, 0.022, 0.022)
	body.position = Vector3(0, 0, 0)
	_pivot.add_child(body)
	return true

func _boot_fallback() -> void:
	push_warning("DoublegooseViewport3D: using fallback box")
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 0.7, 1.0)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.7, 0.9)
	mi.set_surface_override_material(0, mat)
	_pivot.add_child(mi)

func set_facing_angle(angle_rad: float) -> void:
	if _pivot:
		_pivot.rotation.y = -angle_rad - PI * 0.5

func set_damage_tint(state: int) -> void:
	var idx: int = clampi(state, 0, DAMAGE_TINTS.size() - 1)
	_tint_all(_pivot, DAMAGE_TINTS[idx])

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
