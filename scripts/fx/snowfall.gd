extends ColorRect
## Feeds the camera's position to the snowfall shader every frame, so the falling snow belongs to the world and drifts
## past with parallax instead of sticking to the screen.


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam and material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("cam", cam.get_screen_center_position())
