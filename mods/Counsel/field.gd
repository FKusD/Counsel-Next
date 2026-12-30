extends Node
const PropModels=preload("res://mods/Counsel/prop_models.gd")
# The host owns all prices, assignments, vehicle seats and world events.
const Watch=preload("res://mods/Counsel/watch.gd")
const Gear=preload("res://mods/Counsel/gear.gd")
const Board=preload("res://mods/Counsel/board.gd")
const Motion=preload("res://mods/Counsel/motion.gd")
const Protocol=preload("res://mods/Counsel/host.gd")
var gear=Gear.new()
const Coffee=preload("res://mods/Counsel/coffee.gd")
var coffee=Coffee.new()
var extras=preload("res://mods/Counsel/accessories.gd").new()
var ride=Motion.new()
var arcade=preload("res://mods/Counsel/yard/arcade.gd").new()
var stash=preload("res://mods/Counsel/yard/cache.gd").new()
var neighbours=preload("res://mods/Counsel/yard/neighbours.gd").new()
var tolik=preload("res://mods/Counsel/yard/tolik.gd").new()
var ladder=preload("res://mods/Counsel/yard/ladder.gd").new()
const Lighting=preload("res://mods/Counsel/lighting.gd")
var power=Lighting.new()
var ops=preload("res://mods/Counsel/operations.gd").new()
var mod
var data={}
var roster={}
var hud
var open=false
var old_mouse=0
var ticking=0.0
var latch=false
var inventory_pending=null
var telephone
var watch_node
var protective={}
var sent_vest=[]
var retry_vest=0
var last_action={}
var last_order={}
var field_revision=0
var last_refresh={}
var hint
var wallet
var wallet_until=0
var sent_cash={}
var last_payment={}
var listings=preload("res://mods/Counsel/listings.gd").new()
var field_menu=preload("res://mods/Counsel/field_menu.gd").new()
var brief_token=0
var changed=false
var last_phase=-1
var shown=0
var register_point
var till
var grocery_till
var grocery_point
var rng=RandomNumberGenerator.new()
func _ready():
	rng.randomize()
	ops.field=self
	ops.motor.setup(ops)
	power.field=self
	ride.field=self
	extras.field=self
	hud=Board.new()
	hud.layer=101
	add_child(hud)
	hint=Board.label(hud,"",15,Board.GOLD)
	hint.add_theme_stylebox_override("normal",Board.style(Board.PANEL,8,4))
	hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hint.hide()
	wallet=Board.label(hud,"",16,Board.GOLD)
	wallet.add_theme_stylebox_override("normal",Board.style(Board.PANEL,8,4))
	wallet.mouse_filter=Control.MOUSE_FILTER_IGNORE
	wallet.position=Vector2(16,16)
	wallet.hide()

func live()->bool:
	return not data.is_empty() and is_instance_valid(mod.gm) and mod.gm.current_phase in [2,3] and is_instance_valid(mod.net) and mod.lobby==data.room

func begin(players):
	reset()
	if not mod.is_host():return
	if not mod.is_modded():
		mod.notice("Магазин Counsel отключён. Создайте лобби Modded.",8500)
		return
	for id in mod.participants():
		if mod.version(id)!=Protocol.PROTOCOL:
			mod.notice("Магазин Counsel отключён. Не все участники подтвердили "+Protocol.PROTOCOL+".",8500)
			return
	roster=players.duplicate()
	if is_instance_valid(mod.gm.level):
		arcade.mount(mod.gm.level,self)
		stash.mount(mod.gm.level,self)
		if is_instance_valid(stash.root):stash.draw(rng)
	var court=Lighting.location(mod.gm.level)=="dvor17"
	gear.begin(roster,rng.randi_range(1,2147483646),rng,court)
	if is_instance_valid(ops.real()) and mod.globals.object_list.has("duffel_bag"):gear.stock[2].append("dummy")
	ride.setup()
	power.setup(Lighting.pick_period(rng,court),power.weather.draw(rng.randi_range(0,99),court))
	if ride.fleet.slots.is_empty():
		gear.stock[1].erase("sedan")
		gear.stock[2].erase("van")
	publish()

func reset():
	arcade.reset()
	stash.reset()
	tolik.reset()
	neighbours.reset()
	ladder.reset()
	coffee.reset()
	inventory_pending=null
	if is_instance_valid(till):till.queue_free()
	till=null
	register_point=null
	if is_instance_valid(grocery_till):grocery_till.queue_free()
	grocery_till=null
	grocery_point=null
	ops.reset()
	power.reset()
	extras.reset()
	close()
	data.clear()
	roster.clear()
	last_action.clear()
	last_order.clear()
	field_revision=0
	last_refresh.clear()
	sent_cash.clear()
	last_payment.clear()
	wallet_until=0
	if is_instance_valid(wallet):wallet.hide()
	latch=false
	changed=false
	last_phase=-1
	if is_instance_valid(telephone):
		telephone.transmitting_human_id=0
		telephone.audio_data_pairs.clear()
	gear.token=0
	gear.fourth.clear()
	if is_instance_valid(hint):hint.hide()
	listings.reset()
	brief_token=0
	if is_instance_valid(watch_node):watch_node.queue_free()
	watch_node=null
	for id in protective.keys(): strip_armor(id)
	sent_vest=[]
	retry_vest=0
	gear.worn.clear()
	ride.reset()

func decorate(n):
	if str(n.name).begins_with("object_counsel_") and "inventory_name" in n:
		Gear.dress.call_deferred(n)
		extras.dress.call_deferred(n)

func human(id):
	return mod.globals.get_human_by_id(id) if is_instance_valid(mod.globals) else null

static func able(h)->bool:
	return is_instance_valid(h) and h.alive and not h.is_arrested and not h.is_stunned and h.consciousness>.32

func cash(id)->int:
	if roster.get(id)==4:return mod.service.game.funds.get(id,0)
	return int(mod.gm.get_player_stat(id,"cash"))

func pay(id,amount,reason):
	if not mod.is_host() or id not in roster:return
	var balance=cash(id)+amount
	if roster[id]==4:
		mod.service.game.funds[id]=balance
		mod.service.game.revision+=1
		mod._publish()
	else:
		mod.gm.set_player_stat(id,"cash",balance)
		mod.net.send(id,mod.gm,"RPC_update_player_cash",[balance,amount,reason])
	last_payment[id]=[balance,amount,reason]
	changed=true

# Native kits, original equipment and bureau transactions bypass pay().
# Compare against the last published value, never a label on the client.
func balance_changed():
	for id in mod.participants():
		if id in roster and sent_cash.has(id) and sent_cash[id]!=cash(id):return true
	return false

func update_receipt(packet,same):
	var amount=packet.get("cash",0)
	if same and data.has("cash") and data.cash!=amount:
		var delta=amount-data.cash
		var receipt=packet.get("payment",[])
		var reason="Баланс"
		if receipt.size()==3 and receipt[0]==amount and receipt[1]==delta:reason=receipt[2]
		wallet.text=reason+"  "+("+" if delta>0 else "")+Board.rub(delta)+"   ·   Остаток "+Board.rub(amount)
		wallet.reset_size()
		wallet_until=Time.get_ticks_msec()+4400
		wallet.show()
	var team=packet.team
	if team not in [1,2] or not ride.fleet.slots.has(team):return
	var cars=packet.get("rig",{}).get("cars",{})
	if not cars.has(team) or (same and data.get("rig",{}).get("cars",{}).has(team)):return
	var mine=packet.get("op",{}).get("motor",{}).get(team,{}).get("key")==mod.uid
	var keys="Ключи у вас. В бою освободите руки и подойдите к левой передней двери." if mine else "Ключи у покупателя."
	mod.notice(ride.fleet.TITLE[team]+" — "+ride.fleet.slots[team][2]+".\n"+keys,7500)

func wallet_tick(now):
	if now<wallet_until:return
	var shopping=data.get("team") in [1,2] and mod.gm.current_phase==2 and is_instance_valid(mod.gm.buy_menu) and mod.gm.buy_menu.is_visible_in_tree()
	wallet.visible=shopping and not mod.opened
	if wallet.visible:
		wallet.text="Баланс  "+Board.rub(data.cash)
		wallet.reset_size()

func publish():
	if not mod.is_host() or not gear.token:return
	changed=false
	field_revision+=1
	var now=Time.get_ticks_msec()
	var drinks=coffee.snapshot(now)
	var smoke_state=extras.snapshot(now)
	for id in mod.participants():
		if mod.version(id)!=Protocol.PROTOCOL:continue
		var team=roster.get(id,0)
		sent_cash[id]=cash(id) if team else 0
		var sync={"arcade":arcade.snapshot(id,Time.get_ticks_msec()),"bay":stash.snapshot(id),"tolik":tolik.snapshot(id),"coffee":drinks,"room":mod.lobby,"token":gear.token,"team":team,"cash":sent_cash[id],"payment":last_payment.get(id,[]),
			"fourth":gear.fourth.get(team,""),"stock":gear.stock.get(team,[]).duplicate(),"owned":gear.bought.get(id,[]).duplicate(),
			"fpv":gear.drones.has(id),"sleeve":gear.sleeve.has(id),"watch":gear.watch!=0,"watch_type":gear.watch_type,
			"revision":field_revision,"smokers":smoke_state,"packs":extras.packs.duplicate(),"armor":gear.worn.duplicate(true),"mods":gear.attachments.duplicate(true),"rig":ride.status(),"grid":power.snapshot(),"op":ops.snapshot(id)}
		if id==mod.uid:receive(sync)
		else:mod.net.send(id,self,"RPC_field",[sync])
	last_payment.clear()

func RPC_field(remote_id:int,packet:Dictionary):
	if mod.net==null or not mod.net.is_member_host(remote_id):return
	mod._sync()
	if packet.get("room")==mod.lobby and mod.is_modded():receive(packet)

func link_phone():
	if is_instance_valid(telephone) or not is_instance_valid(mod.globals) or not "main" in mod.globals:return
	var main=mod.globals.main
	if not is_instance_valid(main) or not "radio_comms_device" in main:return
	var base=main.radio_comms_device
	if not is_instance_valid(base) or not base.is_inside_tree():return
	# Same RPC path on every peer. Each side has its own push-to-talk lock.
	var parent=base.get_parent()
	telephone=parent.get_node_or_null("CounselPhone")
	if not is_instance_valid(telephone):
		telephone=base.duplicate(Node.DUPLICATE_SCRIPTS)
		telephone.name="CounselPhone"
		telephone.voice_title="ТЕЛЕФОН"
		telephone.text_title="ТЕЛЕФОН"
		parent.add_child(telephone)

func receive(packet):
	var index=packet.get("watch_type",-1)
	if typeof(index)!=TYPE_INT or index<0 or index>=Watch.MODELS.size():return
	if typeof(packet.get("watch"))!=TYPE_BOOL:return
	var same=not data.is_empty() and data.token==packet.token
	var fresh_cup=same and "coffee" in packet.get("owned",[]) and "coffee" not in data.get("owned",[])
	var taken_before=same and data.watch
	if same:
		if packet.get("revision",0)<data.get("revision",0):return
		# A stale inventory refresh cannot reroll or restore an already taken watch.
		if data.watch_type!=index or (taken_before and not packet.watch):return
	link_phone()
	if data.get("token",0)!=packet.token:
		if not mod.is_host():
			reset()
			ride.setup()
	if same and data.get("bay",{}).get("v",0)>packet.get("bay",{}).get("v",0):return
	var side=packet.get("arcade",{})
	if same and data.get("arcade",{}).get("v",0)>side.get("v",0):return
	if not side.is_empty():
		arcade.receive(self,side,Time.get_ticks_msec())
		if not side.message.is_empty() and side.message!=data.get("arcade",{}).get("message",[]):arcade.announce(self,side.message[1])
	if packet.get("bay",{}).get("mine",false) and not data.get("bay",{}).get("mine",false):
		mod.notice("Монтировка при тебе. Ищи закрытый гараж напротив сквера.")
	if packet.get("bay",{}).get("s")==3 and packet.bay.loot==0 and data.get("bay",{}).get("s")==2:
		var actor=human(mod.uid)
		if able(actor) and actor.hips.global_position.distance_to(Vector3(15.75,1,-9.6))<3.:mod.notice("Пусто. Даже запаску забрали.")
	tolik.transition(self,data.get("tolik",{}),packet.get("tolik",{}))
	update_receipt(packet,same)
	data=packet
	extras.receive_smoke(packet.get("smokers",{}),Time.get_ticks_msec())
	if not mod.is_host():
		ride.receive(data.rig)
		coffee.receive(data.get("coffee",{}),self,Time.get_ticks_msec())
		if data.has("grid"):power.receive(data.grid)
	if fresh_cup:power.ambient.brew()
	var had_job=ops.ui.has("team")
	var knew=ops.ui.has("intel")
	ops.receive(data.get("op",{}))
	if mod.globals.has_method("send_local_system_message"):
		if not had_job and ops.ui.has("team"):
			var extra=" Есть личное поручение." if ops.ui.has("inside") or ops.ui.has("personal") else ""
			mod.globals.send_local_system_message("Инвентарь → Задача • "+ops.ui.team[2]+"."+extra)
		if not knew and ops.ui.has("intel"):mod.globals.send_local_system_message("Инвентарь → Задача • Получены сведения противника.")
	if mod.opened and "papers" in mod:mod.papers.refresh_actions()
	extras.refresh()
	if is_instance_valid(mod.gm):
		sync_watch()
		if not taken_before and data.watch:
			clear_escort()
			protest_line()
	if open:field_menu.sync(self)
	listings.sync(self)

func request(key:String):
	if not live():return
	if mod.is_host():RPC_order(mod.uid,mod.lobby,data.token,key)
	else:mod.net.send(1,self,"RPC_order",[mod.lobby,data.token,key])

func valid(id,room,nonce)->bool:
	return live() and mod.is_host() and room==mod.lobby and nonce==gear.token and id in roster and id in mod.participants() and mod.version(id)==Protocol.PROTOCOL and mod.gm.get_player_stat(id,"team")==roster[id]

func RPC_order(remote_id:int,room:int,nonce:int,key:String):
	if not valid(remote_id,room,nonce):return
	var h=human(remote_id)
	if not able(h):return
	var now=Time.get_ticks_msec()
	if key=="refresh":
		if now-last_refresh.get(remote_id,-1000)<250:return
		last_refresh[remote_id]=now
		publish()
		return
	# Adjacent shop buttons are independent. Limit duplicate clicks on a
	# given listing, keeping the separate action throttle for live play.
	if mod.gm.current_phase==2 and Gear.PRICE.has(key):
		if not last_order.has(remote_id):last_order[remote_id]={}
		if now-last_order[remote_id].get(key,-1000)<110:return
		last_order[remote_id][key]=now
	else:
		if key in ["ladder_up","ladder_down"]:
			# Do not drop a climb just after a light switch or another interaction.
			if not last_order.has(remote_id):last_order[remote_id]={}
			if now-last_order[remote_id].get("ladder",-1000)<180:return
			last_order[remote_id].ladder=now
		else:
			if now-last_action.get(remote_id,-1000)<110 and key not in ["stop","burst","lamp_off"]:return
			last_action[remote_id]=now
	var ok=act(h,key)
	if not ok:
		var message=refusal(remote_id,key)
		if remote_id==mod.uid:show_refusal(key,message)
		else:mod.net.send(remote_id,self,"RPC_refused",[room,nonce,key,message])
	publish()

func refusal(id,key):
	if key in ["ladder_up","ladder_down"]:return ladder.refusal
	if key in ["sedan","van"]:
		var side=roster[id]
		if mod.gm.current_phase!=2:return "Машины продаются во время подготовки."
		if ride.fleet.cars.has(side):return "Машина команды уже куплена."
		if key not in gear.stock.get(side,[]):return "Этой машины нет в продаже."
		if cash(id)>=Gear.PRICE[key]:return "Освободите стоянку и подход к водительской двери. Деньги не списаны."
	if key in Gear.PRICE and cash(id)<Gear.PRICE[key]:
		return "Не хватает "+Board.rub(Gear.PRICE[key]-cash(id))+". Баланс "+Board.rub(cash(id))+"."
	return ""

func RPC_refused(remote_id:int,room:int,nonce:int,key:String,message:String=""):
	if not live() or room!=mod.lobby or data.token!=nonce or not mod.net.is_member_host(remote_id):return
	show_refusal(key,message)

func show_refusal(key,message):
	if key in ["ladder_up","ladder_down"]:ladder.pending_until=0
	if message!="":
		listings.refused(self,key)
		mod.notice(message)
	elif key=="fit":
		mod.notice("Модуль не подходит или уже установлен.")
	elif not listings.refused(self,key):
		mod.notice("Действие недоступно. Проверьте фазу, предметы и расстояние.")

func gripping(h)->bool:
	if not is_instance_valid(mod.gm.hostage):return false
	for part in [h.grabbed_object_L,h.grabbed_object_R]:
		if is_instance_valid(part) and "human" in part and part.human==mod.gm.hostage and mod._near(h.hips,mod.gm.hostage.hips,2.15):return true
	return false

func shop_for(id)->String:
	if not is_instance_valid(mod.gm.level) or not mod.gm.level.has_node("map/Bakery"):return ""
	var h=human(id)
	if not able(h):return ""
	for shop in ["Bakery","Grocery"]:
		var desk=mod.gm.level.get_node_or_null("map/"+shop)
		if not desk:continue
		var p=desk.to_local(h.hips.global_position)
		if absf(p.x)<1.85 and p.z>.16 and p.z<2.35 and p.y> -1.34 and p.y<1.0:return shop
	return ""

func in_shop(id)->bool:
	return shop_for(id)!=""

func empty(h)->bool:
	return not is_instance_valid(h.armR_manager.attached_item) and not is_instance_valid(h.armL_manager.attached_item) and not is_instance_valid(h.grabbed_object_R) and not is_instance_valid(h.grabbed_object_L)

func sidearm(h):
	var item=h.armR_manager.attached_item
	return is_instance_valid(item) and "id" in item and item.id in ["pm","tt","aps"] and not is_instance_valid(h.armL_manager.attached_item) and not is_instance_valid(h.grabbed_object_R) and not is_instance_valid(h.grabbed_object_L)

func act(h,key)->bool:
	var id=h.id
	var team=roster[id]
	var phase=mod.gm.current_phase
	if key=="refresh":return true
	if key in ["ladder_up","ladder_down"]:
		return ladder.request(self,h,1 if key=="ladder_down" else 0)
	if phase==3 and key in ["stop","burst"]:return ride.leave(id,key=="burst")
	if phase==3 and key.begins_with("op_"):return ops.act(h,key.trim_prefix("op_"))
	if ride.running.has(id):return false
	if phase==3 and key.begins_with("yard_"):return arcade.act(self,h,key)
	if phase==3 and key.begins_with("cache_"):return stash.act(self,h,key)
	if phase==3 and key.begins_with("tolik_"):return tolik.act(self,h,key)
	if phase==3:
		match key:
			"seat_0","seat_1","seat_2","seat_3","seat_4","seat_5":return (empty(h) or (key!="seat_0" and sidearm(h))) and ride.enter(h,false,int(key.right(1)))
			"breaker":
				if not power.flip(h):return false
				ops.breaker(id)
				return true
			"lamp_on","lamp_off":return team==2 and power.toggle(id,key=="lamp_on")
			"fly":
				var remote=gear.drones.get(id)
				if not is_instance_valid(remote) or not extras.owned(h,remote):return false
				if remote not in [h.armR_manager.attached_item,h.armL_manager.attached_item] or not ride.enter(h,true):return false
				gear.drones.erase(id)
				extras.consume(remote)
				return true
			"watch":
				if gear.watch or team!=1 or not is_instance_valid(mod.gm.hostage) or not mod.gm.hostage.alive or not is_instance_valid(extras.held_wallet(h)):return false
				gear.watch=id
				pay(id,gear.watch_price,"Часы")
				if mod._live():
					var m=mod.service.game.mission
					m.watch_taken=id
					m.watch_side=team
					mod.service.game.revision+=1
				return true
			"draw":return extras.draw_pair(h)
			"smoke_R","smoke_L":return extras.smoke(h,key=="smoke_L")
	var store=shop_for(id) if phase==3 else ""
	if phase==3 and key=="pack" and store!="Grocery":return false
	if key in ["bun","pie","coffee"] and store!="Bakery":return false
	if not gear.allowed(id,team,key,cash(id),phase,store!=""):return false
	match key:
		"dummy":
			if not ops.dummy(h):return false
		"lamp":
			if team!=2:return false
			power.grant(id)
		"sedan","van":
			if team!=(1 if key=="sedan" else 2) or not ride.fleet.purchase(team):return false
			ops.motor.purchase(team,id)
		"rpg","bazooka","fpv":
			if not listings.kits.issue(self,h,key):return false
		"vest","silencer","scope","pack":
			var object_id="counsel_"+key
			if not mod.globals.object_list.has(object_id):return false
			var obj=mod.globals.spawn_and_equip_object(object_id,id,h.get_path(),0)
			if not is_instance_valid(obj):return false
			if key=="pack":extras.packs[str(obj.get_path())]=3
		"sleeve":
			if not mod.globals.object_list.has("counsel_sleeve") or not mod.globals.object_list.has("magazine_pm"):return false
		"coffee":
			coffee.start(h,Time.get_ticks_msec())
		"bun","pie":
			ops.cards.record(id,"baker")
			var gain=8.0 if key=="bun" else 15.0
			meal(h,gain,.08)
	gear.commit(id,team,key)
	pay(id,-Gear.PRICE[key],listings.title(key))
	return true

func meal(h,gain,alert):
	h.blood=minf(100,h.blood+gain)
	h.consciousness=minf(1,h.consciousness+alert)
	if h.id!=mod.uid:mod.net.send(h.id,self,"RPC_meal",[mod.lobby,gear.token,h.blood,h.consciousness])

func RPC_meal(remote_id:int,room:int,nonce:int,blood:float,conscious:float):
	if not live() or room!=mod.lobby or nonce!=data.token or not mod.net.is_member_host(remote_id):return
	var h=human(mod.uid)
	if not able(h):return
	h.blood=clampf(blood,h.blood,minf(h.blood+15.0,100.0))
	h.consciousness=clampf(conscious,h.consciousness,minf(h.consciousness+.08,1.0))

func draw()->bool:
	if not live() or blocks() or mod.gm.current_phase!=3:return false
	if not Input.is_action_pressed("primary_item_action"):latch=false
	if latch:return true
	if not data.sleeve or not Input.is_action_just_pressed("primary_item_action"):return false
	var h=human(mod.uid)
	if not able(h) or not empty(h) or h.inventory.is_open:return false
	latch=true
	request("draw")
	return true

func strip_armor(id):
	if is_instance_valid(mod) and id!=mod.uid:Gear.remove_worn(human(id))
	for pair in protective[id]:
		var b=pair[0].get_ref()
		if is_instance_valid(b):b.armor=minf(b.armor,pair[1])
	protective.erase(id)

# Only the owner has the four UI captures. The host verifies that the item is
# equipped to this avatar, still stowed, and really a vest before broadcasting.
func selected_vest(h)->Array:
	if not is_instance_valid(h) or not h.alive or not is_instance_valid(h.inventory):return []
	for i in range(1,5):
		var cap=h.inventory.get("inventory_item_capture_slot_"+str(i))
		if not is_instance_valid(cap):continue
		var icon=cap.inventory_item
		if not is_instance_valid(icon) or icon.capture_master!=cap:continue
		var obj=icon.item
		if mod.is_vest(obj) and obj.anchor_master==h:return [i,str(obj.name)]
	return []

func confirmed_vest(h,entry):
	if not is_instance_valid(h) or not h.alive or entry.size()!=2 or entry[0]<1 or entry[0]>4 or not is_instance_valid(h.inventory):return null
	for obj in h.inventory.get_all_items():
		if mod.is_vest(obj) and str(obj.name)==entry[1] and obj.anchor_master==h:return obj
	return null

func RPC_wear(remote_id:int,room:int,nonce:int,slot:int,item_name:String):
	if not valid(remote_id,room,nonce) or slot<0 or slot>4 or item_name.length()>96:return
	var entry=[] if slot==0 else [slot,item_name]
	if not entry.is_empty() and not is_instance_valid(confirmed_vest(human(remote_id),entry)):return
	if gear.worn.get(remote_id,[])==entry:return
	if slot==0:gear.worn.erase(remote_id)
	else:gear.worn[remote_id]=entry
	changed=true

func sync_vest():
	var id=mod.uid
	var local=human(id)
	var entry=selected_vest(local) if is_instance_valid(local) and local.is_node_ready() else []
	if mod.is_host():
		if id in roster:RPC_wear(id,mod.lobby,gear.token,entry[0] if entry else 0,entry[1] if entry else "")
		for uid in gear.worn.keys():
			if not is_instance_valid(confirmed_vest(human(uid),gear.worn[uid])):
				gear.worn.erase(uid)
				changed=true
	elif data.team!=0 and data.armor.get(id,[])!=entry:
		var now=Time.get_ticks_msec()
		if sent_vest!=entry or now>=retry_vest:
			mod.net.send(1,self,"RPC_wear",[mod.lobby,data.token,entry[0] if entry else 0,entry[1] if entry else ""])
			sent_vest=entry
			retry_vest=now+400

func armor(h):
	var worn=gear.worn if mod.is_host() else data.armor
	var vest=confirmed_vest(h,worn.get(h.id,[]))
	if protective.has(h.id):
		if not vest or not h.alive or protective[h.id][0][2]!=vest.get_instance_id():
			strip_armor(h.id)
	if not vest or not h.alive:return
	var list=[h.hips,h.tummy,h.midsection,h.shoulders]
	if not protective.has(h.id):
		if h.id!=mod.uid:Gear.wear_model(h)
		var state=[]
		for b in list:
			state.append([weakref(b),b.armor,vest.get_instance_id()])
			b.armor=maxf(b.armor,vest.get_meta(str(b.name),40.0))
		protective[h.id]=state
	for b in list:vest.set_meta(str(b.name),b.armor)

func update_objects():
	extras.refresh()
	for path in data.mods:
		var gun=get_node_or_null(path)
		if is_instance_valid(gun):
			for k in data.mods[path]:Gear.install(gun,k)
	sync_watch()
	for h in mod.globals.get_all_humans():
		if is_instance_valid(h) and h.is_inside_tree() and h.is_node_ready():armor(h)

func blocks()->bool:return open or ride.local_kind()!=""
func close():
	if open:
		Input.mouse_mode=old_mouse
		field_menu.close()
		open=false
		mod.cooldown=Time.get_ticks_msec()+180

func can_shop(h)->bool:
	if not live() or mod.opened or open or not able(h):return false
	if data.team not in [1,2,4] or ride.local_kind()!="":return false
	return not is_instance_valid(h.player) or (not h.player.is_typing and not h.player.pause_menu.visible)

func update_till():
	var level=mod.gm.level
	if not is_instance_valid(level) or not level.has_node("map/Bakery"):return
	arcade.mount(level,self)
	if is_instance_valid(arcade.root):arcade.update(self,human(mod.uid))
	stash.mount(level,self)
	if is_instance_valid(stash.root):stash.update(self,human(mod.uid))
	tolik.mount(level,self)
	if is_instance_valid(tolik.root):tolik.update(self,human(mod.uid))
	ladder.mount(level,self)
	if is_instance_valid(ladder.root):ladder.update(self,human(mod.uid))
	if not is_instance_valid(till):
		PropModels.bakery(level)
		till=Node3D.new()
		level.add_child(till)
		till.position=level.get_node("map/Bakery").position
		var key=Gear.solid(till,Vector3(.1,.04,.05),Vector3.ZERO,"ac905c")
		register_point=Gear.interaction(till,key,Vector3.ZERO,Vector3(.53,.44,.38),"БУЛОЧНАЯ ВОЛЬЧЕКА","Купить",shop_at_till.bind("Bakery"))
		if level.has_node("map/Grocery"):
			grocery_till=Node3D.new()
			level.add_child(grocery_till)
			grocery_till.position=level.get_node("map/Grocery").position
			var button=Gear.solid(grocery_till,Vector3(.1,.04,.05),Vector3.ZERO,"ac905c")
			grocery_point=Gear.interaction(grocery_till,button,Vector3.ZERO,Vector3(.53,.44,.38),"ГАСТРОНОМ № 17","Купить",shop_at_till.bind("Grocery"))
	var shop=shop_for(mod.uid) if mod.gm.current_phase==3 and not blocks() and not mod.opened else ""
	if is_instance_valid(register_point):register_point.enabled=shop=="Bakery"
	if is_instance_valid(grocery_point):grocery_point.enabled=shop=="Grocery"

func shop_at_till(h,_alternate,shop):
	if live() and h==human(mod.uid) and mod.gm.current_phase==3 and shop_for(mod.uid)==shop:
		show_supply(false,true)

func show_supply(show_brief=false,bakery=false):
	var h=human(mod.uid)
	if not can_shop(h) or (not bakery and data.team!=4):return
	if not field_menu.attach(self,show_brief,bakery):return
	old_mouse=Input.mouse_mode
	open=true
	hint.hide()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	field_menu.sync(self)
	request("refresh")

func input_blocked():
	var actor=human(mod.uid)
	if not is_instance_valid(actor):return true
	return is_instance_valid(actor.player) and (actor.player.is_typing or actor.player.pause_menu.visible)

# Player only opens on just_pressed. A press inside the short post-UI
# cooldown is lost even if the player keeps holding the mapped action.
# Let Player run first, then retry once for the same local avatar.
func inventory_allowed(h)->bool:
	if not live() or mod.opened or blocks() or not able(h):return false
	if not mod.globals.app_focused or not is_instance_valid(h.inventory) or h.inventory.is_open:return false
	var p=h.player
	return is_instance_valid(p) and p.avatar==h and not p.is_typing and not p.pause_menu.visible and not p.buy_menu_active and not p.admin_menu_active

func recover_inventory():
	if not is_instance_valid(inventory_pending):return
	var h=inventory_pending
	if not Input.is_action_pressed("show_inventory") or h!=human(mod.uid) or not inventory_allowed(h):
		inventory_pending=null
		return
	if Input.is_action_just_pressed("show_inventory") or mod.blocks_input():return
	inventory_pending=null
	h.player.start_input_queue_cooldown(.5,true)
	h.open_inventory()

func _input(event):
	if not event.is_echo() and InputMap.has_action("show_inventory") and event.is_action("show_inventory"):
		inventory_pending=null
		if event.is_action_pressed("show_inventory") and live():
			var actor=human(mod.uid)
			if inventory_allowed(actor):inventory_pending=actor
	if power.held and event is InputEventKey and event.physical_keycode==KEY_L and not event.pressed:
		power.held=false
		request("lamp_off")
		return
	if not live() or mod.opened or input_blocked():return
	if ride.local_kind()!="":
		if ride.local_kind()=="car" and event is InputEventKey and event.pressed and not event.echo:
			var shortcuts={KEY_H:"lights",KEY_J:"alarm",KEY_K:"lock",KEY_N:"horn"}
			var seat=ride.running[mod.uid]
			if seat.seat>0 and event.physical_keycode==KEY_V:
				request("op_car_window_"+str(seat.vehicle))
				get_viewport().set_input_as_handled()
				return
			if seat.seat==0 and shortcuts.has(event.physical_keycode) and (event.physical_keycode!=KEY_J or seat.vehicle==2):
				request("op_car_"+shortcuts[event.physical_keycode]+"_"+str(seat.vehicle))
				get_viewport().set_input_as_handled()
				return
		if event is InputEventMouseMotion:ride.turn(event.relative)
		if InputMap.has_action("grab") and event.is_action_pressed("grab"):
			request("stop")
			get_viewport().set_input_as_handled()
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and ride.local_kind()=="fpv" and ride.armed(ride.running[mod.uid]):request("burst")
		return
	if data.team==0 or not event.is_pressed() or event.is_echo():return
	var h=human(mod.uid)
	if InputMap.has_action("show_buy_menu") and event.is_action_pressed("show_buy_menu"):
		if open:close()
		elif data.team==4:
			if is_instance_valid(h.inventory) and h.inventory.is_open:return
			show_supply()
		else:return
	elif event is InputEventKey and event.keycode==KEY_ESCAPE and open:close()
	elif event is InputEventKey and event.physical_keycode==KEY_L:
		if open or mod.gm.current_phase!=3 or "lamp" not in data.owned:return
		power.held=true
		request("lamp_on")
	else:return
	get_viewport().set_input_as_handled()

func _process(dt):
	if data.is_empty():return
	if not live():
		if not is_instance_valid(mod.gm) or mod.gm.current_phase in [0,4,5]:reset()
		return
	power.tick(dt)
	ride.tick(dt)
	ticking-=dt
	if ticking>0:return
	ticking=.1
	var now=Time.get_ticks_msec()
	var h=human(mod.uid)
	if mod.gm.current_phase!=3:coffee.reset()
	elif coffee.tick(self,now) and mod.is_host():changed=true
	if not able(h):close()
	sync_vest()
	if mod.is_host():
		ops.tick(now)
		stash.tick(self)
		extras.expire(now)
		if changed or last_phase!=mod.gm.current_phase or balance_changed():publish()
	wallet_tick(now)
	last_phase=mod.gm.current_phase
	if not is_instance_valid(telephone):link_phone()
	update_objects()
	update_till()
	neighbours.tick(self,h,now)
	extras.sync_hand_vests(h)
	extras.hand_help(h)
	var text=""
	if ride.local_kind()=="fpv":
		var rig=ride.running[mod.uid]
		var state="Блокировка %.1f с" % ride.wait_seconds(rig) if not ride.armed(rig) else "Удар или ЛКМ"
		text="FPV   /   "+state+"   •   WASD, мышь, пробел / Ctrl   •   "+Gear.grab_key()+" выход"
	elif ride.local_kind()=="car":text=ride.car_hint()
	elif mod.gm.current_phase==3 and power.near(h):text=Gear.grab_key()+("   /   Отключить питание" if power.online else "   /   Вернуть питание")
	elif mod.gm.current_phase==3 and ride.car_near(h):
		var seat=ride.fleet.pick(h)
		text=Gear.grab_key()+("   /   За руль" if seat[1]==0 else "   /   Пассажир")
		if not empty(h) and (seat[1]==0 or not sidearm(h)):text="Для посадки освободите обе руки"
	elif data.watch and able(h) and awake_hostage() and mod._near(h.hips,mod.gm.hostage.hips,4.0):
		text="Жест «За мной»   ·   Позовите заложника" if data.team==4 else "Заложника можно тащить. Сам он идёт только за адвокатом."
	elif data.team==1 and is_instance_valid(h) and h.is_remote_comms_active:text="ТЕЛЕФОН   /   ЗЕЛЕНОМАШ"
	elif data.sleeve:text="Два ПМ в рукавах    /    ЛКМ с пустыми руками"
	if ride.local_kind()=="" and power.cells.has(mod.uid) and mod.gm.current_phase==3:
		var cell=power.cells[mod.uid]
		var status="Зарядка %.1f с" % ((5.-cell.remaining)*2.) if cell.locked else "L  ·  Свет %.1f с" % cell.remaining
		text=status+("    /    "+text if text!="" else "")
	listings.sync(self)
	if data.team==4 and mod.gm.current_phase==2 and brief_token!=data.token and mod.local.get("team")==4 and not mod.local.get("info",{}).is_empty() and can_shop(h):
		brief_token=data.token
		show_supply(true)
	if open and is_instance_valid(field_menu.root):field_menu.sync(self)
	var covered=open or mod.opened or (is_instance_valid(mod.gm.buy_menu) and mod.gm.buy_menu.is_visible_in_tree())
	extras.sync_controls(h,covered)
	if text=="" and mod.gm.current_phase==3:text=stash.hint(data.get("bay",{}))
	if text=="" and mod.gm.current_phase==3:text=tolik.hint(data.get("tolik",{}))
	var drink=coffee.label(mod.uid,now)
	if drink=="":drink=arcade.hint(mod.uid,now)
	if drink!="":text=drink+("    /    "+text if text!="" else "")
	hint.visible=not covered and text!="" and able(h) and not h.inventory.is_open
	hint.text=text
	hint.reset_size()
	hint.position=Vector2(16,get_viewport().get_visible_rect().size.y-184)

func _physics_process(dt):
	if is_instance_valid(inventory_pending):recover_inventory()
	if live():
		ladder.physics(self,dt)
		ride.physics(dt)
		ops.motor.physics()
func RPC_climb(remote_id:int,room:int,nonce:int,end:int,ticket:int):
	if not live() or mod.is_host() or not mod.net.is_member_host(remote_id):return
	if room!=mod.lobby or data.token!=nonce or end not in [0,1] or mod.gm.current_phase!=3:return
	var h=human(mod.uid)
	if able(h) and not ladder.begin(h,end,ticket) and not ladder.moving and ticket>ladder.last_ticket:
		ladder.pending_until=0
		mod.notice("Вы отошли от лестницы. Подойдите и нажмите ещё раз.")

func RPC_pilot(remote_id:int,room:int,nonce:int,seq:int,axes:Vector3,aim:Vector2,brake:bool):
	if valid(remote_id,room,nonce):ride.command(remote_id,seq,axes,aim,brake)
func RPC_rigs(remote_id:int,room:int,nonce:int,seq:int,bodies:Dictionary):
	if live() and not mod.is_host() and room==mod.lobby and nonce==data.token and mod.net.is_member_host(remote_id):ride.snapshot(seq,bodies)

func send_fit(part,gun):
	if not live():return
	if mod.is_host():RPC_fit(mod.uid,mod.lobby,data.token,str(part.name),str(gun.name))
	else:mod.net.send(1,self,"RPC_fit",[mod.lobby,data.token,str(part.name),str(gun.name)])

func RPC_fit(remote_id:int,room:int,nonce:int,source_name:String,target_name:String):
	if not valid(remote_id,room,nonce) or source_name.length()>96 or target_name.length()>96:return
	var h=human(remote_id)
	if not able(h) or not is_instance_valid(h.inventory):return
	var part=null
	var gun=null
	# The native stowed list can exclude the hand slots. fit() still verifies
	# the actual anchor of both objects, including on remote requests.
	var candidates=Array(h.inventory.get_all_items()).duplicate()
	for arm in [h.armR_manager,h.armL_manager]:
		if is_instance_valid(arm) and is_instance_valid(arm.attached_item):candidates.append(arm.attached_item)
	for obj in candidates:
		if not is_instance_valid(obj):continue
		if str(obj.name)==source_name:part=obj
		if str(obj.name)==target_name:gun=obj
	if extras.fit(h,part,gun):
		publish()
		if remote_id==mod.uid:mod.notice("Установлено · "+Gear.NAMES[extras.kind(part)])
	elif remote_id==mod.uid:mod.notice("Модуль не подходит или уже установлен.")
	else:mod.net.send(remote_id,self,"RPC_refused",[room,nonce,"fit"])

func awake_hostage()->bool:
	var h=mod.gm.hostage
	return is_instance_valid(h) and h.alive and not h.is_stunned and h.consciousness>.32

func clear_escort():
	var h=mod.gm.hostage
	if not is_instance_valid(h):return
	h.imprinted_human=null
	h.travel_points.clear()
	h.input_dir=Vector3.ZERO
	h.is_moving=false
	if is_instance_valid(h.following_dynamic_label) and h.following_dynamic_label.is_node_ready():
		h.following_dynamic_label.RPC_disable(mod.uid)
	if "level" in mod.gm and is_instance_valid(mod.gm.level) and "hostage_depot" in mod.gm.level:
		var zone=mod.gm.level.hostage_depot
		if is_instance_valid(zone) and is_instance_valid(zone.dynamic_label) and zone.dynamic_label.is_node_ready():
			zone.dynamic_label.RPC_disable(mod.uid)

# Guard the command before the game changes its leader, UI, or mission progress.
func accept_command(h, sender:int, path:String)->bool:
	if not live() or h!=mod.gm.hostage or not data.watch:return true
	var caller=human(sender)
	if not able(caller) or caller.team!=4 or not awake_hostage():return false
	if path.is_empty():return true
	return h.get_node_or_null(NodePath(path))==caller

func protest_line(message="Верните часы! Я пойду только с адвокатом!"):
	var h=mod.gm.hostage
	var viewer=human(mod.uid)
	if not awake_hostage() or not able(viewer) or not mod._near(viewer.hips,h.hips,8):return
	if not mod.globals.has_method("spawn_speech_bubble") or not is_instance_valid(h.speech_bubble_point):return
	var player=mod.globals.get_player_by_id(mod.uid)
	if is_instance_valid(player) and is_instance_valid(player.speech_bubble_container):
		mod.globals.spawn_speech_bubble(h.speech_bubble_point,message,2)

func sync_watch():
	var host=mod.gm.hostage
	var arm=host.get_node_or_null("bones/forearm_L") if is_instance_valid(host) and host.alive and not data.watch else null
	if is_instance_valid(watch_node):
		if watch_node.get_parent()==arm and watch_node.get_meta("model")==data.watch_type:return
		watch_node.hide()
		watch_node.queue_free()
		watch_node=null
	if not is_instance_valid(arm):return
	var model=Watch.MODELS[data.watch_type]
	watch_node=PropModels.wrist(arm,model)
	watch_node.set_meta("model",data.watch_type)
	add_dial(watch_node,data.watch_type)

static func add_dial(parent,index):
	var dial=MeshInstance3D.new()
	var panel=QuadMesh.new()
	panel.size=Vector2(.054,.054)
	dial.mesh=panel
	dial.name="Dial"
	dial.position=Vector3(0,0,.053)
	var mat=StandardMaterial3D.new()
	mat.albedo_texture=Watch.texture(index,true)
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness=.38
	dial.material_override=mat
	parent.add_child(dial)
