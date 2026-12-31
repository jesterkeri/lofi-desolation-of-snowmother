class_name Fine
## The material for a character's drawing that has no other shader: it reads the sheet at four spots where it is shown smaller than it was made (fine.gdshaderinc).
## The drawing files carry no shrunken copies any more, so whoever is drawn from art/characters/ needs this one, or a shader that uses FINE itself.

static var _mat: ShaderMaterial


## One for all of them, so they are drawn together.
static func paint() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://scripts/fx/fine.gdshader")
	return _mat


## Is this drawing read finely?
static func reads(s: CanvasItem) -> bool:
	var m := s.material as ShaderMaterial
	return m != null and m.shader != null and "FINE(" in m.shader.code
