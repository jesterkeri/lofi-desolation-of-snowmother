class_name Gently
## Loads pictures while somebody plays: one, then a few frames for the game, then the next, whoever asks. The browser unpacks a picture
## in one go and nothing else can move meanwhile, so many at once are a stop he can see (23 Dec: two seconds as the first club yeti
## came). Pages are small for the same reason (tools/art/pages.py).

const GAP := 4                               ## frames from one picture to the next

static var _next := 0                        ## the first frame that nobody has taken yet


## Waits for this picture's turn and loads it. What is already there comes at once, and so does everything outside the browser.
static func picture(path: String, tree: SceneTree) -> Resource:
	if OS.has_feature("web") and not ResourceLoader.has_cached(path):
		var turn := maxi(_next, Engine.get_process_frames() + 1)
		_next = turn + GAP
		while Engine.get_process_frames() < turn:
			await tree.process_frame
	return load(path)


## Is this frame somebody's turn? (Others who load a little every frame leave it to them.)
static func busy() -> bool:
	return _next > 0 and Engine.get_process_frames() < _next and (_next - Engine.get_process_frames()) % GAP == 0
