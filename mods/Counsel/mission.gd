extends RefCounted
## Server-only record for a single Hostage round. Render only view(), never this object.
const Deck = preload("res://mods/Counsel/rounds.gd")
const NAMES := {"visit":"Доказательство жизни","summit":"Встреча без гарантий","custody":"Фамильная реликвия","relay":"Через третьи руки","quiet":"Без единого выстрела","terms":"Слово дороже денег","standby":"Сохранить состав","rescue":"Живой свидетель","peace":"Тишина","classic":"Штатное задание", "assault":"Штурм и оборона", "final":"Решающий раунд",
	"marked":"Меченые купюры", "graft":"Коррупция", "witness":"Сделка со следствием",
	"vip":"Слишком важный заложник", "corridor":"Гарантированный коридор", "file":"Компромат",
	"double":"Двойной обмен", "free":"Полный карт-бланш"}
var picks := {}
var base_name := ""
var changes := []
var backup := {}
var waiting := false
var recovered := false
var captive := 0
var task: String
var target := 0
var officer := 0
var keeper := 0
var names := {}
var goals := {}
var budget := 0
var value := 0
var tagged := false
var bag_pass := false
var escort := false
var inspected := -1
var reported := false
var warned := false
var bribe := false
var paid := false
var consents := {}
var yielded := 0
var shots := false
var fired := {}
var witness_id := 0
var volunteers := {}
var meeting := {}
var watch_taken := 0
var watch_side := 0
var losses := false
var kills := {1:0,2:0}
var paper := 0
var destroyed := false
var buyer := 0
var sold := false
var rescued := false
var deployed := false
var returned := {1:false,2:false}
var held := {1:false,2:false}
var cash := 0
var bag_id := 0
var alive_hostage := true
var awards := {1:0,2:0}
var fees := {}
var charges := {1:0,2:0}
var logs := []
var done := false
var deal_ok := false
var proof := false

func has(k: String) -> bool:
	return k in picks.values()

func select_keeper(c, available: Array) -> int:
	# Use the original allocation, even before the two inventory acknowledgements arrive.
	for id in available:
		if not c.books.has(id): return id
	return available.front() if not available.is_empty() else 0

func setup(kind: Dictionary, secret: String, c, labels: Dictionary):
	picks = kind.duplicate()
	task = secret
	names = labels.duplicate()
	var teams := {1:[],2:[],4:[]}
	for id in c.teams: teams[c.teams[id]].append(id)
	target = teams[1].pick_random()
	var others: Array = teams[1].duplicate()
	others.erase(target)
	captive = target if others.is_empty() else others.pick_random()
	officer = teams[2].pick_random()
	keeper = select_keeper(c,teams[4])
	cash = c.facts.bag
	budget = cash
	value = c.facts.hostage
	var who: String = names[target]
	var cop: String = names[officer]
	for t in [1,2,4]:
		goals[t] = goal(c,picks[t],who,cop,t)
	if picks[2] == "vip":
		value *= 3
		c.facts.hostage = value
	c.facts.police_goal = NAMES[picks[2]]+" · "+goals[2]
	c.facts.band_goal = NAMES[picks[1]]+" · "+goals[1]
	c.facts.hint = goals[4]

func goal(c, key: String, who: String, cop: String, side: int) -> String:
	var p: String = c.facts.police_goal
	var b: String = c.facts.band_goal
	var a: String = c.facts.hint
	match key:
		"visit":
			b = "Допустите адвоката к заложнику для осмотра. Получите выкуп и оставьте заложника в живых. Премия 850 ₽."
			p = "Получите подтверждение от адвоката и спасите заложника. Премия 1 000 ₽."
			a = "Подойдите к живому заложнику на 2,5 м и подтвердите осмотр в инвентаре. Проведите обмен за 650 ₽ каждому."
		"summit":
			b = "Выберите переговорщика в инвентаре и встретьтесь с полицией у адвоката. Получите выкуп и сохраните своего переговорщика в живых. Премия 1 100 ₽."
			p = "Отправьте переговорщика в инвентаре на встречу с бандой у адвоката. Спасите заложника и сохраните своего представителя в живых. Премия 1 100 ₽."
			a = "Соберите представителей обеих сторон в 3 м от себя и отметьте встречу в инвентаре. За обмен при двух живых представителях по 750 ₽."
		"custody":
			b = "Снимите часы с живого заложника (откройте его кошелёк и нажмите ЛКМ на часы). За часы у банды и живого заложника в конце ещё 700 ₽."
			p = "Выведите заложника с часами на руке. Доплата 1 100 ₽."
			a = "Обеспечьте обмен и сохраните часы на руке заложника. Гонорар 600 ₽."
		"relay":
			b = "Передайте сумку через адвоката. Если её держал посредник и вы получили выкуп, ещё 900 ₽."
			p = "Передайте заложника адвокату для сопровождения и выведите его живым. Премия 1 100 ₽."
			a = "Проведите через бюро и сумку, и заложника. За состоявшийся обмен 750 ₽."
		"quiet":
			b = "Получите выкуп без выстрелов своей команды. Премия 1 000 ₽."
			p = "Эвакуируйте заложника без выстрелов своей команды. Премия 1 000 ₽."
			a = "Проведите обмен без единого выстрела с обеих сторон. Гонорар 800 ₽."
		"terms":
			b = "Получите выкуп точно по подписанному договору. За состоявшийся обмен 1 200 ₽."
			p = "Спасите заложника и передайте ровно подписанную сумму. За обмен 1 200 ₽."
			a = "Оформите договор с обеими подписями и проследите за точной суммой обмена. 700 ₽ каждому."
		"standby":
			return "Сохраните всех игроков вашей команды в живых. Премия 500 ₽."
		"rescue":
			return "Заложник должен дожить до конца раунда. Премия 500 ₽."
		"peace":
			return "Завершите раунд без выстрелов с обеих сторон. Премия 500 ₽."
		"marked":
			p = "Дайте главарю «%s» взять сумку, затем арестуйте его живым. За арест 1 500 ₽ вместо 500 ₽." % who
			b = "Получите выкуп. Если главарь «%s» ни разу не взял сумку, ещё 1 000 ₽. Через посредника можно положить её прямо в зону." % who
			a = "Возьмите сумку, проверьте купюры и решите, предупреждать ли банду о метках."
		"graft":
			p = "Спасите заложника. За каждый сэкономленный рубль выкупа получите ещё один, максимум 1 500 ₽. Можно предложить взятку за молчание."
			b = "Заберите не менее 90% исходного бюджета для премии 1 000 ₽. Сумму знает бюро."
			a = "Проверьте сумку. Обнародуйте недостачу за 350 ₽ каждому или примите предложение полиции за 500 ₽ каждому."
		"witness":
			p = "Спасите заложника и оставьте «%s» под арестом живым. Премия 1 500 ₽." % who
			b = "Получите деньги и сохраните «%s» на свободе за 1 000 ₽. Альтернатива — добровольная сдача через адвоката за 1 250 ₽." % who
			a = "Игрок «%s» подтверждает согласие в инвентаре. Подойдите к нему на 3 м со справочником и оформите сдачу. Не дайте ему погибнуть." % who
		"vip":
			p = "Награда за живого заложника утроена. Его смерть обнуляет доход SMOG за раунд."
			b = "Уточните цену у посредников. Получите за обмен хотя бы треть реальной стоимости заложника для премии 1 000 ₽."
			a = "Узнайте цену из справочника и заключите обмен на точную сумму договора. Премия 500 ₽."
		"corridor":
			p = "Спасите заложника без погибших полицейских за 1 000 ₽ сверх обычной награды."
			b = "Получите выкуп без погибших бандитов за дополнительные 1 000 ₽."
			a = "Проведите обмен без погибших с любой стороны. Бюро получит 500 ₽ каждому."
		"file":
			p = "Заберите красное досье у адвокатов и удержите до конца за 1 500 ₽. Можно предложить 500 ₽."
			b = "Выкупите досье у бюро или возьмите его в руку и уничтожьте при осмотре. Премия 1 500 ₽."
			a = "Получите предложение, одобрите его и передайте красное досье покупателю. Бюро получит 500 ₽ за первую сделку."
		"double":
			p = "Спасите заложника. Верните пленного «%s» без наручников к зоне спасения за дополнительные 1 250 ₽." % cop
			b = "Заберите выкуп. Верните пленного «%s» без наручников к зоне сумки за дополнительные 1 250 ₽." % names[captive]
			a = "Сначала обменяйте пленных, потом заложника на выкуп. Снимайте наручники в радиусе 3 м. За возврат обоих ещё 250 ₽ каждому. Для возврата подойдите к своей зоне на 5 м."
		"free":
			p = "Дополнительно 1 000 ₽ за каждого убитого бандита. За уничтожение всей банды ещё 1 000 ₽."
			b = "Дополнительно 1 000 ₽ за каждого убитого полицейского. За уничтожение всего SMOG ещё 1 000 ₽."
			a = "Договоритесь об обмене без погибших за 2 000 ₽ каждому."
	if budget < 0:
		if key == "free": a = "Добейтесь спасения заложника без погибших за 2 000 ₽ каждому."
		if key == "witness": b = "Сохраните «%s» на свободе за 1 000 ₽ либо оформите сдачу через бюро за 1 250 ₽." % who
	if c.protected.is_empty():
		if key=="file":
			p="Удержите красное досье до конца раунда. Ищите у стартовой позиции заложника. Премия 1 500 ₽."
			b="Заберите красное досье у стартовой позиции заложника и уничтожьте его при осмотре. Премия 1 500 ₽."
		b=b.replace(" Альтернатива — добровольная сдача через адвоката за 1 250 ₽.","").replace("Уточните цену у посредников. ","").replace(" Сумму знает бюро.","").replace(" Через посредника можно положить её прямо в зону.","").replace(" либо оформите сдачу через бюро за 1 250 ₽","")
		p=p.replace(" Можно предложить взятку за молчание.","")
	return {1:b,2:p,4:a}[side]

func touch_bag(c, id: int):
	if not c.active(id): return
	if id == target and not tagged:
		tagged = true
		if has("marked"): c.revision += 1
	if c.lawyer(id): bag_pass = true

func killed(c, killer: int, victim: int):
	losses = true
	var side: int = c.teams.get(killer,0)
	if side in [1,2] and c.teams.get(victim) == 3-side: kills[side] += 1

func exchange_ready() -> bool:
	return returned[1] and returned[2]

func can_yield(c, id: int) -> bool:
	return (has("witness") or task == "yield") and c.teams.get(id) == 1 and (not has("witness") or id == target) and yielded == 0

func ops(c, id: int, now: int) -> Dictionary:
	var actions := {}
	if done or not c.active(id): return actions
	var side: int = c.teams[id]
	var attorney: bool = side == 4 and id in c.books.values()
	if side==4 and witness_id==0 and c.facts.bag>=0:
		actions["visit"] = "Подтвердить, что заложник жив · 2,5 м"
	if has("summit") and meeting.is_empty():
		if side==4:
			actions["summit"] = "Зафиксировать встречу представителей · 3 м"
		elif side in [1,2]:
			actions["delegate"] = "Отказаться от участия во встрече" if volunteers.has(id) else "Стать переговорщиком"
	if not c.protected.is_empty() and can_yield(c,id):
		actions["consent"] = "Отозвать согласие на сдачу" if consents.has(id) else "Согласиться на добровольную сдачу"
	if attorney and yielded == 0 and not consents.is_empty():
		actions["arrest"] = "Оформить сдачу ближайшего игрока · 3 м"
	if (has("marked") or has("graft")) and attorney and bag_id == id:
		actions["scan"] = "Проверить купюры в руках"
	if attorney and inspected >= 0:
		if has("marked") and not warned: actions["warn"] = "Сообщить банде о метках"
		if has("graft") and inspected < budget and not reported and not paid: actions["report"] = "Обнародовать акт проверки"
	if not c.protected.is_empty() and has("graft") and not paid and not reported:
		if side == 2 and not bribe and cash < budget: actions["offer_bribe"] = "Предложить по 500 ₽ за молчание"
		if bribe and attorney and cash < budget: actions["accept"] = "Принять взятку от SMOG"
	if has("file") and not destroyed:
		if side in [1,2] and not sold and buyer != side and c.teams.get(paper) == 4:
			actions["bid"] = "Предложить за досье 500 ₽"
		if side == 4 and paper == id and buyer > 0 and not sold:
			actions["approve"] = "Одобрить продажу и передать досье вручную" if not proof else "Отменить продажу"
		if side == 1 and paper == id: actions["burn"] = "Уничтожить красное досье"
	if has("double") and deployed and (attorney or c.protected.is_empty()):
		for t in [1,2]:
			if held[t] and (attorney or side==t): actions["unlock"+str(t)] = "Снять наручники · 3 м · "+str(names[captive if t==1 else officer])
	return actions

# The adapter separately verifies proximity and actual physical objects.
func apply(c, id: int, cmd: String, now: int, other := 0, participants := {}) -> bool:
	if not ops(c,id,now).has(cmd): return false
	match cmd:
		"visit":
			if not alive_hostage:return false
			witness_id=id
			changes.append("Адвокат «%s» подтвердил, что на момент осмотра заложник был жив." % names[id])
		"delegate":
			if volunteers.has(id):volunteers.erase(id)
			else:volunteers[id]=true
		"summit":
			for t in [1,2]:
				var delegate: int=participants.get(t,0)
				if c.teams.get(delegate)!=t or not c.active(delegate) or not volunteers.has(delegate):return false
			meeting={1:participants[1],2:participants[2],4:id}
			changes.append("Встреча состоялась. Зеленомаш — %s, SMOG — %s, адвокат — %s." % [names[meeting[1]],names[meeting[2]],names[meeting[4]]])
			volunteers.clear()
		"consent":
			if consents.has(id): consents.erase(id)
			else: consents[id] = true
		"arrest":
			if not consents.has(other) or not c.active(other): return false
			yielded = other
			consents.clear()
		"scan": inspected = cash
		"report": reported = true
		"warn": warned = true
		"offer_bribe": bribe = true
		"accept":
			paid = true
			charges[2] += c.protected.size()*500
		"bid":
			buyer = c.teams[id]
			proof = false
		"approve": proof = not proof
		"burn":
			destroyed = true
			paper = 0
		"unlock1","unlock2": held[int(cmd.right(1))] = false
		_: return false
	c.revision += 1
	return true

func move_file(c, id: int):
	if destroyed or paper == id: return
	paper = id
	if not sold and proof and buyer > 0 and c.teams.get(id) == buyer and c.active(id):
		sold = true
		charges[buyer] += 500
	c.revision += 1

func view(c, id: int, now: int) -> Dictionary:
	var side: int = c.teams[id]
	var attorney := side == 4
	var notes := PackedStringArray()
	for msg in changes: notes.append(msg)
	if backup.has(id): notes.append("Выдача книги не подтверждена. Включена электронная копия.")
	if not base_name.is_empty(): notes.append("Основные правила · "+base_name)
	if has("visit") and not witness_id:
		notes.append("Бюро ещё не подтвердило состояние заложника.")
	if has("summit") and meeting.is_empty():
		notes.append("Обе стороны выбирают добровольцев в инвентаре. Подойдите к одному адвокату на 3 м. Огонь остаётся разрешён.")
		for who in volunteers:
			if c.active(who) and (attorney or side==c.teams[who]):
				notes.append("Переговорщик · "+names[who])
	if picks[side]=="custody": notes.append("Часы уже сняты." if watch_taken else "Часы пока у заложника.")
	if picks[side]=="quiet" and (fired.has(side) or (side==4 and shots)): notes.append("Условие тишины нарушено.")
	if picks[side]=="relay" and attorney: notes.append("Сумка · %s    Сопровождение · %s" % ["да" if bag_pass else "нет","да" if escort else "нет"])
	var info := {"changes":changes.duplicate(),"title":NAMES[picks[side]],"goal":goals[side],"ops":ops(c,id,now),"notes":notes,
		"custom":picks[side]!="classic"}
	if attorney:
		info["secret"] = Deck.TASKS[task].duplicate()
		var carrier: int = c.books.values().front()
		if carrier == id: notes.append("Сводка у вас. Вы ведёте договор.")
		elif c.teams.get(carrier) == 4: notes.append("Сводка у «%s». Договор ведёт коллега." % names[carrier])
		else: notes.append("Сводка сейчас вне бюро или ещё не выдана.")
		if has("marked"): notes.append("Главарь — "+names[target]+". Проверить метки можно с сумкой в руках.")
		if has("graft"): notes.append("Можно проверить сумму, сообщить о недостаче или принять взятку.")
		if has("file"): notes.append("Владелец досье подтверждает сделку при осмотре досье и отдаёт папку покупателю.")
		if inspected >= 0:
			notes.append("При проверке %d ₽." % inspected + (" Купюры помечены." if has("marked") else ""))
	if has("marked") and (picks[side] == "marked" or attorney or warned):
		notes.append("Бюро подтвердило метки. Главарь — "+names[target]+"." if warned else "Подозрение на метки.")
		notes.append("Главарь брал сумку." if tagged else "Контакта с главарём не было.")
	if reported: notes.append("Акт бюро. При проверке %d ₽ из %d ₽." % [inspected,budget])
	if paid and side != 1: notes.append("Бюро приняло оплату за молчание.")
	if has("witness") and attorney: notes.append("Подозреваемый — "+names[target]+". Для сдачи нужны согласие и дистанция до 3 м.")
	if attorney or side == 1:
		for who in consents: notes.append("Согласие на сдачу · "+names[who])
	if yielded: notes.append("Оформлена сдача · "+names[yielded])
	if has("file"):
		if destroyed: notes.append("Красное досье уничтожено.")
		elif waiting: notes.append("Хост проверяет выдачу красного досье.")
		elif paper == id: notes.append("Красное досье у вас.")
		elif attorney and paper == 0: notes.append("Красное досье выдано, сейчас ни у кого в руках.")
		elif attorney and c.teams.get(paper)==4: notes.append("Красное досье у «%s»." % names[paper])
		if buyer: notes.append(("Продано" if sold else ("Передайте досье" if proof else "Предложение")) + " · "+("SMOG" if buyer==2 else "Zelenomash")+" · 500 ₽")
	if has("double"):
		notes.append("Пленных надо вернуть к своим зонам на 5 м. Снять наручники может союзник. Если есть адвокат, он тоже может помочь.")
		for t in [2,1]:
			var who: int = captive if t==1 else officer
			notes.append(("SMOG" if t==2 else "Zelenomash")+" · "+names[who]+" · "+("погиб" if not c.alive[who] else "вернулся" if returned[t] else "в наручниках" if held[t] else "ожидается"))
		if rescued: notes.append("Заложник в зоне. Осталось вернуть пленных и передать сумку.")
	info.notes = Array(notes)
	return info

func add(side: int, amount: int, reason: String):
	if amount <= 0: return
	if side == 4: fees[reason] = amount
	else:
		awards[side] += amount
		logs.append([side,amount,reason])

# Only the team that drew an objective earns its reward. Physical events are shared.
func settle(c, bag: bool, rescue: bool, alive: bool, prisoners: Array, dead_b: int, dead_p: int):
	if done: return
	done = true
	alive_hostage = alive
	rescue = rescue and alive
	var exchange := bag and rescue
	var safe: bool = alive and not losses and dead_p+dead_b == 0 and not c.alive.values().has(false)
	deal_ok = exchange and c.offer.get("signed",{}).size()==2 and c.offer.amount == cash
	var custody: bool = c.active(target) and target in prisoners
	var voluntary: bool = yielded != 0 and c.active(yielded) and yielded in prisoners
	for side in [1,2,4]:
		match picks[side]:
			"visit":
				if witness_id and alive:
					if side==1 and bag:add(1,850,"Доказательство жизни")
					if side==2 and rescue:add(2,1000,"Доказательство жизни")
					if side==4 and exchange:add(4,650,"Осмотр")
			"summit":
				if not meeting.is_empty():
					if side==1 and bag and c.active(meeting[1]):add(1,1100,"Переговорщик")
					if side==2 and rescue and c.active(meeting[2]):add(2,1100,"Переговорщик")
					if side==4 and exchange and c.active(meeting[1]) and c.active(meeting[2]):add(4,750,"Встреча")
			"custody":
				if side==1 and alive and watch_side==1: add(1,700,"Family watch")
				if side==2 and rescue and watch_taken==0: add(2,1100,"Watch returned")
				if side==4 and exchange and watch_taken==0: add(4,600,"Реликвия")
			"relay":
				if side==1 and bag and bag_pass: add(1,900,"Escrow")
				if side==2 and rescue and escort: add(2,1100,"Escort")
				if side==4 and exchange and escort and bag_pass: add(4,750,"Два поручения")
			"quiet":
				if side==1 and bag and not fired.has(1): add(1,1000,"Silent ransom")
				if side==2 and rescue and not fired.has(2): add(2,1000,"Silent rescue")
				if side==4 and exchange and not shots: add(4,800,"Тихая сделка")
			"terms":
				if deal_ok: add(side,700 if side==4 else 1200,"Точный расчёт")
			"standby":
				if not c.teams.keys().any(func(uid): return c.teams[uid]==side and not c.alive[uid]): add(side,500,"Team safe")
			"rescue":
				if alive: add(side,500,"Witness alive")
			"peace":
				if not shots: add(side,500,"Silence")
	match picks[2]:
		"marked":
			if tagged and custody: add(2,1000,"Marked money")
		"graft":
			if rescue: add(2,clampi(budget-cash if bag else budget,0,1500),"Savings")
		"witness":
			if rescue and custody: add(2,1500,"Witness")
		"corridor":
			if rescue and dead_p==0: add(2,1000,"Safe passage")
		"file":
			if not destroyed and c.active(paper) and c.teams[paper]==2: add(2,1500,"Evidence")
		"double":
			if returned[2] and rescue: add(2,1250,"Officer returned")
		"free":
			add(2,kills[2]*1000,"Carte blanche")
			if dead_b >= c.teams.values().count(1): add(2,1000,"Gang eliminated")
	match picks[1]:
		"marked":
			if bag and not tagged: add(1,1000,"Clean money")
		"graft":
			if bag and cash*10>=budget*9: add(1,1000,"Full ransom")
		"witness":
			if voluntary and yielded == target: add(1,1250,"Plea agreement")
			elif (bag or budget<0) and c.active(target) and not custody: add(1,1000,"Witness free")
		"vip":
			if exchange and cash*3>=value: add(1,1000,"VIP ransom")
		"corridor":
			if bag and dead_b==0: add(1,1000,"Safe passage")
		"file":
			if destroyed or (sold and buyer==1): add(1,1500,"Evidence suppressed")
		"double":
			if returned[1] and bag: add(1,1250,"Captive returned")
		"free":
			add(1,kills[1]*1000,"Carte blanche")
			if dead_p >= c.teams.values().count(2): add(1,1000,"Squad eliminated")
	if c.protected.is_empty():return
	if reported: add(4,350,"Акт о недостаче")
	if paid: add(4,500,"Молчание")
	if sold: add(4,floori(500.0/c.protected.size()),"Продажа досье")
	if has("double") and exchange_ready(): add(4,250,"Возврат пленных")
	if picks[4]=="corridor" and exchange and safe: add(4,500,"Коридор без потерь")
	match picks[4]:
		"marked":
			if inspected>=0: add(4,350,"Экспертиза")
		"witness":
			if voluntary: add(4,500,"Сделка со следствием")
		"vip":
			if deal_ok: add(4,500,"Оценка заложника")
		"free":
			if safe and (exchange or (budget<0 and rescue)): add(4,2000,"Мирный исход")
	var ok := {"alive":safe,"silent":exchange and not shots,"contract":deal_ok,
		"relay":exchange and bag_pass and escort,"duo":c.protected.size()==2 and c.protected.keys().all(func(i): return c.alive[i]),
		"yield":voluntary,"profit":false}
	if ok.get(task,false): add(4,Deck.TASKS[task][1],"Поручение")

func modify(side: int, gross: int) -> int:
	if not done: return gross
	if side == 2 and picks[2] == "vip" and not alive_hostage: return 0
	var total: int = gross - charges[side]
	return total

func reward(net: Dictionary) -> int:
	if not done: return 0
	if task == "profit" and mini(net[1],net[2]) > 0: add(4,Deck.TASKS[task][1],"Поручение")
	var total := 0
	for v in fees.values(): total += v
	return total
