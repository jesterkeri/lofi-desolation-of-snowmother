class_name TradePage
extends PauseMenu
## Trading with the round yeti at his workshop: the game menu's page, with what he sells, what it costs, and what Lofi has. He takes mork, the same that
## pays for Lofi's levels. The goods stand in the level's story file: "trade": {"who", "near", "goods": [{"id", "name", "price", "text"}]}.
##   TradePage.trade(get_tree(), goods)

var goods: Array = []


static func trade(tree: SceneTree, list: Array) -> TradePage:
	var p := TradePage.new()
	p.name = "TradePage"
	p.goods = list.filter(func(g: Dictionary) -> bool: return (str(g["id"]) != "tornado" or Tornado.live) and (str(g["id"]) != "golem" or Golem.live))
	PauseMenu.trading = p
	tree.root.add_child(p)
	p._show("trade")
	return p


func tabs() -> PackedStringArray:
	return PackedStringArray(["trade"])


func items() -> Array:
	var out := []
	for g: Dictionary in goods:
		var price := int(g["price"])
		var mine := Progress.owned.has(g["id"])
		var row := _line(str(g["name"]), "buy", str(g["text"]), "Buy for %d mork" % price, "Buy?  Press once more")
		row["keys"] = ["~Yours" if mine else "~%d mork" % price]
		row["off"] = mine or Growth.learned < price
		if mine:
			row["text"] += " It is yours now." + ("" if InputDevice.scheme() == "touch" else " Press %s to use it." % InputDevice.key_name(str(g["id"])))
		else:
			row["text"] += " You have %d of the %d mork." % [Growth.learned, price] if row["off"] else " You have %d mork. The same mork pays for your levels." % Growth.learned
		out.append(row)
	if _sure and focus < out.size():
		out[focus]["name"] = out[focus]["ask"]
	return out


func activate() -> void:
	var list := items()
	if focus < 0 or focus >= list.size() or list[focus]["off"]:
		return
	if not _sure:
		_sure = true
		return
	_forget()
	var g: Dictionary = goods[focus]
	Growth.learned -= int(g["price"])
	Progress.owned[str(g["id"])] = true
	var story := get_tree().get_first_node_in_group("story") as Story
	if story:
		story.save_here()


func close(resume := true) -> void:
	super.close(resume)
	queue_free()
