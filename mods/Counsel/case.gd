extends RefCounted
## One instance per match, owned by the host. No RPC here.
## IDs are stable player identifiers, never team indexes or Steam display names.

const BAND := 1
const POLICE := 2
const COUNSEL := 4
const SIDES := [BAND, POLICE]
const START := 1000
const DEAL_BONUS := 250
const SHOP := {
	"knife": ["Нож", 150], "baton": ["Дубинка", 250], "taser": ["Шокер", 600],
	"bandage": ["Бинт", 100], "megaphone": ["Мегафон", 200], "radio": ["Рация", 300]
}
var number := -1
var live := false
var teams := {}
var funds := {}
var alive := {}
var protected := {}
var books := {} # book ID (initial owner) -> holder; 0 means dropped
var bought := {}
var fines := {}
var facts := {}
var offer := {}
var result := {}
var totals := {POLICE:0, BAND:0}
var revision := 0
var mission
var _spending := false

func begin(id: int, roster: Dictionary, data: Dictionary) -> bool:
	if live or id <= number or _spending:
		return false
	var counts := {BAND: 0, POLICE: 0, COUNSEL: 0}
	for uid in roster:
		if typeof(uid) != TYPE_INT or uid <= 0 or not counts.has(roster[uid]):
			return false
		counts[roster[uid]] += 1
	if counts[BAND] < 1 or counts[POLICE] < 1 or (counts[COUNSEL] not in [1, 2] and not (counts[COUNSEL]==0 and data.get("two_party",false))):
		return false
	for field in ["hostage", "bag", "police_goal", "band_goal"]:
		if not data.has(field):
			return false
	mission = null
	number = id
	teams = roster.duplicate()
	facts = data.duplicate(true)
	alive.clear()
	protected.clear()
	books.clear()
	bought.clear()
	fines.clear()
	offer.clear()
	result.clear()
	for uid in teams:
		alive[uid] = true
		if teams[uid] == COUNSEL:
			protected[uid] = true
			bought[uid] = []
			if not funds.has(uid):
				funds[uid] = START
	if not protected.is_empty():
		var reader: int = protected.keys().pick_random()
		books[reader] = reader
	live = true
	revision += 1
	return true

func active(uid: int) -> bool:
	return live and alive.get(uid, false)

func lawyer(uid: int) -> bool:
	return active(uid) and teams.get(uid) == COUNSEL

func waive(uid: int) -> bool:
	# Only on confirmed initiating aggression or taking a firearm.
	if not lawyer(uid) or not protected.get(uid, false):
		return false
	protected[uid] = false
	revision += 1
	return true

func death(victim: int, responsible_side: int) -> bool:
	# responsible_side is resolved by the host at the time of the damage.
	# Unknown, environmental and self-inflicted deaths use 0.
	if not active(victim):
		return false
	alive[victim] = false
	for book in books:
		if books[book] == victim:
			books[book] = 0
	var penalize := bool(protected.get(victim, false)) and responsible_side in SIDES
	if penalize:
		fines[responsible_side] = fines.get(responsible_side,0)+1
	revision += 1
	return penalize

func move_book(book: int, previous: int, holder: int) -> bool:
	# Called by authoritative inventory events only, including pickup from the ground.
	if not live or books.get(book, -1) != previous or previous == holder:
		return false
	if holder != 0 and not active(holder):
		return false
	books[book] = holder
	revision += 1
	return true

func propose(uid: int, amount: int) -> bool:
	if not lawyer(uid) or amount < 1 or amount > 999999 or not books.values().has(uid):
		return false
	if offer.get("signed", {}).size() == 2:
		return false
	revision += 1
	offer = {"author": uid, "amount": amount, "version": revision, "signed": {}}
	return true

func sign(uid: int, version: int) -> bool:
	if not active(uid) or teams[uid] not in SIDES or offer.get("version", -1) != version or offer.is_empty():
		return false
	if offer.signed.has(teams[uid]):
		return false
	offer.signed[teams[uid]] = uid
	revision += 1
	return true

func can_buy(uid: int, key: String) -> bool:
	if _spending or not lawyer(uid) or not SHOP.has(key) or key in bought[uid]:
		return false
	return funds[uid] >= SHOP[key][1]

func buy(uid: int, key: String, deliver: Callable) -> bool:
	if not can_buy(uid, key) or not deliver.is_valid():
		return false
	_spending = true
	var ok = deliver.call(uid, key)
	_spending = false
	if ok != true:
		return false
	funds[uid] -= SHOP[key][1]
	bought[uid].append(key)
	revision += 1
	return true

func adjusted(side: int, gross: int) -> int:
	# Round a half-unit in favour of the team, never make a loss smaller.
	if gross <= 0 or not fines.has(side):
		return gross
	return ((gross+3) >> 2) if fines[side] >= 2 else ((gross+1) >> 1)

func close(id: int, police: int, band: int, deal: bool) -> Dictionary:
	# Call once on the host, after mission modifiers and BEFORE match profits/salary.
	# An empty return signals a duplicate or stale event, so never credit it.
	if not live or id != number or _spending:
		return {}
	if mission != null:
		police = mission.modify(2,police)
		band = mission.modify(1,band)
	live = false
	var gross := {POLICE: police, BAND: band}
	var net := {POLICE: adjusted(POLICE, police), BAND: adjusted(BAND, band)}
	var base := floori((maxi(0, net[POLICE]) + maxi(0, net[BAND])) / 20.0)
	var extra: int = mission.reward(net) if mission != null and not protected.is_empty() else 0
	var bonus := (DEAL_BONUS if deal else 0) + extra
	if protected.is_empty():
		base=0
		bonus=0
	for uid in protected:
		funds[uid] += base + bonus
	for side in SIDES:
		totals[side] += net[side]
	result = {"bureau":not protected.is_empty(),"number": number, "gross": gross, "net": net, "base": base, "totals": totals.duplicate(),
		"bonus": bonus, "fee": base + bonus, "deal": deal}
	if mission != null:
		result["fees"] = mission.fees.duplicate()
		result["charges"] = mission.charges.duplicate()
		result["jobs"] = mission.picks.duplicate()
		result["task"] = mission.task
		result["awards"] = mission.awards.duplicate()
		result["vip_lost"] = mission.picks[2] == "vip" and not mission.alive_hostage
	revision += 1
	return result.duplicate(true)

func view(uid: int) -> Dictionary:
	# Private snapshot. Never broadcast facts, purchase history or balances.
	if not teams.has(uid):
		return {}
	var owns := active(uid) and books.values().has(uid)
	var info := {}
	var manual := facts.duplicate(true) if owns else {}
	if mission != null and live:
		info = mission.view(self,uid,Time.get_ticks_msec())
		if owns and teams[uid]!=COUNSEL and mission.has("vip"): manual.hostage = -2
	return {"number": number, "revision": revision, "team": teams[uid], "active": active(uid),
		"protected": protected.get(uid, false) and active(uid), "fines": fines.keys(), "counts": fines.duplicate(), "info":info,
		"funds": funds.get(uid, 0) if teams[uid] == COUNSEL else 0,
		"items": bought.get(uid, []).duplicate(), "offer": offer.duplicate(true),
		"facts": manual, "result": result.duplicate(true)}
