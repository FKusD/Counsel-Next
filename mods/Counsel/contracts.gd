extends RefCounted
# Optional contracts are drawn after preparation, when the equipment is actually there.
# Keys, eligibility, event state and individual payouts never come from the client.
const JOBS={
	"dark":[1,950,"Под покровом темноты","Возьмите настоящую сумку при отключённом электричестве и получите выкуп."],
	"relaybag":[1,950,"Смена курьера","Передайте настоящую сумку от одного бандита другому и получите выкуп."],
	"pickup":[1,850,"Из рук в руки","Примите настоящую сумку прямо от SMOG на расстоянии до 3 м за 8 с и получите выкуп."],
	"exit":[1,900,"План отхода","После получения сумки пронесите её 8 м одним курьером и обеспечьте выкуп."],
	"light":[2,850,"Вернуть свет","Восстановите питание после отключения бандой и спасите заложника."],
	"escort":[2,1100,"Под охраной","Спасите заложника. У точки спасения в конце должны быть два свободных сотрудника в радиусе 5 м."],
	"convoy":[2,1200,"Бронегруппа","Провезите заложника в броневике SMOG 6 м за рулём и спасите его."],
	"returnbag":[2,1000,"Возврат выкупа","Верните настоящую сумку в руки SMOG после контакта с бандой и спасите заложника."],
	"jack":[1,1800,"Большой куш","Получите выкуп и увезите броневик SMOG на 8 м."],
	"uniform":[1,900,"Свой среди чужих","Закончите раунд в форме SMOG на свободе."],
	"ransom":[1,1500,"Похищение века","Освободите задержанного сотрудника в обмен на отдельные 250 ₽ через «Задачу»."],
	"erase":[1,800,"Без свидетелей","Заберите и уничтожьте протокол переговоров через «Задачу»."],
	"cellar":[1,1000,"Чёрный ход","Пронесите настоящий выкуп через подвал между дворами и получите его."],
	"boot":[1,1200,"На колёсах","Провезите настоящую сумку в багажнике 6 м, выгрузите и получите выкуп."],
	"lure":[2,1300,"Подстава","Добейтесь, чтобы бандит отнёс муляж в свою зону выкупа."],
	"pin":[2,1500,"Двойное задержание","Оставьте под арестом двух живых бандитов."],
	"tape":[2,900,"Протокол переговоров","Сохраните протокол переговоров главаря у сотрудника SMOG."],
	"impound":[2,1200,"Конфискация","Угоните ВАЗ банды и проедьте на нём 8 м."],
	"guns":[2,1000,"Вещественные доказательства","Сдайте у своей точки три разных единицы оружия из рук банды через «Задачу»."],
	"save":[2,1400,"Бережливый отдел","Спасите заложника, отдав меньше половины исходного выкупа."],
	"seal":[4,800,"Нотариус","Заверьте настоящую сумку и завершите обмен с целой пломбой."],
	"secret":[4,700,"Адвокатская тайна","Составьте протокол переговоров и сохраните его у бюро."],
	"pardon":[4,1000,"Амнистия","Получите согласие противника и освободите его живого пленника."],
	"chauffeur":[4,1200,"Личный водитель","Провезите заложника 6 м за рулём и обеспечьте его спасение."],
	"disarm":[4,1500,"Оружейное эмбарго","Примите по одному добровольно сданному оружию от каждой стороны через «Задачу»."],
	"expose":[4,900,"Честное имя","Проверьте муляж или сорванную пломбу в руках и обнародуйте обман."],
}
# Pool is filtered both for team and for features present this round.
const PERSONAL={
	"flick":[0,300,"Переключите щиток и останьтесь на свободе."],
	"breaker":[0,350,"Выключите свет, затем лично включите его спустя 5 секунд."],
	"hands":[0,300,"Подержите настоящую сумку и выживите."],
	"courier":[0,400,"Пронесите сумку 8 м от места получения."],
	"read":[0,350,"Лично прочитайте протокол переговоров и выживите."],
	"pilot":[0,400,"Проедьте 10 м за рулём."],
	"passenger":[0,350,"Проедьте пассажиром 10 м."],
	"baker":[0,250,"Купите еду в булочной."],
	"underground":[0,350,"Перейдите по подвалу из одного двора в другой."],
	"snack":[0,300,"Купите еду и выйдите к палисаднику."],
	"look":[0,300,"Посетите квартиру над парадной и вернитесь вниз."],
	"quiet":[0,350,"Не стреляйте и доживите до спасения заложника."],
	"mittens":[0,300,"Встретьте конец раунда с пустыми руками на свободе."],
	"actor":[1,450,"Переоденьтесь в форму SMOG и снимите её до конца раунда."],
	"sidearm":[1,450,"Закончите с пистолетом из рук сотрудника SMOG."],
	"ownbail":[1,500,"Лично оформите выкуп пленного сотрудника."],
	"release":[1,400,"Одобрите освобождение пленника через адвоката."],
	"spare":[2,450,"Спасите заложника и сохраните главаря живым."],
	"swap":[2,450,"Передайте муляж в руки противника."],
	"bail":[2,450,"Выкупите своего напарника."],
	"report":[2,400,"Сдайте хотя бы одно оружие банды."],
	"reveal":[4,450,"Разоблачите обман с сумкой."],
	"keys":[4,500,"Получите ключи обеих машин хотя бы по разу."],
	"paper":[4,450,"Лично составьте протокол у главаря."],
	"stamp":[4,350,"Поставьте пломбу, сохранив её до обмена."],
	"amnesty":[4,450,"Лично снимите наручники по согласию другой стороны."],
	"witness":[4,400,"Подтвердите жизнь заложника и доживите до его спасения."]
}
var tasks={}
var owner=0
var goal=""
var events={}
var paid=false
var settled=false
var last={}
var last_goal=""
var winner=""
func record(id,k):
	if id<=0:return
	if not events.has(id):events[id]={}
	events[id][k]=true

func did(id,k):
	return events.get(id,{}).has(k)

static func eligible(k,x):
	if not x.get("lawyers",true) and k in ["tape","erase","read","release","paper","secret","amnesty","pardon","witness","stamp","seal","disarm","reveal","expose","keys","chauffeur"]:return false
	match k:
		"dark":return x.panel and x.bag
		"light":return x.panel
		"escort":return x.cops>=2 and x.get("depot",true)
		"convoy":return x.van
		"relaybag":return x.bag and x.band>=2
		"exit","pickup","returnbag":return x.bag
		"jack":return x.van and x.bag
		"impound":return x.sedan
		"ransom","bail","ownbail":return x.cops>=2 and not x.double
		"pin":return x.band>=2
		"cellar":return x.yard and x.bag
		"underground","look","baker","snack":return x.yard
		"lure","expose","reveal","swap":return x.fake
		"chauffeur","pilot","passenger":return x.van or x.sedan
		"boot":return x.bag and (x.van or x.sedan)
		"keys":return x.van and x.sedan
		"hands","courier","stamp","seal","save":return x.bag
		"guns":return x.weapons
		"report","sidearm","disarm":return x.get(k,false)
		"read","paper","secret","tape","erase","spare":return x.get("leader",false)
		"pardon","release","amnesty":return not x.double
		"flick","breaker":return x.panel
		"witness":return x.visit
		"actor","uniform":return x.mask
	return true

func begin(roster,x,rng):
	reset()
	for team in [1,2,4]:
		if team not in roster.values():continue
		var options=JOBS.keys().filter(func(k):return JOBS[k][0]==team and eligible(k,x))
		if options.size()>1:options.erase(last.get(team,""))
		if not options.is_empty():
			tasks[team]=options[rng.randi_range(0,options.size()-1)]
			last[team]=tasks[team]
	if roster.is_empty() or rng.randi_range(0,99)>=20:return
	var ids=roster.keys()
	owner=ids[rng.randi_range(0,ids.size()-1)]
	var available=PERSONAL.keys().filter(func(k):return PERSONAL[k][0] in [0,roster[owner]] and eligible(k,x))
	if available.size()>1:available.erase(last_goal)
	goal=available[rng.randi_range(0,available.size()-1)]
	last_goal=goal

func reset():
	tasks.clear()
	events.clear()
	winner=""
	goal=""
	owner=0
	settled=false
	paid=false

func view(id,team):
	var v={}
	if tasks.has(team):v.team=JOBS[tasks[team]].duplicate()
	if id==owner and goal!="":v.personal=PERSONAL[goal].duplicate()
	return v

func finish(m,passed,alive):
	if settled:return 0
	settled=true
	for t in tasks:
		var k=tasks[t]
		if passed.get(k,false):
			m.add(t,JOBS[k][1],JOBS[k][2])
	if owner and alive and did(owner,goal) and not paid:
		paid=true
		winner=goal
		return PERSONAL[goal][1]
	return 0
