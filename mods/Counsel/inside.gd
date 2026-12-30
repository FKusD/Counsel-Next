extends RefCounted
# Per-player server state. Only view() goes on the wire, never the assignment table.
const ORDERS={
	"tip":[800,"Встретьтесь с противником и передайте план своей стороны через «Задачу» в пределах 2,3 м."],
	"arms":[1200,"Передайте противнику огнестрельное оружие своей команды. Он должен взять его в руку рядом с вами в течение 8 с."],
	"key":[1500,"Передайте ключи от служебной машины противнику при личной встрече."],
	"folder":[1300,"Передайте красное досье противнику. Он должен взять его рядом с вами в течение 8 с."]
}
var chosen={}
var previous={}
var done={}
var intel={}
var custody={}
var closed=false

func reset():
	chosen.clear()
	done.clear()
	intel.clear()
	custody.clear()
	closed=false

func draw(roster,owners,keys,has_file,excluded,rng):
	reset()
	for side in [1,2]:
		var group=roster.keys().filter(func(id):return roster[id]==side)
		if group.size()<3 or (3-side) not in roster.values() or rng.randi_range(0,99)>=10:continue
		group.erase(excluded)
		var id=group[rng.randi_range(0,group.size()-1)]
		var pool=["tip"]
		if id in owners:pool.append("arms")
		if has_file:pool.append("folder")
		if keys.get(side,{}).get("key")==id:pool.append("key")
		if pool.size()>1:pool.erase(previous.get(side,""))
		chosen[id]=pool[rng.randi_range(0,pool.size()-1)]
		previous[side]=chosen[id]

func wants(id,k):
	return not closed and chosen.get(id)==k and not done.has(id)

func mark(id,k):
	if not wants(id,k):return false
	done[id]=true
	return true

func view(id,side,out):
	if intel.has(side):out.intel=intel[side]
	if not chosen.has(id):return
	var row=ORDERS[chosen[id]]
	var role="Продажный полицейский" if side==2 else "Информатор"
	out.inside=[side,row[0],"Поручение выполнено." if done.has(id) else row[1],role]

func transfer(field,obj,holder,kind,now):
	if not is_instance_valid(obj) or not holder:return false
	if wants(holder,kind):
		custody[obj]=[holder,now]
		return false
	if not custody.has(obj):return false
	var entry=custody[obj]
	custody.erase(obj)
	var id=entry[0]
	if now-entry[1]>8000 or field.roster.get(holder)!=3-field.roster[id]:return false
	var source=field.human(id)
	var target=field.human(holder)
	if not field.able(source) or not field.able(target) or not field.mod._in_sight(source,target,3.):return false
	return mark(id,kind)

func settle(alive):
	var amounts={}
	if closed:return amounts
	closed=true
	for id in done:
		if id in alive:amounts[id]=ORDERS[chosen[id]][0]
	return amounts
