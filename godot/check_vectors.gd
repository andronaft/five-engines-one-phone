# Prints the noise test vectors: godot --headless --path godot --script res://check_vectors.gd
extends SceneTree

func _init() -> void:
	preload("res://noise.gd").print_vectors()
	quit()
