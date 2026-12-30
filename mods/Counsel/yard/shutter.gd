extends "res://objects/destructable_prop.gd"
# Keep the server's ordinary damage and round reset. Visibility changes alone
# don't remove a static collider, so also open the gap for subsequent shots.
func _ready():
	super._ready()
	health=base_health

func RPC_toggle_destruction_visibility(remote_id:int,value:bool):
	super.RPC_toggle_destruction_visibility(remote_id,value)
	$Solid.set_deferred("disabled",value)
