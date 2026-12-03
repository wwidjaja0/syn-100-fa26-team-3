extends Node
## What's on the supply cabinet's shelves, seen in its close-up (views/cabinet_view.gd), drawn by
## overlay.gd.
##
## Each supply sits on a shelf as a slot showing its icon and how many are left. Clicking one takes
## one into the inventory; clicking it holding the same item (or using the item on the cabinet in
## the room) puts it back. Stock is limited: two ice packs, and there's no freezer for more.
##
##   AIR PUMP     + the AIRLINE TUBE hanging on the tank stand = AERATOR; + a BATTERY = BATTERY AERATOR
##   SEA LETTUCE  goes straight in a tank slot, in place of the dying kelp
##   ICE PACK     + a PLASTIC BOTTLE = ICE BOTTLE
## (crafting/crafting.gd has the recipes; tank/reef_fixes.gd what each does in the tank.)

const ORDER := ["air_pump", "sea_lettuce", "ice_pack", "bottle"]
const STOCK := {"air_pump": 1, "sea_lettuce": 1, "ice_pack": 2, "bottle": 2}
const SIZE := 40                        # slot side, px (the 12x12 icon drawn 3x inside)
## where each supply sits: across the cabinet (-1 left .. 1 right) and which shelf (0 the middle one,
## 1 the top one), m up from the cabinet's foot to the shelf's top
const SHELF_TOPS := [0.93, 1.41]
const PLACES := [[-0.5, 1], [0.5, 1], [-0.5, 0], [0.5, 0]]

var stock := {}

var _main: Node
var _items := {}                        # id -> its ItemData, kept loaded: overlay.gd draws their icons


func setup(main: Node) -> void:
	_main = main
	stock = STOCK.duplicate()
	for id: String in ORDER:
		_items[id] = InventoryManager.get_item(id)


func item(i: int) -> ItemData:
	return _items[ORDER[i]]


func showing() -> bool:
	return _main.cabinet_view.settled()


## is this an item the cabinet holds (so it can go back)?
func stocks(id: String) -> bool:
	return STOCK.has(id)


## a supply's square on screen (valid while showing()), sitting on its shelf
func slot_rect(i: int) -> Rect2:
	var view = _main.cabinet_view
	var b: AABB = view.bounds
	var place: Array = PLACES[i]
	var at := Vector3(b.get_center().x + place[0] * b.size.x * 0.42, b.position.y + SHELF_TOPS[place[1]] + 0.13,
			b.end.z - 0.2)
	var p: Vector2 = view.screen_point(at)
	return Rect2((p - Vector2(SIZE, SIZE) / 2.0).floor(), Vector2(SIZE, SIZE))


func slot_at(p: Vector2) -> int:
	if not showing():
		return -1
	for i in ORDER.size():
		if slot_rect(i).has_point(p):
			return i
	return -1


## a click in the close-up. held is the item on the cursor, or null. True if a slot was under p.
func click(p: Vector2, held: ItemData) -> bool:
	var i := slot_at(p)
	if i < 0:
		return false
	var id: String = ORDER[i]
	var bar = _main.ui.inventory
	if held != null:
		bar.held = null
		if held.id == id:
			put_back(held)
		else:
			UiSounds.play("back")
		return true
	if stock[id] <= 0 or not bar.has_room():
		UiSounds.play("back")
		if stock[id] <= 0:
			_main.interactions.say("supplies_gone")
		return true
	stock[id] -= 1
	bar.fly(InventoryManager.get_item(id).duplicate(), slot_rect(i).get_center(), _main.clock)
	UiSounds.play("pick")
	GameState.set_flag("took_" + id)
	return true


## an item from the cabinet goes back on its shelf
func put_back(item: ItemData) -> void:
	InventoryManager.remove_item(item)
	stock[item.id] = stock.get(item.id, 0) + 1
	UiSounds.play("pick")


func label(i: int, held: ItemData) -> String:
	var id: String = ORDER[i]
	var name: String = _items[id].name
	if held != null:
		return "PUT THE %s BACK" % held.name if held.id == id else "THAT GOES ELSEWHERE"
	if stock[id] <= 0:
		return name + " (NONE LEFT)"
	return "TAKE %s (%d LEFT)" % [name, stock[id]]
