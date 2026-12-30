extends RefCounted
# Local additions to the inventory, briefing and settlement screens.
const Board=preload("res://mods/Counsel/board.gd")
const Gear=preload("res://mods/Counsel/gear.gd")
const TITLES={"file":"Справочник","evidence":"Красное досье","contract":"Договор"}
var mod
var textures={}
var strip
var inventory
var version=0
var statement
var page
var reading=""
var draft=1500
var signature=[]
var actions_box
var displayed=[]

static func kind(item):
	if is_instance_valid(item) and str(item.name).begins_with("object_counsel_"):
		for k in TITLES:
			if str(item.name).begins_with("object_counsel_"+k+"_"):return k
	return ""

static func held(h,obj):
	if not is_instance_valid(h) or not is_instance_valid(obj):return false
	for arm in [h.armR_manager,h.armL_manager]:
		if is_instance_valid(arm) and arm.attached_item==obj and obj.anchor_master==arm:return true
	return false

static func holding(h,key):
	for arm in [h.armR_manager,h.armL_manager]:
		if is_instance_valid(arm) and kind(arm.attached_item)==key and held(h,arm.attached_item):return true
	return false

func icon(item):
	var key=kind(item)
	if key=="":
		key="vest" if mod.is_vest(item) else mod.field.extras.kind(item)
	if key=="":return null # Launcher, PM and stun gun retain their base art.
	if textures.has(key):return textures[key]
	var img
	if key in TITLES:
		img=Image.create_empty(32,38,false,Image.FORMAT_RGBA8)
		var ink=Color("261f19")
		img.fill_rect(Rect2i(1,1,30,36),ink)
		img.fill_rect(Rect2i(3,3,26,32),Color("ebdbb7"))
		if key=="contract":
			img.fill_rect(Rect2i(9,7,14,2),ink)
			for y in range(12,25,3):img.fill_rect(Rect2i(6,y,20,1),Color("88745b"))
			img.fill_rect(Rect2i(6,30,10,1),ink)
			img.fill_rect(Rect2i(20,26,6,6),Color("ad382c"))
		else:
			img.fill_rect(Rect2i(2,2,28,32),Color("973b32" if key=="evidence" else "28524a"))
			img.fill_rect(Rect2i(5,2,2,32),ink)
			img.fill_rect(Rect2i(9,7,18,8),Color("f1dcad"))
			for y in [9,12]:img.fill_rect(Rect2i(12,y,12,1),ink)
			img.fill_rect(Rect2i(12,27,12,2),Color("c49b58"))
	else:
		var src=mod._vest_icon() if key=="vest" else mod.field.extras.item_texture(key)
		img=src.get_image()
		img.clear_mipmaps()
		var width={"vest":48,"scope":48,"remote":48,"pack":36,"silencer":52}[key]
		img.resize(width,width,Image.INTERPOLATE_LANCZOS)
	textures[key]=ImageTexture.create_from_image(img)
	return textures[key]

func close():
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	page=null
	reading=""

func reset():
	close()
	for node in [strip,statement]:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	strip=null
	statement=null
	draft=1500
	signature=[]

static func button(parent,title,action):
	var b=load("res://interface/custom_button.tscn").instantiate()
	b.text=title
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",18)
	b.custom_minimum_size=Vector2(maxf(128,b.get_minimum_size().x+42),36)
	b.size_flags_horizontal=Control.SIZE_SHRINK_END
	b.add_theme_color_override("font_hover_color",Board.GOLD)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

# In the stock interface hand icons and the return area can still receive
# clicks while closed or sliding away. Ignore only new presses during GUI
# dispatch. Keep ordinary input, queued hotkeys and in-progress drag releases.
class InventoryClicks:
	extends Node
	var bag
	var catcher
	func _ready():
		for hand in [bag.inventory_item_capture_hand_l,bag.inventory_item_capture_hand_r]:
			if is_instance_valid(hand):hand.inventory_item_cleared.connect(on_clear.bind(hand))

	func on_clear(icon,hand):
		if not is_instance_valid(bag) or bag.is_open or not is_instance_valid(icon) or not is_instance_valid(icon.item):return
		var destination="return" if not is_instance_valid(icon.capture_master) else ("mouse" if icon.capture_master==hand else "slot")
		print("[Counsel] hand cleared while closed: ",icon.item.id," ",hand.name," ",destination)

	func _input(event):
		if not (event is InputEventMouseButton and event.pressed):return
		if not is_instance_valid(bag) or bag.is_open:return
		skip_press(catcher)
		for hand in [bag.inventory_item_capture_hand_l,bag.inventory_item_capture_hand_r]:
			if not is_instance_valid(hand) or not is_instance_valid(hand.inventory_item):continue
			skip_press(hand.inventory_item.find_child("input_detector",true,false))

	func skip_press(control):
		if not is_instance_valid(control) or control.mouse_filter==Control.MOUSE_FILTER_IGNORE:return
		var previous=control.mouse_filter
		control.mouse_filter=Control.MOUSE_FILTER_IGNORE
		control.set_deferred("mouse_filter",previous)

static func protect_hands(bag):
	if not "inventory_display" in bag or not is_instance_valid(bag.inventory_display):return
	var display=bag.inventory_display
	if display.has_node("CounselInventoryClicks"):return
	var clicks=InventoryClicks.new()
	clicks.name="CounselInventoryClicks"
	clicks.bag=bag
	clicks.catcher=display.get_node_or_null("double_click_catcher")
	display.add_child(clicks)

func hide_when_closed():
	if is_instance_valid(strip) and strip.visible and (not is_instance_valid(inventory) or not inventory.is_open):
		strip.hide()

func tick():
	var s=mod.local
	if not s.get("result",{}).is_empty():
		if is_instance_valid(strip):strip.hide()
		var win=mod.gm.get_node_or_null("interface/win_screen")
		if is_instance_valid(win) and not is_instance_valid(statement):
			statement=button(win,"ИТОГИ СДЕЛКИ",show.bind("result"))
			statement.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			statement.position+=Vector2(-24,18)
		return
	if not mod.field.live():return
	var h=mod.field.human(mod.uid)
	if not mod.field.able(h) or not "inventory" in h or not is_instance_valid(h.inventory):
		if mod.opened:mod.hide_overlay()
		if is_instance_valid(strip):strip.hide()
		return
	protect_hands(h.inventory)
	if mod.opened and reading in TITLES and not holding(h,reading) and not (reading=="file" and not s.get("facts",{}).is_empty()):
		mod.hide_overlay()
	if h.inventory.is_open and "inventory_display" in h.inventory and is_instance_valid(h.inventory.inventory_display):
		dock(h.inventory.inventory_display,h)

func dock(display,h):
	inventory=h.inventory
	var s=mod.local
	var data=mod.field.data
	var entries=[]
	var status=[]
	if not s.get("info",{}).is_empty():entries.append(["ЗАДАЧА","brief"])
	if not s.get("facts",{}).is_empty():entries.append(["СПРАВОЧНИК","file"])
	for key in ["evidence","contract"]:
		if holding(h,key):entries.append([TITLES[key].to_upper(),key])
	if data.team==4:
		status.append(Board.rub(s.get("funds",0)))
		status.append("Под защитой" if s.get("protected",false) else "Без защиты")
	if "vest" in data.owned:
		var armor=data.get("armor",{}).get(mod.uid,[])
		status.append("Бронежилет вне слотов" if armor.is_empty() else "Бронежилет в слоте %d"%armor[0])
	if is_instance_valid(strip) and strip.get_parent()==display and signature==[entries,status]:
		strip.show()
		return
	if is_instance_valid(strip):
		strip.hide()
		strip.queue_free()
	signature=[entries,status]
	strip=HBoxContainer.new()
	strip.name="ScenarioActions"
	display.add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	strip.grow_horizontal=Control.GROW_DIRECTION_BOTH
	strip.position.y=104
	strip.add_theme_constant_override("separation",10)
	for entry in entries:button(strip,entry[0],show.bind(entry[1]))
	if not status.is_empty():
		var label=Label.new()
		label.text="   ".join(status)
		label.add_theme_constant_override("outline_size",5)
		strip.add_child(label)

func inspect(arm,_other,obj):
	if not is_instance_valid(arm) or not is_instance_valid(arm.human) or arm.human.id!=mod.uid:return
	if held(arm.human,obj) and not arm.human.inventory.is_open:show(kind(obj))

func show(key):
	var s=mod.local
	if mod.opened or s.is_empty() or mod.field.blocks():return
	if not "buy_menu" in mod.gm or not is_instance_valid(mod.gm.buy_menu):return
	var source=mod.gm.buy_menu
	if not source.is_node_ready() or not "briefing_panel" in source:return
	if key=="result":
		if s.result.is_empty():return
	else:
		var h=mod.field.human(mod.uid)
		if not mod.field.live() or not mod.field.able(h) or not s.active:return
		if key=="file" and s.facts.is_empty():return
		if key in ["contract","evidence"] and not holding(h,key):return
		if key=="contract" and s.offer.is_empty():return
		if h.inventory.is_open:h.inventory.close()
	reading=key
	version=s.offer.get("version",0)
	mod.old_mouse=Input.mouse_mode
	mod.opened=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	page=Control.new()
	mod.board.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_left=source.offset_left
	page.offset_right=source.offset_right
	page.offset_top=source.offset_top
	page.offset_bottom=source.offset_bottom
	var bg=source.get_node("buy_menu_background").duplicate(0)
	page.add_child(bg)
	for node in bg.get_children():
		if "stamp" in str(node.name):node.visible=false
	var panel=source.briefing_panel.duplicate(0)
	page.add_child(panel)
	panel.position=Vector2.ZERO
	panel.modulate=Color.WHITE
	panel.show()
	panel.get_node("briefing_description_vbox").free()
	var title=panel.get_node("briefing_title_label")
	title.text=TITLES.get(key,"Итоги раунда" if key=="result" else "Задание").to_upper()
	var sub=panel.get_node("scenario_label")
	sub.modulate=Board.GOLD
	sub.text=s.info.get("title","").to_upper()
	var scroll=ScrollContainer.new()
	panel.add_child(scroll)
	scroll.position=Vector2(70,182)
	scroll.size=Vector2(875,292)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var body=VBoxContainer.new()
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",10)
	scroll.add_child(body)
	fill(body,sub,key,s)
	if key=="brief" and mod.gm.current_phase==3:mod.field.request("refresh")
	var arrow=source.continue_button.duplicate(Node.DUPLICATE_SCRIPTS)
	page.add_child(arrow)
	arrow.disabled=false
	arrow.modulate=Color.WHITE
	arrow.show()
	arrow.pressed.connect(mod.hide_overlay)

static func line(body,msg,highlight=false):
	var label=Label.new()
	body.add_child(label)
	label.text=msg
	label.add_theme_font_size_override("font_size",20)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	if highlight:label.modulate=Board.GOLD

func send(action,val):
	mod.hide_overlay()
	mod._request(action,val)

func offer(box):
	box.apply()
	draft=int(box.value)
	send("offer",draft)

func fill(body,sub,key,s):
	var o=s.offer
	var info=s.info
	if key=="result":
		sub.text="РАСЧЁТ ВЫПЛАТ"
		report(body,s)
		return
	if key=="contract":
		sub.text="ВЫКУП   "+Board.rub(o.amount)
		for side in [1,2]:
			line(body,("Зеленомаш" if side==1 else "SMOG")+("   Подписано" if side in o.signed else "   Ожидается подпись"))
		if s.team in [1,2] and s.team not in o.signed:
			button(body,"Подписать за свою команду",send.bind("sign",o.version))
		line(body,"Передайте договор второй стороне. Подписи не переводят деньги.",true)
		return
	if key=="file":
		var f=s.facts
		sub.text="УСЛОВИЯ ОБМЕНА"
		line(body,"Заложник   "+(Board.rub(f.hostage) if f.hostage>=0 else "Скрыто")+"      Сумка   "+(Board.rub(f.bag) if f.bag>=0 else "Нет сумки"),true)
		if s.team==4 and o.get("signed",{}).size()<2:
			var row=HBoxContainer.new()
			body.add_child(row)
			row.alignment=BoxContainer.ALIGNMENT_END
			var box=SpinBox.new()
			box.min_value=1
			box.max_value=999999
			box.value=draft
			box.suffix="₽"
			box.custom_minimum_size.x=200
			row.add_child(box)
			button(row,"Составить договор" if o.is_empty() else "Заменить договор и сбросить подписи",offer.bind(box))
			line(body,"Передайте экземпляр представителям обеих команд.")
		if not o.is_empty():line(body,"Договор   "+Board.rub(o.amount)+"    Подписи   %d/2"%o.signed.size())
		line(body,"SMOG    "+str(f.police_goal))
		line(body,"Зеленомаш    "+str(f.band_goal))
		if f.has("hint") and (s.team!=4 or info.is_empty()):line(body,str(f.hint))
		return
	if key=="brief":
		line(body,info.goal,true)
		actions_box=VBoxContainer.new()
		body.add_child(actions_box)
		displayed=[]
		refresh_actions()
		if info.has("secret"):line(body,info.secret[0]+"   +"+Board.rub(info.secret[1]))
	else:
		sub.text="КОМПРОМАТ"
		line(body,"Передавайте папку из рук в руки. Для продажи сначала подтвердите предложение.")
	if mod.gm.current_phase==3:
		for op in info.get("ops",{}):
			if (op in ["burn","approve"])!=(key=="evidence"):continue
			button(body,info.ops[op],send.bind("mission",op))
	for msg in info.get("notes",[]):line(body,msg)

func report(body,s):
	var r=s.result
	for side in [1,2]:
		var title="Зеленомаш" if side==1 else "SMOG"
		if side in s.fines:title+="   −75%" if s.counts[side]>=2 else "   −50%"
		line(body,title+"    "+Board.rub(r.gross[side])+" → "+Board.rub(r.net[side])+"    Всего   "+Board.rub(r.totals[side]),true)
		if r.has("jobs"):
			line(body,Board.Mission.NAMES[r.jobs[side]]+"   +"+Board.rub(r.awards[side])+("    Бюро   −"+Board.rub(r.charges[side]) if r.get("bureau",true) else ""))
			if side==2 and r.vip_lost:line(body,"Гибель VIP обнулила выплату")
	if not r.get("bureau",true):return
	line(body,"Гонорар   "+Board.rub(r.base)+" + "+Board.rub(r.bonus)+" = "+Board.rub(r.fee),true)
	if r.deal:line(body,"Обмен   +250 ₽")
	for k in r.get("fees",{}):line(body,k+"   +"+Board.rub(r.fees[k]))
	if s.team==4:
		if r.has("fees"):line(body,("Выполнено   " if "Поручение" in r.fees else "Не выполнено   ")+Board.Mission.Deck.TASKS[r.task][0])
		line(body,"Наличные   "+Board.rub(s.get("pocket",0))+"    На счету   "+Board.rub(s.funds))


func operate(key):
	mod.hide_overlay()
	mod.field.request("op_"+key)

# Keep the existing briefing and scroll position when a network update arrives.
func refresh_actions():
	if reading!="brief" or not is_instance_valid(actions_box) or not is_instance_valid(page):return
	var ui=mod.field.ops.ui
	var weather=mod.field.power.info()
	var next=[weather,ui.get("actions",{})]
	for k in ["team","personal","inside","note","alert","record","bail","check","event","intel"]:next.append(ui.get(k))
	if displayed==next:return
	displayed=next.duplicate(true)
	for child in actions_box.get_children():
		actions_box.remove_child(child)
		child.queue_free()
	if weather!="":line(actions_box,weather)
	if ui.has("team"):
		var t=ui.team
		line(actions_box,t[2]+"   +"+Board.rub(t[1]),true)
		line(actions_box,t[3])
	for key in ["personal","inside"]:
		if key in ui:
			var item=ui[key]
			line(actions_box,("Лично" if key=="personal" else item[3])+"   +"+Board.rub(item[1]),true)
			line(actions_box,item[2]+" Условие выплаты — выжить.")
	for key in ["note","alert","record","bail","check","event","intel"]:
		if key in ui:line(actions_box,ui[key],true)
	for k in ui.get("actions",{}):
		var control=button(actions_box,ui.actions[k],operate.bind(k))
		var icon=task_icon(k)
		if icon:
			control.icon=icon
			control.custom_minimum_size.x+=32

var task_art={}
func task_icon(action):
	var key=""
	match action.get_slice("_",0):
		"give","write","erase":key="record"
		"seal":key="seal"
		"car":
			match action.get_slice("_",1):
				"give","take","pick","lock","street":key="keys"
				"fix":key="wrench"
	if key=="":return null
	if not task_art.has(key):
		var img=Image.new()
		var path="res://mods/Counsel/task_icons/"+key+".png"
		if not FileAccess.file_exists(path) or img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:return null
		task_art[key]=ImageTexture.create_from_image(img)
	return task_art[key]
