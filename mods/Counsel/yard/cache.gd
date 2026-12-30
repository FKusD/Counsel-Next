extends RefCounted
const Gear=preload("res://mods/Counsel/gear.gd")
const REWARD=3000
const NAMES=["SILVER SPIRIT","СЕДАН","SILVER CLOUD","BMW 750iL · E38","VOLVO 850 ESTATE"]
const WAGON=4
const MAXIM=4
const PAY=[0,0,450,REWARD]
const CONTENT=["Пусто","Аптечка  ·  +15 к крови","Забрать 450 ₽","Забрать 3 000 ₽","Забрать «Максим»"]
var car=0
var loot=3
var last_rich=false

static func prize(roll):
	if roll<30:return 0
	if roll<65:return 1
	return 2 if roll<90 else 3

static func cargo(model,roll):
	if model==WAGON:return MAXIM if roll<70 else 2
	return prize(roll)

func draw(rng):
	car=rng.randi_range(0,NAMES.size()-1)
	loot=cargo(car,rng.randi_range(0,99))
	if last_rich and loot==3:loot=2
	last_rich=loot==3
const SITES=["Pry","Lock","Boot","Stash"]
const KEYS=["cache_pick","cache_force","cache_lid","cache_cash"]
const LABELS=["МОНТИРОВКА","НАВЕСНОЙ ЗАМОК","ROLLS-ROYCE","ПАЧКИ КУПЮР"]
const SIZE=[Vector3(.33,.86,.48),Vector3(.36,.44,.28),Vector3(.91,.34,.28),Vector3(1.08,.41,.58)]
var root
var city
var step=0
var holder=0
var wait_until=0
var points=[]
var revision=0
var drop
var last_floor
var home
var probe=BoxShape3D.new()

func _init():
	probe.size=Vector3(.854,.212,.43)

func reset():
	if is_instance_valid(city):
		city.bay(0,false)
		city.place_bar(null)
	drop=null
	last_floor=null
	if is_instance_valid(root):root.queue_free()
	root=null
	city=null
	points.clear()
	holder=0
	revision=0
	wait_until=0
	step=0

func mount(level,field):
	if is_instance_valid(root):return
	if not level.has_node("map/Pry"):return
	city=level.get_node("map/City")
	root=Node3D.new()
	root.name="BayControls"
	level.add_child(root)
	for i in 4:
		var p=Node3D.new()
		root.add_child(p)
		p.global_position=level.get_node("map/"+SITES[i]).global_position
		var bar=Gear.solid(p,SIZE[i],Vector3.ZERO,"81583c")
		bar.visible=false
		points.append(Gear.interaction(p,bar,Vector3.ZERO,SIZE[i],LABELS[i],["Забрать","Сорвать замок","Открыть багажник","Забрать 3 000 ₽"][i],use.bind(field,i)))

	points[0].interact_range=2.48
	home=points[0].get_parent().global_position

func snapshot(id):
	return {"s":step,"mine":holder==id and step==1,"v":revision,"drop":drop,"car":car if step>=2 else 0,"loot":loot if step>=3 or (step==2 and car==WAGON and loot==MAXIM) else -1} if is_instance_valid(root) else {}

func tick(field):
	if step!=1:return
	var h=field.human(holder)
	if is_instance_valid(h) and is_instance_valid(h.hips) and not field.ride.running.has(holder):
		var spot=floor_at(h.hips.global_position)
		if spot!=null:last_floor=spot
	if holder in field.mod.participants() and is_instance_valid(h) and h.alive and not h.is_arrested:return
	drop=last_floor
	place(drop)
	step=0
	holder=0
	revision+=1
	field.changed=true

# Keep the latest reachable floor. Even after disconnect, the last safe
# sample survives removal of the human. Skip thin ledges, walls and ceilings.
func floor_at(p):
	var space=root.get_world_3d().direct_space_state
	var query=PhysicsShapeQueryParameters3D.new()
	query.collision_mask=1
	query.shape=probe
	for offset in [Vector3.ZERO,Vector3.LEFT*.51,Vector3.RIGHT*.51,Vector3.BACK*.51,Vector3.FORWARD*.51,Vector3.LEFT*.91,Vector3.RIGHT*.91,Vector3.BACK*.91,Vector3.FORWARD*.91]:
		var a=p+offset+Vector3.UP*.13
		var hit=space.intersect_ray(PhysicsRayQueryParameters3D.create(a,a-Vector3.UP*2.35,1))
		if hit.is_empty() or hit.normal.y<.8:continue
		var q=hit.position+Vector3.UP*(.146 if hit.normal.y>.985 else .274)
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.11,q,1)).is_empty():continue
		query.transform=Transform3D(Basis.IDENTITY,q)
		if space.intersect_shape(query,1).is_empty():return q
	return null

func place(p):
	if not is_instance_valid(city):return
	city.place_bar(p)
	var m=points[0].get_parent()
	m.global_position=home if p==null else p
	m.rotation.z=0. if p==null else -PI/2.

func hint(state):
	if state.get("mine",false):return "Монтировка  /  Железный гараж напротив сквера"
	return ""

func near_site(p,i):
	if not is_instance_valid(root) or i<0 or i>=4:return false
	var q=points[i].global_position
	if absf(p.y-q.y)>1.11 or p.distance_to(q)>1.79:return false
	if i==1 and p.z< -3.49:return false
	if i>=2 and (p.z< -11.33 or p.z> -9.61 or absf(p.x-15.75)>1.08):return false
	var ray=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.43,q,1)
	return root.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func update(field,h):
	var state=field.data.get("bay",{})
	var stage=state.get("s",0)
	city.bay(stage,true,state.get("car",0),state.get("loot",-1))
	points[2].title=NAMES[state.get("car",0)]
	var mounted=state.get("car",0)==WAGON and state.get("loot",-1)==MAXIM
	points[2].description="Освободить крепление" if mounted else "Открыть багажник"
	points[3].title="РАЗБИТОЕ СТЕКЛО" if mounted else "БАГАЖНИК"
	points[3].description=CONTENT[state.get("loot",0)] if stage>=3 else "Осмотреть"
	if stage==0:place(state.get("drop"))
	var ok=not state.is_empty() and field.mod.gm.current_phase==3 and not field.blocks() and not field.mod.opened and field.able(h) and not field.gripping(h) and not field.ladder.moving
	for i in 4:
		var active=(stage==i or (i==1 and stage==0)) and (i!=3 or state.loot>0)
		points[i].enabled=ok and active and near_site(h.hips.global_position,i)
	points[1].description="Сорвать замок" if state.get("mine",false) else "Осмотреть замок"

func use(h,_alternate,field,i):
	if h!=field.human(field.mod.uid) or not points[i].enabled:return
	if i==1 and not field.data.bay.mine:
		var note="Монтировку уже кто-то утащил."
		if field.data.bay.s==0:
			note="Нужна монтировка. Ищи рядом с кроватью в квартире с приставной лестницей." if field.data.bay.drop==null else "Монтировку обронили. Ищи на земле."
		field.mod.notice(note)
	else:field.request(KEYS[i])

func issue_maxim(field,h):
	var g=field.mod.globals
	if not g.object_list.has("counsel_maxim") or not g.object_list.has("magazine_bubenka"):return false
	var gun=g.spawn_object("counsel_maxim",h.id,h.hips.global_position)
	if not is_instance_valid(gun):return false
	if not is_instance_valid(gun.magazine_point):
		g.remove_object(gun)
		return false
	var box=g.spawn_object("magazine_bubenka",h.id,gun.magazine_point.global_position)
	if not is_instance_valid(box):
		g.remove_object(gun)
		return false
	field.mod.net.send(0,box,"RPC_attach",[gun.magazine_point.get_path(),gun.get_path()])
	field.mod.net.send(h.id,h,"RPC_equip_item",[0,gun.get_path()])
	return true

func act(field,h,key):
	if step>=4 or not is_instance_valid(root) or field.ops.cards.settled:return false
	if not field.able(h) or field.gripping(h) or Time.get_ticks_msec()<wait_until:return false
	if key!=KEYS[step] or not near_site(h.hips.global_position,step):return false
	if step==1 and holder!=h.id:return false
	if step==3 and loot==0:return false
	if step==3 and loot==MAXIM and (car!=WAGON or not issue_maxim(field,h)):return false
	step+=1
	revision+=1
	if step==1:
		holder=h.id
		last_floor=floor_at(h.hips.global_position)
		if last_floor==null:last_floor=drop if drop!=null else home
		drop=null
	else:holder=0
	if step in [2,3]:wait_until=Time.get_ticks_msec()+(880 if step==2 else 600)
	if step==4:
		if loot==1:field.meal(h,15.,.08)
		elif loot!=MAXIM:field.pay(h.id,PAY[loot],"Деньги из багажника")
	return true
