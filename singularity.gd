extends Node3D
## Сингулярность: тёмная сфера + вращающееся кольцо + маркер зоны. kind_name = "singularity".

var kind_name := "singularity"
var _spin: MeshInstance3D

func _ready() -> void:
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.8
	sm.height = 1.6
	core.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.0, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.1, 0.6)
	mat.emission_energy_multiplier = 1.2
	core.mesh = sm
	core.material_override = mat
	core.position.y = 1.0
	add_child(core)

	_spin = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.4
	torus.outer_radius = 1.6
	_spin.mesh = torus
	var tmat := StandardMaterial3D.new()
	tmat.emission_enabled = true
	tmat.emission = Color(0.6, 0.2, 0.9)
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spin.material_override = tmat
	_spin.position.y = 1.0
	add_child(_spin)

	var ring := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 3.0
	dm.bottom_radius = 3.0
	dm.height = 0.02
	ring.mesh = dm
	var rmat := StandardMaterial3D.new()
	rmat.emission_enabled = true
	rmat.emission = Color(0.5, 0.15, 0.8)
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rmat
	ring.position.y = 0.02
	add_child(ring)

	var light := OmniLight3D.new()
	light.light_color = Color(0.6, 0.2, 0.9)
	light.omni_range = 8.0
	light.light_energy = 1.2
	light.position.y = 1.5
	add_child(light)

func _process(delta: float) -> void:
	_spin.rotate_y(delta * 4.0)

func despawn() -> void:
	queue_free()
