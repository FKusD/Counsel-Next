extends RefCounted
# The information is non-exclusive. Only the first report pays.
const Gear=preload("res://mods/Counsel/gear.gd")
const SITES=["Tolik","RepairSlip","RentBook","PostCard"]
const JOBS=[
	["Ремонтный талон",250,"Мастерская • красная папка на верстаке","Видик с парома унесли чинить. Глянь, на кого выписан талон.","Талон на Семёнова. Так это ж мой сосед!"],
	["Журнал аренды",300,"Жилконтора • красная папка на первом столе","Мой бокс втихую сдали ещё раз. Узнай, кто подписал.","Завхоз расписался? А вчера у меня же ключ просил."],
	["Извещение",350,"Проходная парадная • красная папка у почтовых ящиков","Из Выборга пришли кассеты. Узнай, на какой почте их оставили.","На Садовой? Успею до закрытия. Держи, как договаривались."]
]
var previous=-1
var job=-1
var paid=false
var progress={}
var root
var points=[]

func reset():
	if is_instance_valid(root):root.queue_free()
	root=null
	points.clear()
	progress.clear()
	paid=false
	job=-1

func mount(level,field):
	if is_instance_valid(root):return
	for site in SITES:
		if not level.has_node("map/"+site):return
	root=Node3D.new()
	root.name="GarageErrand"
	level.add_child(root)
	for i in SITES.size():
		var marker=Node3D.new()
		root.add_child(marker)
		marker.global_position=level.get_node("map/"+SITES[i]).global_position
		var size=Vector3(.34,.08,.28) if i else Vector3(.56,.74,.38)
		var bar=Gear.solid(marker,size,Vector3.ZERO,"893326")
		bar.visible=false
		var point=Gear.interaction(marker,bar,Vector3.ZERO,size,JOBS[i-1][0] if i else "ДЯДЯ ТОЛИК","Сверить запись" if i else "Поговорить",use.bind(field,i))
		points.append(point)

func start(level,field):
	if job>=0:return
	mount(level,field)
	if not is_instance_valid(root):return
	var choices=[0,1,2]
	choices.erase(previous)
	job=choices[field.rng.randi_range(0,choices.size()-1)]
	previous=job

func snapshot(id):
	if job<0:return {}
	var step=progress.get(id,0)
	if paid and step!=3:step=4
	return {"step":step,"job":job if step in [1,2,3] else -1}

func transition(field,before,after):
	if after.is_empty() or before==after:return
	var msg=""
	var j=after.job
	match after.step:
		1:msg=JOBS[j][3]+" Кто первый скажет, тому "+str(JOBS[j][1])+" ₽."
		2:msg="Запомнил. Успей вернуться к Толику раньше остальных."
		3:msg=JOBS[j][4]+"   +"+str(JOBS[j][1])+" ₽"
		4:
			if before.get("step",0) in [1,2]:msg="Толик уже обо всём узнал. Деньги ушли другому."
	if msg!="":field.mod.notice(msg,5600)

func hint(state):
	match state.get("step",-1):
		1:return "Толик  /  "+JOBS[state.job][2]
		2:return "Толик  /  Вернуться в открытый гараж у мастерской"
	return ""

func near_site(p,i):
	if not is_instance_valid(root) or i<0 or i>=points.size():return false
	var q=points[i].global_position
	if absf(p.y-q.y)>.9 or p.distance_to(q)>1.86:return false
	if i==0 and (p.z<q.z+.35 or p.z> -11.8):return false
	var ray=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.43,q,1)
	return root.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func update(field,h):
	var state=field.data.get("tolik",{})
	var step=state.get("step",-1)
	var ready=step in [0,1,2] and field.mod.gm.current_phase==3 and not field.blocks() and not field.mod.opened and field.able(h) and not field.gripping(h) and not field.ladder.moving
	for i in points.size():
		var target=(state.job+1 if step==1 else 0)
		points[i].enabled=ready and target==i and near_site(h.hips.global_position,i)
		if i==0:points[i].description="Передать сведения" if step==2 else "Поговорить"

func use(h,_alternate,field,i):
	if h!=field.human(field.mod.uid) or not points[i].enabled:return
	var step=field.data.tolik.step
	field.request(["tolik_talk","tolik_read","tolik_report"][step])

func act(field,h,key):
	if job<0 or paid or field.ops.cards.settled or not field.able(h) or field.gripping(h):return false
	var id=h.id
	var step=progress.get(id,0)
	if key!=["tolik_talk","tolik_read","tolik_report"][step]:return false
	if not near_site(h.hips.global_position,job+1 if step==1 else 0):return false
	progress[id]=step+1
	if step==2:
		paid=true
		field.pay(id,JOBS[job][1],"Поручение • "+JOBS[job][0])
	return true
