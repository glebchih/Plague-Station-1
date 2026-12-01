extends Node3D
## Облако чумы: частицы + туман. kind_name = "cloud".

var kind_name := "cloud"

func _ready() -> void:
	var parts := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 10.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 2.5
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 1.5
	pm.scale_max = 4.0
	var grad := Gradient.new()
	grad.set_color(0, Color(0.2, 0.6, 0.25, 0.0))
	grad.set_color(1, Color(0.2, 0.6, 0.25, 0.55))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	parts.process_material = pm
	parts.amount = 140
	parts.lifetime = 3.0
	parts.position.y = 1.5
	add_child(parts)

	var fog := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 10.0
	sm.height = 12.0
	fog.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.25, 0.55, 0.2, 0.12)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fog.mesh = sm
	fog.material_override = mat
	fog.position.y = 1.5
	add_child(fog)

func despawn() -> void:
	queue_free()
