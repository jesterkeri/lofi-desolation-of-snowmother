class_name YetiFaces
extends RefCounted
## The small round pictures of players' Mystic Yetis (web/lib/yetis.js makes them, in the shape of art/ui/faces/faces.png).
##   YetiFaces.of(key) the picture, or null as long as it isn't there. Whoever draws then draws the player's other face
## Asked for once, when it is needed for the first time. One that doesn't come stays away until the game is opened again, and nobody waits for it.

const MOST := 96                                   ## kept at a time; one takes 150 KB

static var _have := {}                             ## key -> Texture2D, or null: on its way, or there is none


static func of(key: String) -> Texture2D:
	if key == "":
		return null
	if not _have.has(key):
		if _have.size() >= MOST:
			_have.clear()
		_have[key] = null
		_fetch(key)
	return _have[key]


static func _fetch(key: String) -> void:
	var answer := await SuiLink.yeti_picture(key)
	if not answer["ok"]:
		return
	var image := Image.new()
	var bytes := Marshalls.base64_to_raw(str(answer["data"].get("picture", "")))
	if bytes.size() < 40 or image.load_webp_from_buffer(bytes) != OK or image.get_width() != image.get_height() or image.get_width() > 512:
		return
	image.generate_mipmaps()                         # on the board it is five times smaller
	_have[key] = ImageTexture.create_from_image(image)
