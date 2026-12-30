extends RefCounted
const Board=preload("res://mods/Counsel/board.gd")
const Gear=preload("res://mods/Counsel/gear.gd")
var events=preload("res://mods/Counsel/incidents.gd").new()
var inside=preload("res://mods/Counsel/inside.gd").new()
var armed={}
var cards=preload("res://mods/Counsel/contracts.gd").new()
var mask=preload("res://mods/Counsel/disguise.gd").new()
var motor=preload("res://mods/Counsel/motor.gd").new()
var field
var fake
var started=false
var state={}
var ui={}
var history={}
var origins={}
var collected={}
var permits={}
var offer=[]
var serial=0
var leader=0
var paper=0
var stamped=0
var sealed_amount=-1
var asker=0
var credits={}
var zone
var home
var double=false
var yard=false

func reset():
	motor.reset()
	inside.reset()
	events.reset()
	armed.clear()
	mask.reset(field)
	cards.reset()
	started=false
	state.clear()
	ui={}
	history.clear()
	origins.clear()
	collected.clear()
	permits.clear()
	offer=[]
	serial=0
	leader=0
	paper=0
	stamped=0
	sealed_amount=-1
	asker=0
	credits.clear()
	fake=null
	zone=null
	home=null
	double=false
	yard=false

func real():
	var g=field.mod.gm
	return g.duffel_bag if is_instance_valid(g) and "duffel_bag" in g else null

func dummy(h):
	if is_instance_valid(fake) or not is_instance_valid(real()) or field.roster.get(h.id)!=2:return false
	fake=field.mod.globals.spawn_object("duffel_bag",field.mod.uid,h.hips.global_position+Vector3.UP*.18)
	if not is_instance_valid(fake):return false
	field.mod.net.send(0,fake,"RPC_set_cash",[0])
	return true

func owner(obj):
	if not is_instance_valid(obj) or not "anchor_master" in obj:return 0
	return field.mod._holder(obj.anchor_master)

func holds(h,obj):
	return is_instance_valid(obj) and (h.armR_manager.attached_item==obj or h.armL_manager.attached_item==obj)

func weapon(h,side):
	for hand in [h.armR_manager,h.armL_manager]:
		var obj=hand.attached_item
		if is_instance_valid(obj) and origins.get(obj)==side and not collected.has(obj):return obj
	return null

func inventory():
	for id in field.roster:
		var h=field.human(id)
		if not is_instance_valid(h) or not is_instance_valid(h.inventory):continue
		var items=[]
		items.append_array(h.inventory.get_all_items())
		items.append_array([h.armL_manager.attached_item,h.armR_manager.attached_item])
		for obj in items:
			if is_instance_valid(obj) and "id" in obj and obj.id in Gear.GUNS and not origins.has(obj):
				origins[obj]=field.roster[id]
				armed[id]=true

func start(m):
	var g=field.mod.gm
	var players=field.roster
	var cars=field.ride.fleet.cars
	var level=g.level
	started=true
	events.start(field,Time.get_ticks_msec())
	double=m.has("double")
	leader=m.target
	yard=level.has_node("map/Cellar")
	if "duffel_depot" in level:zone=level.duffel_depot
	if "duffel_spawnpoint" in level:home=level.duffel_spawnpoint
	inventory()
	var pistol=false
	for w in origins:
		if origins[w]==2 and w.id in ["pm","tt","aps"]:pistol=true
	var x={"depot":"hostage_depot" in level and is_instance_valid(level.hostage_depot),"lawyers":4 in players.values(),"van":cars.has(2),"sedan":cars.has(1),"fake":is_instance_valid(fake) and is_instance_valid(zone),
		"bag":is_instance_valid(real()),"yard":yard,"panel":is_instance_valid(field.power.cabinet),
		"band":players.values().count(1),"cops":players.values().count(2),"double":double,"visit":m.has("visit"),
		"weapons":origins.values().count(1)>=3 and is_instance_valid(home),"sidearm":pistol,
		"report":origins.values().count(1)>0 and is_instance_valid(home),"disarm":1 in origins.values() and 2 in origins.values(),
		"mask":mask.valid(field.human(leader)),"leader":is_instance_valid(field.human(leader))}
	cards.begin(players,x,field.rng)
	inside.draw(players,armed,motor.cars,m.has("file"),cards.owner,field.rng)
	if yard and level.has_node("map/Tolik"):field.tolik.start(level,field)
	field.changed=true

func snapshot(id):
	var out=cards.view(id,field.roster.get(id,0))
	inside.view(id,field.roster.get(id),out)
	out.flee=events.away
	out.uniform=mask.worn.duplicate(true)
	out.motor=motor.snapshot()
	out.actions={}
	if not started:
		if field.mod.gm.current_phase==3 and id in field.roster and field.able(field.human(id)):out.actions=motor.options(field.human(id))
		return out
	var h=field.human(id)
	if field.able(h) and id in field.roster:out.actions=options(h)
	if mask.worn.has(id):out.note="На вас форма противника. Голос и доступы не изменились."
	if mask.pending.has(id):out.note="Не двигайтесь 3 секунды. Обе руки должны оставаться свободными."
	if history.get(id,{}).has("check"):out.check=history[id].check
	if state.has("expose"):out.alert="Бюро подтвердило обман с сумкой."
	if paper==id:out.record="Протокол у вас. Представитель Зеленомаша — "+str(field.mod.service.game.mission.names.get(leader,leader))+". Передача возможна при личной встрече."
	if not offer.is_empty() and field.roster.get(id)==2:out.bail="В плену — "+str(field.mod.service.game.mission.names.get(offer[0],offer[0]))+". Любой свободный напарник может внести 250 ₽."
	return out

func receive(d):
	ui=d
	events.receive(field,d.get("flee",Vector3.ZERO))
	motor.receive(d.get("motor",{}))
	mask.sync(field,d.get("uniform",{}))

func near(h,t,d=2.3):
	return is_instance_valid(h) and is_instance_valid(t) and field.mod._in_sight(h,t,d)

func valid_offer():
	if offer.is_empty() or Time.get_ticks_msec()>offer[3]:return false
	var cop=field.human(offer[0])
	var band=field.human(offer[1])
	var online=field.mod.participants()
	return offer[0] in online and offer[1] in online and field.roster.get(offer[0])==2 and field.roster.get(offer[1])==1 and field.able(band) and is_instance_valid(cop) and cop.alive and cop.is_arrested and near(band,cop,3.)

func names(id):
	return str(field.mod.service.game.mission.names.get(id,id)) if field.mod._live() else str(id)

func options(h):
	var id=h.id
	var side=field.roster[id]
	var a=motor.options(h)
	if field.ride.running.has(id):return a
	if not started or cards.settled:return a
	if side in [1,2] and field.empty(h):
		if mask.worn.has(id):a.unmask="Снять чужую форму"
		elif not mask.pending.has(id):
			for uid in field.roster:
				if field.roster[uid]!=3-side or mask.used.has(uid) or mask.worn.has(uid):continue
				var t=field.human(uid)
				if mask.disabled(t) and mask.valid(t) and near(h,t,1.8):
					a.mask="Переодеться   ·   стоять 3 с"
					break
	if side==2:
		if valid_offer() and id!=offer[0] and field.cash(id)>=250:a["pay_"+str(offer[2])]="Освободить "+names(offer[0])+" за 250 ₽"
		if is_instance_valid(home) and field.mod._near(h.hips,home,4.) and weapon(h,1):a.turnin="Сдать изъятое оружие Зеленомаша"
	if side==4:
		if not stamped and holds(h,real()) and not real().cash_label.visible:a.seal="Опломбировать настоящую сумку"
		if not state.has("expose") and (holds(h,fake) or (holds(h,real()) and state.has("broken"))):a.expose="Обнародовать обман с сумкой"
	if id==paper and side==1:a.erase="Уничтожить протокол"
	for uid in field.roster:
		if uid==id:continue
		var t=field.human(uid)
		if not near(h,t):continue
		var other=field.roster[uid]
		var key="_"+str(uid)
		if inside.wants(id,"tip") and other==3-side and field.able(t):
			a["tip"+key]="Передать план — "+names(uid)
		if side==4 and uid==leader and field.able(t) and paper==0:a["write"+key]="Оформить протокол переговоров с "+names(uid)
		if paper==id and field.able(t):a["give"+key]="Передать протокол — "+names(uid)
		if side in [1,2] and other==4 and field.able(t) and weapon(h,side) and not state.has(side):a["yield"+key]="Сдать оружие адвокату — "+names(uid)
		if side==4 and other in [1,2] and field.able(t):a["check"+key]="Проверить форму — "+names(uid)
		if double or not t.alive:continue
		if side==1 and other==2 and field.roster.values().count(2)>=2 and not state.has("ransom") and offer.is_empty():
			if t.is_arrested:a["demand"+key]="Запросить 250 ₽ за "+names(uid)
			elif mask.disabled(t) and field.empty(h):a["cuff"+key]="Связать обезвреженного сотрудника"
		if not t.is_arrested:continue
		if side in [1,2] and other==3-side:a["agree"+key]="Разрешить адвокату освободить "+names(uid)
		if side==4 and permits.has(uid) and field.able(field.human(permits[uid])) and near(h,field.human(permits[uid]),3.):a["free"+key]="Освободить по согласию — "+names(uid)
	return a

func act(h,key):
	if not field.able(h) or key not in options(h):return false
	if key.begins_with("car_"):return motor.act(h,key)
	var id=h.id
	var side=field.roster[id]
	var uid=int(key.get_slice("_",1)) if "_" in key else 0
	var t=field.human(uid) if uid else null
	var net=field.mod.net
	match key.get_slice("_",0):
		"tip":
			if not inside.mark(id,"tip"):return false
			inside.intel[3-side]="От источника • "+str(field.mod.service.game.mission.goals[side])
		"mask":return mask.start(field,h)
		"unmask":
			mask.worn.erase(id)
			cards.record(id,"actor")
		"check":
			if not history.has(id):history[id]={}
			history[id].check=names(uid)+(" — обнаружена и снята чужая форма." if mask.worn.has(uid) else " — форма соответствует команде.")
			mask.worn.erase(uid)
		"cuff":net.send(0,t,"RPC_arrest",[1])
		"demand":
			serial+=1
			offer=[uid,id,serial,Time.get_ticks_msec()+45000]
		"pay":
			if uid!=offer[2] or not valid_offer():return false
			var prisoner=field.human(offer[0])
			var seller=offer[1]
			offer=[]
			net.send(0,prisoner,"RPC_unarrest",[])
			if prisoner.is_arrested or not prisoner.alive:return false
			field.pay(id,-250,"Выкуп сотрудника")
			field.pay(seller,250,"Освобождение сотрудника")
			cards.record(id,"bail")
			cards.record(seller,"ownbail")
			state.ransom=true
		"agree":permits[uid]=id
		"free":
			net.send(0,t,"RPC_unarrest",[])
			if t.is_arrested or not t.alive:return false
			cards.record(permits[uid],"release")
			cards.record(id,"amnesty")
			permits.erase(uid)
			state.pardon=true
		"seal":
			stamped=id
			sealed_amount=real().cash
		"expose":
			state.expose=true
			cards.record(id,"reveal")
		"write":
			paper=id
			cards.record(id,"read")
			if uid==leader and key.begins_with("write"):cards.record(id,"paper")
		"give":
			paper=uid
			cards.record(uid,"read")
		"erase":
			paper=-1
			state.erase=true
		"turnin","yield":
			var turn=key=="turnin"
			var obj=weapon(h,1 if turn else side)
			if not is_instance_valid(obj):return false
			collected[obj]=true
			net.send(0,obj,"RPC_detach",[0.,Vector3.ZERO,true,true])
			field.mod._retire(obj)
			if turn:
				credits[id]=credits.get(id,0)+1
				cards.record(id,"report")
			else:state[side]=true
		_:return false
	return true

func breaker(id):
	cards.record(id,"flick")
	if not field.power.online:
		state.switch=[id,Time.get_ticks_msec()]
	elif state.has("switch") and field.roster.get(state.switch[0])==1 and field.roster.get(id)==2:
		state.light=true
	elif state.has("switch") and state.switch[0]==id and Time.get_ticks_msec()-state.switch[1]>=5000:cards.record(id,"breaker")

func tick(now):
	if field.mod.gm.current_phase!=3 or not is_instance_valid(field.mod.gm.level):return
	if not started and field.mod._live() and not field.mod.service.game.mission.done:start(field.mod.service.game.mission)
	motor.tick()
	if not started or cards.settled:return
	events.tick(field,now)
	if mask.tick(field,now):field.changed=true
	if paper>0 and (paper not in field.mod.participants() or not is_instance_valid(field.human(paper))):
		paper=0
		field.changed=true
	if not offer.is_empty() and not valid_offer():
		offer=[]
		field.changed=true
	for uid in permits.keys():
		var p=field.human(uid)
		if not is_instance_valid(p) or not p.alive or not p.is_arrested:permits.erase(uid)
	if stamped and (not is_instance_valid(real()) or real().cash!=sealed_amount or real().cash_label.visible):state.broken=true
	var bearer=owner(real())
	var now_side=field.roster.get(bearer,0)
	if now_side==1:
		if not field.power.online and state.get("previous_bearer")!=bearer:state.dark=true
		if state.has("carrier") and state.carrier!=bearer:state.relaybag=true
		state.carrier=bearer
		if state.has("handoff") and now-state.handoff[1]<=8000 and near(field.human(bearer),field.human(state.handoff[0]),3.):state.pickup=true
	elif now_side==2:
		state.handoff=[bearer,now]
		if state.has("carrier"):state.returnbag=true
	elif now_side==4:state.erase("handoff")
	state.previous_bearer=bearer
	if not inside.chosen.is_empty():
		for obj in origins:
			if not is_instance_valid(obj):continue
			var user=owner(obj)
			if not user or (inside.wants(user,"arms") and field.roster.get(user)!=origins[obj]):continue
			if inside.transfer(field,obj,user,"arms",now):field.changed=true
		if field.mod.dossier!=null:
			var folder=field.mod.dossier.get_ref()
			if inside.transfer(field,folder,owner(folder),"folder",now):field.changed=true
	var bait=owner(fake)
	if field.roster.get(bait)==2:asker=bait
	if field.roster.get(bait)==1:
		cards.record(asker,"swap")
		state.last_bait=bait
	elif bait:state.last_bait=0
	if is_instance_valid(zone) and is_instance_valid(fake) and state.get("last_bait",0) and zone.overlaps_body(fake):state.lure=true
	for id in field.roster:
		var h=field.human(id)
		if not is_instance_valid(h) or not h.alive:continue
		if not history.has(id):history[id]={}
		var log=history[id]
		var p=field.mod.gm.level.to_local(h.hips.global_position)
		if id==bearer:
			cards.record(id,"hands")
			if not log.has("bag"):log.bag=p
			if log.bag.distance_to(p)>=8.:
				cards.record(id,"courier")
				if field.roster[id]==1:state.exit=true
		else:
			log.erase("bag")
			log.erase("tunnel")
		if yard:visit_yard(field.mod.gm.level.get_node("map"),id,p,log,id==bearer and field.roster[id]==1)

func visit_yard(map,id,p,log,carrying):
	if not carrying:log.erase("tunnel")
	if p.y>-.1:
		log.erase("entry")
		log.erase("tunnel")
	var flat=p-map.get_node("Apartment").position
	if absf(flat.y)<1.2 and flat.x> -3.2 and flat.x<11.7 and absf(flat.z)<4.12:log.up=true
	if p.y<1.6 and log.has("up"):cards.record(id,"look")
	var garden=p-map.get_node("Garden").position
	if cards.did(id,"baker") and absf(garden.y)<1.6 and absf(garden.x)<5.9 and absf(garden.z)<4.3:cards.record(id,"snack")
	if p.y< -1.15:
		var west=p-map.get_node("WestFlight").position
		var east=p-map.get_node("EastFlight").position
		var end=1 if absf(west.x)<1.26 and absf(west.z)<2.64 else (2 if absf(east.x)<1.26 and absf(east.z)<2.64 else 0)
		if end:
			if not log.has("entry"):log.entry=end
			if log.entry!=end:cards.record(id,"underground")
			if carrying:
				if not log.has("tunnel"):log.tunnel=end
				if log.tunnel!=end:state.cellar=true

func finish(m,bag,rescue,arrested):
	if not started or cards.settled:return
	tick(Time.get_ticks_msec())
	var prisoners=0
	var uniform=false
	var total=0
	for n in credits.values():total+=n
	for id in field.roster:
		if field.roster[id]!=1:continue
		if id in arrested:prisoners+=1
		if mask.worn.has(id) and id in field.mod.participants() and field.able(field.human(id)):uniform=true
	var holder=field.human(paper) if paper>0 else null
	var kept=field.roster.get(paper,0) if field.able(holder) and paper in field.mod.participants() else 0
	var safe=bag and rescue and stamped!=0 and not state.has("broken")
	var passed=state.duplicate()
	passed.merge({"guns":total>=3,"pin":prisoners>=2,"uniform":uniform,"tape":kept==2,"secret":kept==4,
		"disarm":1 in state and 2 in state,"seal":safe,"save":rescue and is_instance_valid(real()) and real().cash*2<field.mod.gm.duffel_value},true)
	var survivors=[]
	var guards=0
	var level=field.mod.gm.level
	var connected=field.mod.participants()
	for player in field.roster:
		var actor=field.human(player)
		if player not in connected or not is_instance_valid(actor) or not actor.alive:continue
		survivors.append(player)
		if field.roster[player]==2 and field.able(actor) and "hostage_depot" in level and is_instance_valid(level.hostage_depot) and field.mod._near(actor.hips,level.hostage_depot,5.):guards+=1
	passed.escort=rescue and guards>=2
	for k in ["light","convoy","returnbag"]:passed[k]=rescue and state.has(k)
	for k in ["cellar","boot","jack","relaybag","pickup","exit","dark"]:passed[k]=bag and state.has(k)
	passed.chauffeur=rescue and state.has("chauffeur")
	var id=cards.owner
	var h=field.human(id) if id else null
	var alive=is_instance_valid(h) and h.alive and id in field.mod.participants()
	if safe:cards.record(stamped,"stamp")
	if alive:
		var boss=field.human(leader)
		if rescue and is_instance_valid(boss) and boss.alive:cards.record(id,"spare")
		if rescue and not cards.did(id,"shot"):cards.record(id,"quiet")
		if rescue and m.witness_id==id:cards.record(id,"witness")
		if field.able(h) and field.empty(h):cards.record(id,"mittens")
		if id in arrested:cards.events.get(id,{}).erase("flick")
		if mask.worn.has(id):cards.events.get(id,{}).erase("actor")
		var gun=weapon(h,2)
		if gun and gun.id in ["pm","tt","aps"]:cards.record(id,"sidearm")
	var amount=cards.finish(m,passed,alive)
	if amount:field.pay(id,amount,"Личное задание")
	var payouts=inside.settle(survivors)
	for player in payouts:field.pay(player,payouts[player],"Личное задание")
