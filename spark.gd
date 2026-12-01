extends Node3D
## Искровой взрыв «Перегрузки». kind_name = "spark".

var kind_name := "spark"

func _ready() -> void:
	var parts := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3(0, -9, 0)
	pm.color = Color(1.0, 0.85, 0.3)
	parts.process_material = pm
	parts.amount = 80
	parts.lifetime = 0.8
	parts.one_shot = true
	parts.explosiveness = 1.0
	parts.position.y = 1.5
	add_child(parts)
	parts.emitting = true

func despawn() -> void:
	queue_free()
