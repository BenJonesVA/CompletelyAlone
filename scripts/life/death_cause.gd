class_name DeathCause
extends RefCounted

## Why a life ended, worked out once at the moment health reaches 0, before
## any cleanup (permadeath spec v1 §5.4). First match wins. The lines are the
## spec's approved P0 copy; Benjamin may rewrite them -- change them here.
##
## Note: a dog bite always starts bleeding before it does damage, so a fatal
## bite reads as "bleeding" under this priority (as specified).

const LINES := {
	"infection": "Fever. The wound was never clean.",
	"bleeding": "The bleeding didn't stop.",
	"thirst": "The thirst won.",
	"hunger": "There was nothing left to eat.",
	"dog": "The dog was faster.",
	"body": "The body had nothing left.",
}
## An untreated wound infection at or above this (severe, critical) counts.
const INFECTION_FATAL_SEVERITY := 3
## A bite this recent (ms) counts as "just bitten".
const RECENT_BITE_MSEC := 3000
const BITTEN_AT_META := "bitten_at_msec"

## {"id": String, "text": String} for the player as they are right now.
static func compute(player: Node) -> Dictionary:
	return make(_id_for(player))

static func make(id: String) -> Dictionary:
	return {"id": id, "text": LINES.get(id, LINES["body"])}

static func _id_for(player: Node) -> String:
	var illness = player.illness_state
	var injuries = player.injury_state
	var stats = player.survival_stats
	if illness.severity >= IllnessState.Severity.SEVERE \
			or (injuries.infection_severity >= INFECTION_FATAL_SEVERITY and not injuries.infection_treated):
		return "infection"
	if injuries.is_bleeding:
		return "bleeding"
	if stats.thirst <= 0.0 and stats.thirst <= stats.hunger:
		return "thirst"
	if stats.hunger <= 0.0:
		return "hunger"
	if player.has_meta(BITTEN_AT_META) and Time.get_ticks_msec() - int(player.get_meta(BITTEN_AT_META)) <= RECENT_BITE_MSEC:
		return "dog"
	for dog in player.get_tree().get_nodes_in_group("dog"):
		if not dog.dead and dog.state == dog.State.CHASE and dog.global_position.distance_to(player.global_position) < 64.0:
			return "dog"
	return "body"
