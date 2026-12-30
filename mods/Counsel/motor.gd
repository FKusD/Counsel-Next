extends RefCounted
# Per-car state belongs to the host. Clients know their own access and
# the effects to render. Vehicle transforms stay in the regular rig stream.
const Bays=preload("res://mods/Counsel/compartments.gd")
var field
var ops:
	get:return field.ops
var cars={}
var effects={}
var track={}
var cargo={}
var riders={}
var cool={}
var progress={}
var loaded={}

func setup(parent):
	field=parent.field

func reset():
	for s in cargo.keys():release(s)
	for s in riders.keys():unstrap(s)
	for fx in effects.values():
		fx.bays.dispose()
		for n in fx.lights+fx.beacons+[fx.beep,fx.cry,fx.smoke]:
			if is_instance_valid(n):n.queue_free()
	effects.clear()
	cars.clear()
	track.clear()
	cool.clear()
	progress.clear()
	loaded.clear()

func purchase(s,id):
	cars[s]={"key":id,"lock":false,"engine":12 if s==2 else 6,"flat":0,"hood":false,"boot":false,"lights":false,"alarm":false,"horn":0,"item":"","person":0}
	grant(s,id)

func grant(s,id):
	cars[s].key=id
	cars[s].lock=false
	if field.roster.get(id)==4:
		ops.cards.record(id,"key"+str(s))
		if ops.cards.did(id,"key1") and ops.cards.did(id,"key2"):ops.cards.record(id,"keys")

func snapshot():
	return cars.duplicate(true)

func receive(d):
	if not field.mod.is_host():cars=d
	for s in cars:
		var car=field.ride.fleet.cars.get(s)
		if not is_instance_valid(car):continue
		if not effects.has(s):install(s,car)
		var fx=effects[s]
		var a=cars[s]
		for lamp in fx.lights:lamp.visible=a.lights
		if fx.horn!=a.horn:
			fx.horn=a.horn
			if a.horn:fx.beep.play()
		if a.alarm!=fx.cry.playing:
			if a.alarm:fx.cry.play()
			else:fx.cry.stop()
		fx.smoke.emitting=a.engine<=(5 if s==2 else 2)
		fx.bays.sync(a.hood,a.boot)
		if a.item=="":release(s)
		if not a.person:unstrap(s)

func allowed(s,id,team,seat):
	if not cars.has(s):return team==s
	var a=cars[s]
	if seat==(5 if s==2 else 3) and a.person:return false
	if a.key==id:return true
	if a.lock:return false
	if seat==0:return false
	return team==s or team==4 or field.ride.fleet.driver(s)!=0

func hint(s):
	if not cars.has(s):return ""
	var c=cars[s]
	if c.boot or c.hood:return "Закройте капот и багажник   ·   "
	if c.engine==0:return "Двигатель заглох   ·   "
	if c.flat:return "Прокол   ·   "
	return "Заперто   ·   " if c.lock else ""

func speed(s):
	if not cars.has(s):return 1.
	var a=cars[s]
	if not a.engine or a.hood or a.boot:return 0.
	var ratio=1. if a.engine>(5 if s==2 else 2) else .62
	for j in 4:
		if a.flat & (1<<j):ratio*=.71
	return ratio

func hit(body,point):
	for s in cars:
		var car=field.ride.fleet.cars.get(s)
		if not is_instance_valid(car) or (body!=car and not car.is_ancestor_of(body)):continue
		var p=car.to_local(point)
		var a=cars[s]
		if p.y<.53 and absf(p.x)>.47 and absf(absf(p.z)-1.09)<.39:
			a.flat|=1<<((2 if p.z>0 else 0)+(1 if p.x>0 else 0))
		elif p.z< -1.02 and p.y<1.12:a.engine=maxi(0,a.engine-1)
		else:return
		field.changed=true
		return

func next_to(h,s):
	var fleet=field.ride.fleet
	var car=fleet.cars.get(s)
	if not is_instance_valid(car) or fleet.moving(s):return false
	var p=car.to_local(h.hips.global_position)
	return absf(p.x)<2.1 and absf(p.z)<3.05 and absf(p.y-1)<1.1 and fleet.door_clear(h.hips.global_position,car.to_global(Vector3(0,1,clampf(p.z,-1.,1.))),h,s)

func loadable(h):
	for arm in [h.armR_manager,h.armL_manager]:
		var obj=arm.attached_item
		if not is_instance_valid(obj) or not obj is RigidBody3D:continue
		if str(obj.name).begins_with("object_counsel_evidence_") or obj in [ops.real(),ops.fake] or obj.id in ops.Gear.GUNS or obj.id in ["counsel_file","counsel_evidence"]:return obj
	return null

func options(h):
	var a={}
	var id=h.id
	var fleet=field.ride.fleet
	var parked=fleet.street_car()
	if not field.ride.running.has(id) and is_instance_valid(parked) and field.empty(h) and field.mod._near(h.hips,parked,2.7) and field.cash(id)>=300:
		a.car_street_3="Вскрыть уличный ВАЗ за 300 ₽"
	for s in cars:
		var c=cars[s]
		var suffix="_"+str(s)
		var label=fleet.TITLE[s]+"   ·   "
		if fleet.driver(s)==id:
			a["car_lights"+suffix]="Выключить фары" if c.lights else "Включить фары"
			a["car_lock"+suffix]="Открыть замки" if c.lock else "Закрыть замки"
			a["car_horn"+suffix]="Подать сигнал"
			if s==2:a.car_alarm_2="Сирена"
		if field.ride.running.has(id):
			var actor=field.ride.running[id]
			if actor.get("vehicle")==s and actor.seat>0 and (actor.get("window",false) or field.sidearm(h)):
				a["car_window"+suffix]="Окно"
			continue
		var holder=field.human(c.key)
		if c.key==id and not fleet.driver(s):
			for uid in field.roster:
				if uid==id:continue
				var t=field.human(uid)
				if field.able(t) and ops.near(h,t,2.):a["car_give"+suffix+"_"+str(uid)]=label+"отдать ключи — "+ops.names(uid)
		if not next_to(h,s):continue
		if fleet.driver(s)==0 and c.key!=id:
			if not is_instance_valid(holder) or c.key not in field.mod.participants():a["car_take"+suffix]=label+"подобрать ключи"
			elif field.cash(id)>=300 and field.empty(h):a["car_pick"+suffix]=label+"вскрыть и сменить замок за 300 ₽"
		if c.key==id:a["car_lock"+suffix]=label+("открыть замки" if c.lock else "закрыть замки")
		if c.lock and c.key!=id:continue
		var p=fleet.cars[s].to_local(h.hips.global_position)
		if p.z< -1.12:
			a["car_hood"+suffix]=label+("закрыть капот" if c.hood else "поднять капот")
			if c.hood and (c.flat or c.engine<(12 if s==2 else 6)) and field.cash(id)>=200:a["car_fix"+suffix]=label+"починить за 200 ₽"
		elif p.z>1.12:
			a["car_boot"+suffix]=label+("закрыть багажник" if c.boot else "открыть багажник")
			if not c.boot:continue
			if c.item!="" and field.empty(h):a["car_out"+suffix]=label+"выгрузить предмет"
			elif c.item=="" and loadable(h):a["car_load"+suffix]=label+"положить предмет"
			var seat=5 if s==2 else 3
			if c.person:a["car_exit"+suffix]=label+"высадить пассажира"
			elif not fleet.occupied(s,seat):
				if field.gripping(h) and field.mod.gm.hostage.alive:a["car_seat"+suffix+"_0"]=label+"посадить заложника"
				for uid in field.roster:
					var t=field.human(uid)
					if is_instance_valid(t) and t.alive and t.is_arrested and uid not in field.ride.running and ops.near(h,t,1.75):a["car_seat"+suffix+"_"+str(uid)]=label+"посадить "+ops.names(uid)
	return a

func act(h,key):
	var k=key.get_slice("_",1)
	var s=int(key.get_slice("_",2))
	var id=h.id
	if k=="street":
		if not field.ride.fleet.mobilize(h):return false
		purchase(3,id)
		field.pay(id,-300,"Уличный ВАЗ")
		return true
	var c=cars[s]
	var car=field.ride.fleet.cars[s]
	var uid=int(key.get_slice("_",3)) if key.count("_")==3 else 0
	match k:
		"lights","alarm","lock","boot","hood":c[k]=not c[k]
		"window":
			var rider=field.ride.running[id]
			if not rider.get("window",false) and not field.ride.can_lean(rider,h):return false
			rider.window=not rider.get("window",false)
		"horn":
			var now=Time.get_ticks_msec()
			if now<cool.get(s,0):return false
			cool[s]=now+800
			c.horn+=1
		"fix":
			field.pay(id,-200,"Ремонт")
			c.engine=12 if s==2 else 6
			c.flat=0
		"give":
			if s==field.roster[id] and field.roster[uid]==3-s:ops.inside.mark(id,"key")
			grant(s,uid)
		"pick","take":
			if k=="pick":field.pay(id,-300,"Замок")
			grant(s,id)
		"load":
			var obj=loadable(h)
			field.mod.net.send(0,obj,"RPC_detach",[0.,Vector3.ZERO,true,true])
			c.item=str(obj.get_path())
			if obj==ops.real():loaded[s]=car.global_position
		"out":
			var obj=field.get_node_or_null(c.item)
			if not is_instance_valid(obj) or ops.owner(obj):return false
			if obj==ops.real() and progress.get(s,false) and field.roster[id]==1:ops.state.boot=true
			loaded.erase(s)
			progress.erase(s)
			c.item=""
			release(s)
			obj.global_position=h.hips.global_position+Vector3.UP*.18
		"seat":
			var code=uid if uid else -1
			for a in cars.values():
				if a.person==code:return false
			c.person=code
			if uid==0:
				field.clear_escort()
				for arm in [h.armR_manager,h.armL_manager]:
					var part=h.get("grabbed_object_"+arm.direction)
					if not is_instance_valid(part) or part.get("human")!=field.mod.gm.hostage:continue
					var joint=arm.hand.get_node_or_null("hand_cross_network_pin")
					if joint:field.mod.net.send(0,joint,"RPC_set_nodes",["",""])
					field.mod.net.send(0,h,"RPC_update_grabbed_object",[arm.direction,""])
		"exit":
			var person=passenger(s)
			var pos=field.ride.fleet.exit_at(s,car.global_transform,person,5 if s==2 else 3)
			if pos==null:return false
			c.person=0
			unstrap(s)
			if is_instance_valid(person):field.mod.net.send(0,person,"RPC_teleport_to",[pos,Vector3(0,car.global_rotation.y,0)])
		_:return false
	return true

func passenger(s):
	var id=cars[s].person
	return field.mod.gm.hostage if id==-1 else field.human(id)

func unstrap(s):
	if not riders.has(s):return
	for pair in riders[s]:
		if is_instance_valid(pair[0]) and is_instance_valid(pair[1]):pair[0].remove_collision_exception_with(pair[1])
	riders.erase(s)

func release(s):
	if not cargo.has(s):return
	var a=cargo[s]
	if is_instance_valid(a[0]):
		a[0].visible=a[1]
		a[0].freeze=a[2]
		a[0].collision_layer=a[3]
		a[0].collision_mask=a[4]
	cargo.erase(s)

func physics():
	for s in cars:
		var car=field.ride.fleet.cars.get(s)
		if not is_instance_valid(car):continue
		var c=cars[s]
		if c.item!="":
			var o=field.get_node_or_null(c.item)
			if is_instance_valid(o) and not ops.owner(o):
				if not cargo.has(s):cargo[s]=[o,o.visible,o.freeze,o.collision_layer,o.collision_mask]
				o.hide()
				o.freeze=true
				o.collision_layer=0
				o.collision_mask=0
				o.global_position=car.to_global(Vector3(0,.71,1.3))
		if effects.has(s):
			for i in effects[s].beacons.size():effects[s].beacons[i].visible=c.alarm and (Time.get_ticks_msec()/220)%2==i
		if not c.person:continue
		var h=passenger(s)
		if not is_instance_valid(h) or not is_instance_valid(h.bones):continue
		if not riders.has(s):
			riders[s]=[]
			for b in h.bones.get_children():
				if b is PhysicsBody3D:
					for part in field.ride.fleet.parts(car):
						b.add_collision_exception_with(part)
						riders[s].append([b,part])
		var delta=car.to_global(field.ride.fleet.seat_point(s,5 if s==2 else 3))-h.hips.global_position
		for b in h.bones.get_children():
			if b is RigidBody3D:
				b.global_position+=delta
				b.linear_velocity=Vector3.ZERO

func tick():
	for s in cars:
		var c=cars[s]
		if c.item!="":
			var o=field.get_node_or_null(c.item)
			if not is_instance_valid(o) or ops.owner(o):
				progress.erase(s)
				loaded.erase(s)
				release(s)
				c.item=""
				field.changed=true
		if c.person:
			var h=passenger(s)
			if not is_instance_valid(h) or not h.alive or (c.person>0 and not h.is_arrested):
				c.person=0
				unstrap(s)
				field.changed=true
	for id in track.keys():
		if id not in field.ride.running:track.erase(id)
	for id in field.ride.running:
		var r=field.ride.running[id]
		if r.kind!="car":continue
		var s=r.vehicle
		if r.get("window",false):
			var shooter=field.human(id)
			if not field.able(shooter) or not field.sidearm(shooter) or not field.ride.can_lean(r,shooter):
				r.window=false
				field.changed=true
		var p=field.ride.fleet.cars[s].global_position
		if not track.has(id) or track[id][0]!=s or track[id][1]!=r.seat:track[id]=[s,r.seat,p]
		var d=track[id][2].distance_to(p)
		if d>=10.:ops.cards.record(id,"pilot" if not r.seat else "passenger")
		if r.seat:continue
		var team=field.roster[id]
		if s!=3 and d>=8. and team==3-s:ops.state["jack" if s==2 else "impound"]=true
		if not cars.has(s):continue
		if loaded.has(s) and team!=1:loaded[s]=p
		if team==1 and loaded.has(s) and loaded[s].distance_to(p)>=6.:progress[s]=true
		if (team==4 or (team==2 and s==2)) and cars[s].person==-1:
			if track[id].size()!=4:track[id].append(p)
			if track[id][3].distance_to(p)>=6.:ops.state["chauffeur" if team==4 else "convoy"]=true
		elif track[id].size()==4:track[id].pop_back()

func tone(car,loop):
	var sound=AudioStreamPlayer3D.new()
	car.add_child(sound)
	var clip=AudioStreamWAV.new()
	var bytes=PackedByteArray()
	bytes.resize(16000 if loop else 5200)
	var a=0.
	for i in bytes.size():
		a+=TAU*(660.+220.*sin(TAU*i/16000.) if loop else 360.)/16000.
		bytes[i]=int(58.*sin(a)+36.*sin(a*1.25))&255
	clip.format=AudioStreamWAV.FORMAT_8_BITS
	clip.mix_rate=16000
	clip.data=bytes
	if loop:
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_end=bytes.size()
	sound.stream=clip
	sound.unit_size=8.
	sound.volume_db=-8.
	return sound

func install(s,car):
	var fx={"horn":0,"lights":[],"beacons":[],"beep":tone(car,false),"cry":tone(car,true)}
	var z=1.88 if s==2 else 1.65
	for sign_x in [-1,1]:
		var l=SpotLight3D.new()
		car.add_child(l)
		l.position=Vector3(sign_x*.53,.66,-z)
		l.spot_range=23.
		l.spot_angle=28.
		l.light_energy=3.
		l.light_color=Color("ffe7b0")
		fx.lights.append(l)
		if s==2:
			var b=OmniLight3D.new()
			car.add_child(b)
			b.position=Vector3(sign_x*.4,1.93,-.7)
			b.omni_range=6.
			b.light_energy=5.
			b.light_color=Color("2472ff" if sign_x==1 else "ff2020")
			b.visible=false
			fx.beacons.append(b)
	var p=CPUParticles3D.new()
	p.amount=16
	p.lifetime=1.8
	p.direction=Vector3.UP
	p.gravity=Vector3(.1,1.,.04)
	p.initial_velocity_min=.34
	p.initial_velocity_max=.68
	p.scale_amount_min=.1
	p.scale_amount_max=.38
	p.mesh=BoxMesh.new()
	p.mesh.material=StandardMaterial3D.new()
	p.mesh.material.albedo_color=Color("474946")
	car.add_child(p)
	p.position=Vector3(0,1.,-z+.35)
	fx.smoke=p
	fx.bays=Bays.new()
	fx.bays.install(car,s==2)
	effects[s]=fx
