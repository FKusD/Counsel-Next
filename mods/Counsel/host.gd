extends RefCounted
## Host-side protocol. The transport supplies participant identity, never the payload.
const Case = preload("res://mods/Counsel/case.gd")
const PROTOCOL := "counsel-next/17.15"
var game = Case.new()
var deliver: Callable
var stock := []
var roster := {}
var epoch := 0

func open(id: int, players: Dictionary, details: Dictionary, versions: Dictionary) -> bool:
	for uid in players:
		if versions.get(uid, "") != PROTOCOL:
			return false
	if not game.begin(id,players,details):
		return false
	roster = players.duplicate()
	epoch = randi_range(1, 2147483647)
	return true

func snapshot(uid: int) -> Dictionary:
	var view: Dictionary = game.view(uid)
	if not view.is_empty():
		view["stock"] = stock.duplicate()
		view["epoch"] = epoch
		view["protocol"] = PROTOCOL
	return view

func command(uid: int, token: int, kind: String, payload: Variant) -> bool:
	if epoch != token or not game.active(uid):
		return false
	match kind:
		"offer":
			return typeof(payload) == TYPE_INT and game.propose(uid, payload)
		"sign":
			return typeof(payload) == TYPE_INT and game.sign(uid, payload)
		"buy":
			return typeof(payload) == TYPE_STRING and payload in stock and game.buy(uid, payload, deliver)
	return false

func on_damage(id: int, attacker: int, target: int, initiating: bool) -> bool:
	if id != game.number or attacker == target or not roster.has(target) or not initiating:
		return false
	return game.waive(attacker)

func on_firearm(id: int, uid: int) -> bool:
	return game.number == id and game.waive(uid)

func on_death(id: int, victim: int, killer: int) -> bool:
	if game.number != id or not game.active(victim):
		return false
	if killer != victim and game.lawyer(killer):
		game.waive(killer)
	return game.death(victim, roster.get(killer, 0) if victim != killer else 0)

func on_book(id: int, copy_id: int, old: int, holder: int) -> bool:
	return game.number == id and game.move_book(copy_id, old, holder)

func finish(id: int, police: int, band: int, deal: bool) -> Dictionary:
	return game.close(id, police, band, deal)
