class_name Seen
extends RefCounted
## Which parts of the land Lofi has seen, in cells of 400 px, for the map (MapPage). Kept in the save as one short line of text.

const LAND := Rect2(0, -4972, 19200, 8000)
const CELL := 400.0
const COLS := 48
const ROWS := 20
const FAR := Vector2(1050, 700)                ## px round him that he sees (about his picture)

static var cells := PackedByteArray()          ## one byte a cell: 0 or 1


static func reset() -> void:
	cells = PackedByteArray()
	cells.resize(COLS * ROWS)


static func all() -> void:
	reset()
	cells.fill(1)


## He is here.
static func look_round(p: Vector2, far := FAR) -> void:
	if cells.size() != COLS * ROWS:
		reset()
	if not LAND.grow(200.0).has_point(p):
		return
	var a := Vector2i(((p - far - LAND.position) / CELL).floor())
	var b := Vector2i(((p + far - LAND.position) / CELL).floor())
	for y in range(maxi(a.y, 0), mini(b.y, ROWS - 1) + 1):
		for x in range(maxi(a.x, 0), mini(b.x, COLS - 1) + 1):
			if ((LAND.position + Vector2(x + 0.5, y + 0.5) * CELL - p) / far).length() < 1.12:
				cells[y * COLS + x] = 1


static func at(p: Vector2) -> bool:
	var c := Vector2i(((p - LAND.position) / CELL).floor())
	return cells.size() == COLS * ROWS and c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS and cells[c.y * COLS + c.x] == 1


## How much of a stretch of land he has seen, 0 to 1.
static func share(r: Rect2) -> float:
	var n := 0
	var all := 0
	for y in range(floori((r.position.y - LAND.position.y) / CELL), ceili((r.end.y - LAND.position.y) / CELL)):
		for x in range(floori((r.position.x - LAND.position.x) / CELL), ceili((r.end.x - LAND.position.x) / CELL)):
			all += 1
			n += int(at(LAND.position + Vector2(x + 0.5, y + 0.5) * CELL))
	return float(n) / maxi(all, 1)


## The middle of what he has seen of a stretch of land.
static func middle(r: Rect2) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for i in cells.size():
		var p := LAND.position + Vector2(i % COLS + 0.5, floorf(float(i) / COLS) + 0.5) * CELL
		if cells[i] == 1 and r.has_point(p):
			sum += p
			n += 1
	return sum / n if n > 0 else r.get_center()


## One px a cell, white where he has been.
static func picture() -> Image:
	if cells.size() != COLS * ROWS:
		reset()
	var im := Image.create(COLS, ROWS, false, Image.FORMAT_L8)
	for y in ROWS:
		for x in COLS:
			im.set_pixel(x, y, Color.WHITE if cells[y * COLS + x] == 1 else Color.BLACK)
	return im


static func text() -> String:
	var bits := PackedByteArray()
	bits.resize(ceili(COLS * ROWS / 8.0))
	for i in cells.size():
		if cells[i] == 1:
			bits[i >> 3] |= 1 << (i & 7)
	return Marshalls.raw_to_base64(bits)


static func from_text(t: String) -> void:
	reset()
	var bits := Marshalls.base64_to_raw(t)
	for i in cells.size():
		if i >> 3 < bits.size() and bits[i >> 3] >> (i & 7) & 1:
			cells[i] = 1
