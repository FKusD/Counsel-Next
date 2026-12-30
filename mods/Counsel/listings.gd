extends RefCounted
# Use the game's own controls locally. No new stock equipment IDs or RPCs on the host.
const Gear = preload("res://mods/Counsel/gear.gd")
const Art = preload("res://mods/Counsel/catalog_art.gd")
const SCENE = "res://levels/gamemodes/listings/equipment_listing.tscn"
const FLOW = "equipment_selection_panel/equipment_listing_flowbox"
const DESCRIPTIONS = {
	"dummy":"Пустая сумка появится у ваших ног. Откройте её для проверки. Для выплаты нужен оригинал.",
	"vest":"Защищает корпус в одном из нижних слотов 1–4. В рюкзаке не работает.",
	"scope":"Угол обзора 31°. Перетащите на оружие без прицела. Снять нельзя.",
	"silencer":"Уменьшает вспышку выстрела. Перетащите на оружие в инвентаре. Снять нельзя.",
	"sleeve":"Освободите руки и нажмите ЛКМ, чтобы достать оба ПМ с полными магазинами и патроном в патроннике.",
	"pack":"3 × 12 с. Действие руки в бою. Шанс пары в подвале 35% вместо 25%. Дым заметен.",
	"lamp":"Удерживайте L до 5 секунд. Отпустите для зарядки.",

	"sedan":"1 на команду, 4 места. У старта. Ключи у покупателя. Пустые руки, действие на ручке слева спереди. WASD, пробел.",
	"van":"1 на команду, 6 мест. У старта. Ключи у покупателя. Пустые руки, действие на ручке слева спереди. WASD, пробел.",

}
var kits=preload("res://mods/Counsel/kits.gd").new()
var cards := {}
var sizes := {}
var art := Art.new()
var token := 0
var grid
var template
var pending={}

func reset():
	kits.reset()
	for card in cards.values():
		if is_instance_valid(card) and not card.is_queued_for_deletion():
			card.hide()
			card.queue_free()
	for card in sizes:
		if is_instance_valid(card) and not card.is_queued_for_deletion():
			var old=sizes[card]
			card.icon.expand_mode=old.expand
			card.icon.stretch_mode=old.stretch
			resize(card,old.dims)
	sizes.clear()
	cards.clear()
	grid=null
	pending.clear()
	token=0

static func resize(card,dims:Vector2):
	card.custom_minimum_size=dims
	card.icon.size=Vector2(dims.x,dims.y-64)
	card.owned_banner.position.y=dims.y-32
	card.price_banner.position=Vector2(dims.x-88,dims.y-32)

func layout():
	var all=grid.get_children().filter(func(n):return n.visible and not n.is_queued_for_deletion())
	if all.is_empty():return
	var gap=Vector2(grid.get_theme_constant("h_separation"),grid.get_theme_constant("v_separation"))
	var space=grid.get_parent().size-Vector2(48,136)
	if space.x<600 or space.y<280:return
	var cols=5 if all.size() in [13,14,15] else 4
	var rows=ceili(float(all.size())/cols)
	var dims=Vector2(minf(240,floor((space.x-gap.x*(cols-1))/cols)),minf(144,floor((space.y-gap.y*(rows-1))/rows)))
	for card in all:
		if not card.has_method("load_equipment"):continue
		if not sizes.has(card):
			sizes[card]={"dims":card.custom_minimum_size,"expand":card.icon.expand_mode,"stretch":card.icon.stretch_mode}
		fit(card,dims)

static func fit(card,dims:Vector2):
	# The saw and shield otherwise force a minimum height beyond the price strip.
	var tex=card.icon.texture
	var overflow=tex and (tex.get_width()>dims.x or tex.get_height()>dims.y-64)
	card.icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	card.icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED if overflow else TextureRect.STRETCH_KEEP_CENTERED
	resize(card,dims)

static func title(key):
	return Gear.NAMES[key].get_slice("·",0).strip_edges().to_upper()

func add_item(field,key):
	var mode=field.mod.gm
	var base=mode.equipment_list["molotov" if key in Gear.RARE else ("plank" if field.data.team==1 else "megaphone")]
	var eq=base.duplicate()
	eq.id="counsel_"+key
	eq.name=title(key)
	eq.desc=DESCRIPTIONS[key]
	eq.cost=Gear.PRICE[key]
	var card=template.instantiate()
	card.name="Counsel_"+key
	grid.add_child(card)
	card.load_equipment(eq)
	card.icon.texture=art.icon(key,field)
	card.mouse_entered.connect(mode.hovered_equipment.bind(eq))
	card.pressed.connect(order.bind(field,key,field.data.token))
	cards[key]=card

func order(field,key,epoch):
	if not field.live() or field.data.token!=epoch or field.mod.gm.current_phase!=2:return
	if not field.can_shop(field.human(field.mod.uid)) or key in field.data.owned:return
	if not is_instance_valid(cards.get(key)) or Time.get_ticks_msec()-pending.get(key,-1000)<650:return
	# Only the host knows the latest balance after a vanilla purchase.
	pending[key]=Time.get_ticks_msec()
	field.request(key)

func refused(field,key)->bool:
	if not pending.has(key) and (key=="" or key!=kits.pending):return false
	var balance=field.data.cash
	if field.mod.is_host():balance=field.cash(field.mod.uid)
	elif is_instance_valid(field.mod.gm.cash_label):balance=field.mod.gm.cash_label.text.to_int()
	if key==kits.pending:return kits.refused(balance)
	var sent=pending[key]
	pending.erase(key)
	var card=cards.get(key)
	if not is_instance_valid(card) or not card.is_visible_in_tree() or Time.get_ticks_msec()-sent>1500:return false
	if balance>=card.loaded_equipment.cost:return false
	card.display_cant_afford()
	return true

# When B reopens the panel below a stationary cursor, mouse_entered may
# not fire, particularly for a disabled listing the player already owns.
func refresh_hover(mode,cursor:Vector2):
	if not is_instance_valid(grid) or not grid.is_visible_in_tree():return
	for card in grid.get_children():
		if not card.visible or card.is_queued_for_deletion() or not "loaded_equipment" in card:continue
		if not card.get_global_rect().has_point(cursor):continue
		var eq=card.loaded_equipment
		if eq and mode.equipment_desc_label.text!=eq.desc:
			mode.hovered_equipment(eq)
		return

func sync(field):
	if not field.live() or field.mod.gm.current_phase!=2 or field.data.team not in [1,2]:
		if token:reset()
		return false
	var mode=field.mod.gm
	if not "buy_menu" in mode or not is_instance_valid(mode.buy_menu):return false
	var menu=mode.buy_menu
	var flow=menu.get_node_or_null(FLOW)
	if not is_instance_valid(flow) or not flow.is_inside_tree() or not "equipment_list" in mode:return false
	if token!=field.data.token or not is_instance_valid(grid) or grid!=flow:
		reset()
		grid=flow
		token=field.data.token
	if not template:template=load(SCENE)
	if not template:return false
	kits.sync(field,menu)
	var wanted=field.data.stock.filter(func(k):return k not in Gear.KITS)
	wanted.append("pack")
	for key in Gear.RARE:
		if key not in Gear.KITS and key in field.data.owned and key not in wanted:wanted.append(key)
	for key in cards.keys():
		var card=cards[key]
		if not is_instance_valid(card) or card.is_queued_for_deletion() or card.get_parent()!=grid:
			cards.erase(key)
		elif key not in wanted:
			card.hide()
			card.queue_free()
			cards.erase(key)
	for key in wanted:
		if not DESCRIPTIONS.has(key):continue
		if not cards.has(key):add_item(field,key)
		var card=cards[key]
		if key in field.data.owned and card.amount_owned==0:
			card.increment_amount_owned()
			if pending.has(key):
				pending.erase(key)
				var sound=mode.get_node_or_null("purchase_sfx")
				if sound:sound.play()
			card.disabled=true
			card.modulate=Color(.68,.68,.68)
	layout()
	if Input.mouse_mode==Input.MOUSE_MODE_VISIBLE:refresh_hover(mode,grid.get_global_mouse_position())
	return true
