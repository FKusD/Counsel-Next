extends RefCounted

const DURATION_MS = 150000
const MOVE = 1.25
const DAMAGE = 0.75
const STUN = 0.75

# The host sends remaining time, never an absolute tick from another machine.
var deadlines = {}
var finished = {}
var applied = {}

func start(h, now):
	deadlines[h.id] = now + DURATION_MS
	apply(h)

func apply(h):
	if applied.has(h.id) or not is_instance_valid(h.bones):return
	var parts = []
	for b in h.bones.get_children():
		if not "damage_resistance" in b:continue
		parts.append([weakref(b), b.damage_resistance])
		# Native blood loss and tissue damage both divide by this resistance.
		b.damage_resistance /= DAMAGE
	applied[h.id] = [weakref(h), parts]

func stop(id):
	if applied.has(id):
		for part in applied[id][1]:
			var b = part[0].get_ref()
			if is_instance_valid(b):b.damage_resistance = part[1]
		applied.erase(id)
	deadlines.erase(id)
	finished[id] = true

func reset():
	for id in deadlines.keys():stop(id)
	finished.clear()

func active(h, now):
	return deadlines.get(h.id, 0) > now and h.alive and applied.has(h.id) and applied[h.id][0].get_ref() == h

func snapshot(now):
	var remaining = {}
	for id in deadlines:
		if deadlines[id] > now:remaining[id] = deadlines[id] - now
	return remaining

func receive(remaining, field, now):
	for id in deadlines.keys():
		if not remaining.has(id):stop(id)
	for id in remaining:
		if finished.has(id) or remaining[id] <= 0:continue
		# A repeated field update cannot extend a drink or compound its bonus.
		var until = now + mini(remaining[id], DURATION_MS)
		deadlines[id] = mini(deadlines.get(id, until), until)
	tick(field, now)

func tick(field, now):
	var changed = false
	for id in deadlines.keys():
		var h = field.human(id)
		if now >= deadlines[id] or (is_instance_valid(h) and not h.alive) or (applied.has(id) and (not is_instance_valid(h) or applied[id][0].get_ref() != h)):
			stop(id)
			changed = true
		elif is_instance_valid(h) and not applied.has(id):
			apply(h)
	return changed

func label(id, now):
	var seconds = ceili((deadlines.get(id, 0) - now) / 1000.0)
	return "Кофе  %d:%02d" % [seconds / 60, seconds % 60] if seconds > 0 else ""
