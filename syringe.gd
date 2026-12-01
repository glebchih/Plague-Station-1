extends Area3D
## Летящий шприц. Хит-скан решает match.gd через syringe_hit(id) — только на сервере.

var match_node: Node = null
var _dir := Vector3.FORWARD
var _speed := 14.0
var _life := 1.5

func launch(from: Vector3, aim: Vector3) -> void:
	global_position = from
	_dir = (aim - from).normalized()
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.02
	cm.height = 0.3
	mesh.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.9, 0.4)
	mesh.material_override = mat
	add_child(mesh)

func _physics_process(delta: float) -> void:
	global_position += _dir * _speed * delta
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if not multiplayer.is_server() or match_node == null:
		return
	for id in match_node.players:
		if match_node.st[id]["char"] == "doctor":
			continue
		var p: Node3D = match_node.players[id]
		if p.visible and global_position.distance_to(p.global_position + Vector3(0, 1, 0)) < 0.9:
			match_node.syringe_hit(id)
			queue_free()
			return
