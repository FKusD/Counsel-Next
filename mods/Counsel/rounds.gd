extends RefCounted
## One independent pool per side. Only the host draws.
# Keep the scenario registered on clients. Only the host chooses it.
# Paused until the simultaneous teleport/disarm can be tested on live peers.
const DOUBLE_ENABLED := false
const EXTRA := ["visit","summit","marked","graft","witness","vip","corridor","file","double","free","custody","relay","quiet","terms"]
const TASKS := {
	"alive":["Никто не погиб, включая заложника",800],
	"silent":["Обмен без единого выстрела",1200],
	"profit":["Обе команды получили прибыль",500],
	"contract":["Исполнить подписанный договор на точную сумму",600],
	"relay":["Провести обмен через адвокатов. Возьмите сумку и поведите заложника",750],
	"duo":["Оба адвоката выжили",300],
	"yield":["Оформить добровольную сдачу бандита",900]}
var pools := {}
var tasks := []
var previous := {}
var originals := {}
var prior := {}
var last_base := {}

func classic(side: int, sample: Array, first: String) -> String:
	# Keep the original weights (two standard, one per special). A draw for
	# one side never consumes an unused ticket from the other side.
	var pool: Array = originals.get(side,[])
	if pool.is_empty():
		pool = [sample[0],sample[0],sample[1],sample[2],sample[3]]
		pool.shuffle()
		originals[side] = pool
		if first in pool:
			pool.erase(first)
			return first
	return pool.pop_back()

var last_task := ""

func draw(band: int, police: int, side := 1, lawyers := true) -> String:
	var pool: Array = pools.get(side,[])
	var last: String = previous.get(side,"")
	if pool.is_empty():
		pool = EXTRA.duplicate()
		pool.append_array(["classic","classic","classic","classic","classic"])
		pool.shuffle()
		pools[side] = pool
	var legal := []
	for k in pool:
		if not lawyers and k in ["visit","summit","terms","relay","free"]:continue
		if k == "double" and (not DOUBLE_ENABLED or mini(band,police) < 2): continue
		legal.append(k)
	if legal.is_empty():
		pool.clear()
		return draw(band,police,side,lawyers)
	# Reserve enough non-classic cards to separate identical tickets.
	var classics := legal.count("classic")
	if legal.size()==legal.count(last):
		pool.clear()
		return draw(band,police,side,lawyers)
	if last!="classic" and classics > legal.size()-classics:
		legal = ["classic"]
	else:
		legal = legal.filter(func(k): return k != last)
	prior[side] = last
	last = legal.pick_random()
	previous[side] = last
	pool.erase(last)
	return last

func roll(band: int, police: int, lawyers := true) -> Dictionary:
	return {1:draw(band,police,1,lawyers),2:draw(band,police,2,lawyers),4:draw(band,police,4) if lawyers else "classic"}

func task(kind: String, lawyers: int) -> String:
	var possible := TASKS.keys()
	if lawyers < 2: possible.erase("duo")
	if kind == "assault":
		for k in ["silent","contract","relay"]: possible.erase(k)
	if kind in ["double","assault"]: possible.erase("yield")
	var valid := tasks.filter(func(k): return k in possible)
	if valid.is_empty() or (valid.size() == 1 and valid[0] == last_task):
		tasks = possible.duplicate()
		valid = possible.duplicate()
	if valid.size() > 1: valid.erase(last_task)
	last_task = valid.pick_random()
	tasks.erase(last_task)
	return last_task


func stock(side: int, list: Array, selected: String) -> String:
	# Two-team rounds keep the game's objectives, with a different roll after a repeat.
	if selected == last_base.get(side,""):
		var options := list.filter(func(i): return i!=selected)
		selected = options.pick_random()
	last_base[side] = selected
	return selected

func reserve(side: int, options: Array) -> String:
	var possible := options.filter(func(k): return k != previous.get(side,"") and k != prior.get(side,""))
	if possible.is_empty(): possible = options.filter(func(k): return k != previous.get(side,""))
	prior[side] = previous.get(side,"")
	previous[side] = possible.pick_random()
	return previous[side]
