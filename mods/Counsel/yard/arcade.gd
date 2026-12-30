extends RefCounted
# In-match cash only. Spins are settled by the host, with one lock per machine.
const Gear=preload("res://mods/Counsel/gear.gd")
const SITES=["ReelsA","ReelsB","Fries","Cola","Burger","Lime","Sauce"]
const KEYS=["yard_a","yard_b","yard_fries","yard_cola","yard_burger","yard_lime","yard_sauce"]
const COST=[50,50,70,60,120,110,0]
const NAMES=["СЕМЁРКИ","ТРИ ЛИМОНА","КАРТОШКА","КОЛА","ГАМБУРГЕР","ЗЛОЙ ЛАЙМ","СОУС НАДО?"]
const CAP=12
var root
var points=[]
var panels=[]
var reels=[[0,"717"],[0,"131"]]
var timers=[0,0]
var visual=[0,0]
var last=[0,0]
var bought={}
var spins={}
var lime={}
var endings={}
var used={}
var status={}
var serial=0
var speaker
var inside=false
var next_call=0
var pending=[]

func reset():
	if is_instance_valid(root):root.queue_free()
	root=null
	speaker=null
	next_call=0
	inside=false
	pending.clear()
	points.clear()
	panels.clear()
	for d in [bought,spins,lime,endings,used,status]:d.clear()
	reels=[[0,"717"],[0,"131"]]
	timers=[0,0]
	visual=[0,0]
	last=[0,0]
	serial=0

func mount(level,field):
	if is_instance_valid(root) or not level.has_node("map/ReelsA"):return
	root=Node3D.new()
	root.name="AfterHours"
	level.add_child(root)
	if level.has_node("map/Architect"):
		speaker=AudioStreamPlayer3D.new()
		root.add_child(speaker)
		speaker.global_position=level.get_node("map/Architect").global_position
		speaker.unit_size=2.15
		speaker.max_distance=9.
		speaker.stream=AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes("res://mods/Counsel/yard/architect.ogg"))
	for i in SITES.size():
		var marker=Node3D.new()
		root.add_child(marker)
		marker.global_position=level.get_node("map/"+SITES[i]).global_position
		var size=Vector3(.833,.904,.21) if i<2 else Vector3(.394,.358,.238)
		if i==6:size=Vector3(1.43,.345,.21)
		var bar=Gear.solid(marker,size,Vector3.ZERO,"cb8d50")
		bar.visible=false
		var desc="Ничё не надо" if i==6 else (("Сыграть" if i<2 else "Купить")+"  ·  "+str(COST[i])+" ₽")
		points.append(Gear.interaction(marker,bar,Vector3.ZERO,size,NAMES[i],desc,use.bind(field,i)))
		if i>=2:continue
		var display=[]
		for j in 3:
			var number=Label3D.new()
			marker.add_child(number)
			number.position=Vector3((j-1)*.243,.073,-.118)
			number.font_size=76
			number.pixel_size=.00246
			number.outline_size=0
			number.modulate=Color("862319" if i==0 else "1c5134")
			number.shaded=true
			number.text=reels[i][1][j]
			display.append(number)
		panels.append(display)

func use(h,_alternate,field,i):
	if h==field.human(field.mod.uid) and points[i].enabled:field.request(KEYS[i])

func near_site(p,i):
	if not is_instance_valid(root) or i<0 or i>=points.size():return false
	var q=points[i].global_position
	if absf(p.y-q.y)>.94 or p.distance_to(q)>1.77:return false
	if i<2 and p.z<q.z:return false
	if i>=2 and p.z>q.z:return false
	return root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.44,q,1)).is_empty()

static func combo(list):
	return 2 in list and 3 in list and 4 in list and 6 not in list

static func result(roll,offset,lucky=false):
	# A matching pair pays back the stake, a triple pays 150, 777 pays 500.
	var a=str(1+offset%6)
	var b=str(1+(offset+1)%6)
	var c=str(1+(offset+3)%6)
	if roll<(50 if lucky else 60):return [a+b+c,0]
	if roll<85:return [a+b+a,50]
	if roll<98:return [a+a+a,150]
	return ["777",500]

func snapshot(id,now):
	if not is_instance_valid(root):return {}
	var ms={}
	for who in lime:
		if lime[who]>now:ms[who]=lime[who]-now
	return {"till":bought.get(id,[]).duplicate(),"left":CAP-spins.get(id,0),"wheels":reels.duplicate(true),"juice":ms,"message":status.get(id,[]),"v":serial}

func receive(field,packet,now):
	if packet.is_empty():return
	for id in endings.keys():
		if not id in packet.juice:endings.erase(id)
	for id in packet.juice:
		var end=now+mini(90000,packet.juice[id])
		endings[id]=mini(endings.get(id,end),end)
		if id not in used:burn(field.human(id))

func burn(h):
	if not is_instance_valid(h) or h.id in used or not is_instance_valid(h.tummy):return
	used[h.id]=true
	h.tummy.skin_health=maxf(.01,h.tummy.skin_health-.04)

func active(h,now):
	return h.alive and endings.get(h.id,0)>now

func hint(id,now):
	if endings.get(id,0)>now:return "Злой лайм  /  скорость +15%  ·  %d с"%ceili((endings[id]-now)/1000.)
	return ""

func announce(field,msg):
	if msg.begins_with("Ставка"):
		pending.append([Time.get_ticks_msec()+1170,msg])
	else:field.mod.notice(msg)

func approach(pos,now):
	if not is_instance_valid(speaker):return false
	var q=speaker.global_position
	if pos.distance_to(q)>3.65:inside=false
	if inside or now<next_call or pos.distance_to(q)>2.49 or absf(pos.y-q.y)>1.21:return false
	if not root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.46,q+Vector3(.302,.046,.169),1)).is_empty():return false
	inside=true
	next_call=now+35000
	speaker.play()
	var life=root.get_node_or_null("../map/City/StreetLife")
	if life:life.hail=speaker.stream.get_length()
	return true

func update(field,h):
	var state=field.data.get("arcade",{})
	var now=Time.get_ticks_msec()
	var ok=not state.is_empty() and field.mod.gm.current_phase==3 and not field.blocks() and not field.mod.opened and field.able(h) and not field.gripping(h) and not field.ladder.moving
	if ok and approach(h.hips.global_position,now):
		field.mod.notice("Я хочу Вкусно и точка, понимаете? Я архитектор!",5500)
	if not pending.is_empty() and pending[0][0]<=now:field.mod.notice(pending.pop_front()[1])
	for i in points.size():
		var enabled=ok and near_site(h.hips.global_position,i)
		if enabled:
			if i<2:
				enabled=field.power.online and state.left>0 and now>=visual[i]
				var smoke=field.extras.playback.get(h.id)
				points[i].description="Сыграть  ·  50 ₽"
				if smoke and smoke[1]>now:points[i].description+="  ·  Удача %d с"%ceili((smoke[1]-now)*.001)
			elif i==6:enabled=combo(state.till)
			else:enabled=i not in state.till
		points[i].enabled=enabled
	if state.is_empty():return
	for i in 2:
		var values=state.wheels[i]
		if last[i]!=values[0]:
			visual[i]=now+1140
			last[i]=values[0]
		for j in 3:
			var spin=now+230*(2-j)<visual[i]
			panels[i][j].text=str(1+(int(now/85)+j*3)%7) if spin else values[1][j]

func act(field,h,key):
	var i=KEYS.find(key)
	if i<0 or field.ops.cards.settled or not field.able(h) or field.gripping(h) or not near_site(h.hips.global_position,i):return false
	var id=h.id
	var now=Time.get_ticks_msec()
	if field.cash(id)<COST[i]:return false
	var amount=-COST[i]
	var msg=""
	if i<2:
		if not field.power.online or now<timers[i] or spins.get(id,0)>=CAP:return false
		var lucky=field.extras.lucky(id,now)
		var draw=result(field.rng.randi_range(0,99),field.rng.randi_range(0,5),lucky)
		timers[i]=now+1550
		spins[id]=spins.get(id,0)+1
		reels[i]=[serial+1,draw[0]]
		amount+=draw[1]
		msg=("Удача  ·  " if lucky else "")+"Ставка 50 ₽  ·  Выпало "+draw[0]+"  ·  Выплата "+str(draw[1])+" ₽  ·  Осталось игр "+str(CAP-spins[id])
	else:
		var list=bought.get(id,[])
		if i in list or (i==6 and not combo(list)):return false
		list.append(i)
		bought[id]=list
		if i==6:msg="— Соус надо?   — Ничё не надо."
		elif i==5:
			lime[id]=now+90000
			endings[id]=lime[id]
			burn(h)
			msg="Злой лайм  ·  живот −4%  ·  скорость +15% на 90 секунд"
		else:
			field.meal(h,[6.,3.,12.][i-2],.08 if i==3 else .04)
			if combo(list):msg="Соус надо? Ответь у окна выдачи."
	serial+=1
	if msg!="":status[id]=[serial,msg]
	if amount!=0:field.pay(id,amount,NAMES[i])
	return true
