extends Resource
class_name DogTuning

## Tuning numbers for WildDog, kept out of the script so playtest tweaks are
## a .tres edit. Default: res://resources/tuning/dog_tuning.tres. All
## placeholders -- tune after playtest.

@export_group("Movement")
@export var speed := 110.0
@export var roam_speed_factor := 0.4
## How far it wanders from its den when it has no roam_rect.
@export var wander_radius := 60.0
## How far it strays from the den while resting.
@export var rest_radius := 20.0
@export var arrive_distance := 4.0
## Pushing against a wall this long picks somewhere else to go.
@export var stuck_seconds := 2.0

@export_group("Chase and bite")
## Shells meet near 24px (player half-extent 16 + dog half-extent 8), so the
## bite range must be above that or a dog that has caught you never bites.
@export var bite_range := 28.0
@export var bite_damage := 10.0
@export var bite_cooldown := 1.5
## Gives up the chase when you get this much further than it can detect.
@export var lose_interest_factor := 1.5

@export_group("Scaring it off")
@export_range(0.0, 1.0) var scare_chance := 0.5
@export var scare_duration := 6.0
@export var scare_range := 80.0
@export var scare_click_cooldown := 1.0
## Chance of twisting your ankle lunging at it, on a successful scare.
@export_range(0.0, 1.0) var sprain_chance := 0.2

@export_group("Clicks and taming")
@export var click_radius := 20.0
@export var interact_range := 64.0
## Standing still while it decides to take food from your hand.
@export var offer_seconds := 6.0
## Calm feedings before it trusts you.
@export var stray_feedings_needed := 3
@export var yard_feedings_needed := 2
## A tame dog lifts hope once.
@export var tame_hope := 8.0

@export_group("Daily food")
## A dog that left you needs this many calm feedings to trust you again.
@export var returned_feedings_needed := 5
## Mood when it leaves after two missed mornings.
@export var left_hope := -12.0

@export_group("Risk")
## A dog's health. Only a companion takes bites (from a feral dog).
@export var health := 40.0
## A companion growls at another living dog this close...
@export var growl_range := 100.0
## ...at most this often (seconds).
@export var growl_cooldown := 20.0
## Mood when your dog is killed.
@export var died_hope := -20.0

@export_group("Home at night")
## Where a companion lies, relative to the bed in your home.
@export var bed_offset := Vector2(0, 26)
## Small mood lift when it beds down beside you (at most once a night).
@export var bed_hope := 3.0

@export_group("Following")
@export var follow_stop := 36.0
@export var follow_speed := 200.0
