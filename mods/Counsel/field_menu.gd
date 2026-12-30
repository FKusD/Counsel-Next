extends RefCounted
# Only the lawyers’ office and the shops use this panel.
# No GamemodeManager logic, stock purchase handlers or kit nodes are copied.
const Listings=preload("res://mods/Counsel/listings.gd")
const Case=preload("res://mods/Counsel/case.gd")
const Roster=preload("res://mods/Counsel/roster.gd")
const Board=preload("res://mods/Counsel/board.gd")
const Gear=preload("res://mods/Counsel/gear.gd")
const NOTES={
	"knife":"Нож для самообороны. Первое нападение лишает защиты.",
	"baton":"Дубинка для самообороны. Первое нападение лишает защиты.",
	"taser":"Шокер для самообороны. Первое нападение лишает защиты.",
	"bandage":"Бинт для остановки кровотечения.",
	"megaphone":"Усиливает голос при переговорах.",
	"radio":"Открывает голосовую связь с другими адвокатами.",
	"bun":"Восстанавливает 8 единиц крови.",
	"pie":"Восстанавливает 15 единиц крови.",
	"coffee":"На 2 мин 30 с скорость +25%, урон и длительность оглушения −25%. Одна чашка за раунд."
}
var root
var brief
var equipment
var back
var description
var cards={}
var phase
var epoch
var bakery=false
var store=""
var page_brief=false
var initial=""
var hover=""

func close():
	if is_instance_valid(root):
		root.hide()
		root.queue_free()
	root=null
	cards.clear()
	hover=""

func attach(field,show_brief,at_till=false):
	var mode=field.mod.gm
	if at_till:
		if mode.current_phase!=3 or not field.in_shop(field.mod.uid):return false
	elif field.data.team!=4:return false
	bakery=at_till
	store=field.shop_for(field.mod.uid) if bakery else ""
	if not "buy_menu" in mode or not is_instance_valid(mode.buy_menu):return false
	var source=mode.buy_menu
	if not source.has_node(Listings.FLOW) or not source.is_node_ready():return false
	if field.data.team==4 and field.mod.local.get("team")!=4:return false
	phase=mode.current_phase
	epoch=field.mod.local.get("epoch",0)
	root=Control.new()
	root.name="FieldEquipment"
	field.hud.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left=source.offset_left
	root.offset_right=source.offset_right
	root.offset_top=source.offset_top
	root.offset_bottom=source.offset_bottom
	var bg=source.get_node("buy_menu_background").duplicate(0)
	root.add_child(bg)
	var stamp=bg.get_node("police_stamp_texturerect")
	stamp.visible=field.data.team!=1
	bg.get_node("bandit_stamp_texturerect").visible=field.data.team==1
	if field.data.team==4:
		stamp.texture=Roster.emblem()
		stamp.modulate=Color(1,1,1,.16)
		stamp.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		stamp.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		stamp.size=Vector2(490,490)
		stamp.position=Vector2(30,30)
	equipment=source.equipment_selection_panel.duplicate(0)
	root.add_child(equipment)
	equipment.position=Vector2.ZERO
	equipment.modulate=Color.WHITE
	equipment.get_node("saved_equipment_popup").hide()
	for child in equipment.get_node("equipment_listing_flowbox").get_children():child.free()
	description=equipment.get_node("equipment_description_panel/equipment_desc_label")
	description.visible_ratio=1.0
	brief=null
	if field.data.team==4 and not field.mod.local.get("info",{}).is_empty():
		brief=source.briefing_panel.duplicate(0)
		root.add_child(brief)
		brief.position=Vector2.ZERO
		brief.modulate=Color.WHITE
		brief.get_node("briefing_title_label").text="АДВОКАТЫ"
		update_brief(field)
	var next=source.continue_button.duplicate(Node.DUPLICATE_SCRIPTS)
	back=source.back_button.duplicate(Node.DUPLICATE_SCRIPTS)
	for arrow in [next,back]:
		root.add_child(arrow)
		arrow.disabled=false
		arrow.modulate=Color.WHITE
	next.show()
	next.pressed.connect(advance.bind(field))
	back.pressed.connect(page.bind(true))
	page(show_brief)
	return true

func page(show_brief):
	page_brief=show_brief and is_instance_valid(brief)
	if is_instance_valid(brief):brief.visible=page_brief
	equipment.visible=not page_brief
	back.visible=not page_brief and is_instance_valid(brief)

func advance(field):
	if page_brief:page(false)
	else:field.close()

func update_brief(field):
	var info=field.mod.local.get("info",{})
	if not is_instance_valid(brief) or info.is_empty():return
	var label=brief.get_node("scenario_label")
	label.text=info.title.to_upper()
	label.modulate=Board.GOLD
	var goal=info.goal
	if info.has("secret"):goal+="\n"+info.secret[0]+"  +"+Board.rub(info.secret[1])
	var body=brief.get_node("briefing_description_vbox")
	if body.get_child_count()!=1 or body.get_child(0).text!=goal:field.mod.write_goal(body,goal)

func show_note(key):
	if not is_instance_valid(description):return
	hover=key
	description.text=NOTES.get(key,Listings.DESCRIPTIONS.get(key,initial))

func add(field,key):
	var mode=field.mod.gm
	var eq=mode.equipment_list["plank" if field.data.team==1 else "megaphone"].duplicate()
	eq.id="counsel_"+key
	if field.data.team==4:eq.color=Board.GOLD
	if key in Case.SHOP:
		eq.name=Case.SHOP[key][0].to_upper()
		eq.cost=Case.SHOP[key][1]
	else:
		eq.name=Listings.title(key)
		eq.cost=Gear.PRICE[key]
	var card=load(Listings.SCENE).instantiate()
	equipment.get_node("equipment_listing_flowbox").add_child(card)
	card.load_equipment(eq)
	card.icon.texture=field.listings.art.icon(key,field)
	Listings.fit(card,Vector2(240,144))
	card.price_banner.visible=true
	card.owned_banner.visible=true
	card.mouse_entered.connect(show_note.bind(key))
	card.mouse_exited.connect(show_note.bind(""))
	card.pressed.connect(choose.bind(field,key,field.data.token))
	cards[key]=card

func choose(field,key,token):
	if not field.open or not field.live() or field.data.token!=token or field.mod.gm.current_phase!=phase:return
	if not cards.has(key) or cards[key].disabled:return
	if field.data.team==4 and field.mod.local.get("epoch")!=epoch:return
	if key in Case.SHOP:
		if field.mod.local.funds<Case.SHOP[key][1]:
			cards[key].display_cant_afford()
			return
		field.mod._request("buy",key)
	elif key in Gear.PRICE and (field.mod.local.funds if field.data.team==4 else field.data.cash)<Gear.PRICE[key]:
		cards[key].display_cant_afford()
		field.request("refresh")
	else:field.request(key)

func sync(field):
	if phase!=field.mod.gm.current_phase:
		field.close()
		return
	var data=field.data
	var lawyer=data.team==4
	var local=field.mod.local
	if lawyer and (local.get("epoch")!=epoch or not local.get("active",false)):
		field.close()
		return
	var offers=[]
	var notes=PackedStringArray()
	if bakery:
		if phase!=3 or field.shop_for(field.mod.uid)!=store:
			field.close()
			return
		offers=["pack"] if store=="Grocery" else ["bun","pie","coffee"]
		notes.append(("Гастроном № 17   " if store=="Grocery" else "Булочная Вольчека   ")+Board.rub(local.funds if lawyer else data.cash))
	elif lawyer:
		update_brief(field)
		notes.append("Бюро   "+Board.rub(local.funds))
		for key in Case.SHOP:
			if key in local.stock:offers.append(key)
	else:
		field.close()
		return
	if phase==2:offers.append("pack")
	if field.power.info()!="":notes.append(field.power.info())
	initial="   ·   ".join(notes)
	for key in cards.keys():
		if key not in offers:
			cards[key].hide()
			cards[key].queue_free()
			cards.erase(key)
			if hover==key:hover=""
	for key in offers:
		if not cards.has(key):add(field,key)
		var card=cards[key]
		var owned=key in (local.items if key in Case.SHOP else data.owned)
		if owned and not card.disabled:
			card.increment_amount_owned()
			card.disabled=true
			card.modulate=Color(.68,.68,.68)
	show_note(hover)
