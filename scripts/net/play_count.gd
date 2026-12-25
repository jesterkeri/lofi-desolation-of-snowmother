class_name PlayCount
extends RefCounted
## Tells the page that a survival run started (web/public/play_count.js counts players and runs, guests too). Nothing
## waits for it and nothing happens when it is missing: the editor, tests, or a page without the counter.


static var told := 0                            ## (for the tests)


## In the canyon, or in the hunt.
static func run_started() -> void:
	told += 1
	var page := SuiLink.on_page("LofiPlay")
	if page:
		page.run()
