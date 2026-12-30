extends RefCounted
# Hostage uses one zero-based kit index per player. Slot 3 is the special tier.
const Gear=preload("res://mods/Counsel/gear.gd")
const FOURTH=3
const PRIMARY={"rpg":"rpg","bazooka":"counsel_bazooka","fpv":"counsel_remote"}
const NAMES={"rpg":"ГРАНАТОМЁТЧИК","bazooka":"ГРАНАТОМЁТЧИК","fpv":"ОПЕРАТОР FPV"}
const HELP={
	"rpg":"РПГ-26 на один выстрел. ПМ с магазином, дошлите патрон. Один комплект на команду.",
	"bazooka":"Базука на один выстрел. ПМ с магазином, дошлите патрон. Один комплект на команду.",
	"fpv":"Пульт на один вылет до 38 с. Действие руки после подготовки. ПМ с магазином, дошлите патрон."
}
var cards={}
var stock=[]
var previous={}
var chosen=""
var pending=""
var sent_at=0

static func issue(field,h,key)->bool:
	var mode=field.mod.gm
	var id=h.id
	if mode.current_phase!=2 or mode.get_player_stat(id,"kit_index")!=-1:return false
	if id in mode.distributed_kit_player_ids:return false
	if (key=="rpg" and field.roster[id]!=1) or (key=="bazooka" and field.roster[id]!=2):return false
	var globals=field.mod.globals
	if not globals.object_list.has("magazine_pm") or not globals.object_list.has(PRIMARY[key]) or not globals.object_list.has("pm"):return false
	var index=FOURTH
	# Reserve the slot before spawning. A failed second spawn must not grant a free primary.
	mode.set_player_stat(id,"kit_index",index)
	var primary=globals.spawn_and_equip_object(PRIMARY[key],id,h.get_path(),0)
	if not is_instance_valid(primary):
		mode.set_player_stat(id,"kit_index",-1)
		return false
	# Attach before stowing. A holstered weapon can be removed from physics.
	var pm=globals.spawn_object("pm",id,h.hips.global_position)
	if not is_instance_valid(pm):
		field.extras.consume(primary)
		mode.set_player_stat(id,"kit_index",-1)
		return false
	if not is_instance_valid(Gear.load_pm(field,pm,id)):
		globals.remove_object(pm)
		field.extras.consume(primary)
		mode.set_player_stat(id,"kit_index",-1)
		return false
	field.mod.net.send(id,h,"RPC_equip_item",[0,pm.get_path()])
	# Already issued. Both end-of-setup distribution and late requests must be idempotent.
	# Only this side's fourth kit has already been issued. Keep the opposite
	# side's vanilla loadout intact, including when a teammate joins late.
	if not mode.loadouts.has(index):mode.loadouts[index]=[{},{}]
	mode.loadouts[index][field.roster[id]-1]={}
	mode.distributed_kit_player_ids.append(id)
	if key=="fpv":field.gear.drones[id]=primary
	return true

func reset():
	for key in cards:
		var card=cards[key]
		if not is_instance_valid(card):continue
		card.price_label.text=previous.price
		card.purchased_label.text=previous.purchased
		card.purchased_label.hide()
		if stock.size()==5 and is_instance_valid(stock[0].get_ref()) and stock[0].get_ref().kit_listing_1:
			card.toggle_enabled(stock[0].get_ref().kit_listing_1.enabled)
		card.other_item_label.visible=previous.other
		card.other_container.visible=previous.items
		card.name_label.label_settings=previous.settings
		if card.loaded_kit_name==NAMES[key] and stock.size()==5:
			var mode=stock[0].get_ref()
			if is_instance_valid(mode) and mode.kit_listing_4==card:
				card.load_kit(stock[1],stock[2],stock[3],stock[4])
	cards.clear()
	previous.clear()
	chosen=""
	pending=""

func replace_fourth(field,card,key):
	if cards.is_empty():
		previous={"price":card.price_label.text,"purchased":card.purchased_label.text,
			"other":card.other_item_label.visible,"items":card.other_container.visible,"settings":card.name_label.label_settings}
	var loadout={0:["" if key=="fpv" else "rpg","pm"],1:[],2:[],3:[]}
	card.load_kit(loadout,NAMES[key],HELP[key],field.mod.gm.kit_list.special_commander.color)
	# cost belongs to the host's shared gamemode, and must stay at the vanilla
	# price for the opposite side. The mod checks and charges its own price.
	card.price_label.text="%dP"%Gear.PRICE[key]
	card.primary_item_label.show()
	card.primary_item_label.text="ПУЛЬТ FPV" if key=="fpv" else Gear.NAMES[key].to_upper()
	card.secondary_item_label.text="ПМ"
	card.other_item_label.hide()
	card.other_container.hide()
	if key=="fpv":
		var icon=TextureRect.new()
		icon.texture=field.listings.art.icon("fpv",field)
		card.primary_item_container.add_child(icon)
	if card.name_label.label_settings:
		card.name_label.label_settings=card.name_label.label_settings.duplicate()
		card.name_label.label_settings.font_size=22
	cards[key]=card

func order(field,key,token):
	if not field.live() or field.mod.gm.current_phase!=2 or field.data.token!=token:return
	if pending==key and Time.get_ticks_msec()-sent_at<650:return
	if not cards.has(key) or not cards[key].enabled or chosen!="" or key not in field.data.stock:return
	if not field.can_shop(field.human(field.mod.uid)):return
	pending=key
	sent_at=Time.get_ticks_msec()
	field.request(key)

func refused(balance):
	var key=pending
	pending=""
	if not cards.has(key) or balance>=Gear.PRICE[key] or Time.get_ticks_msec()-sent_at>1500:return false
	cards[key].RPC_display_cant_afford(0)
	return true

func sync(field,menu):
	var key=field.data.get("fourth","")
	if key not in Gear.KITS:
		if not cards.is_empty():reset()
		return
	var card=menu.get_node_or_null("kit_selection_panel/kit_listing4")
	if not is_instance_valid(card) or not card.is_node_ready():return
	if not cards.is_empty() and cards.get(key)!=card:reset()
	if cards.is_empty() or card.loaded_kit_name!=NAMES[key]:
		replace_fourth(field,card,key)
	if key in field.data.owned:
		if chosen!=key:
			chosen=key
			pending=""
			card.purchased_label.text=previous.purchased
			card.RPC_display_purchased(0)
		for index in range(1,5):
			var base=field.mod.gm.get("kit_listing_"+str(index))
			if base.enabled:base.toggle_enabled(false)
		card.purchased_label.show()
	elif key not in field.data.stock:
		pending=""
		card.toggle_enabled(false)
		card.purchased_label.text="ЗАНЯТО"
		card.purchased_label.show()
	else:
		var enabled=field.mod.gm.kit_listing_1.enabled
		if enabled!=card.enabled:card.toggle_enabled(enabled)
