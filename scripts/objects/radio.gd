extends Interactable
class_name Radio

## The house radio. Tuning it is sitting with it for about an hour (a timed
## action, like searching). Most of the time there's static or a thin music
## loop -- a little comfort, less than your own records, and it wears off with
## repetition. Sometimes, under the static, a faint voice repeats the same
## few words. The first time lifts hope hard; it wears off like any comfort.
## You cannot answer. Nothing to save here: hearing the voice is recorded in
## Discoveries, and the repeat decay lives in HopeState.

const TUNE_HOURS := 1.0
## Placeholder numbers, tune after playtest.
const NOISE_COMFORT := 2.0
const VOICE_COMFORT := 12.0
## Chance a tuning finds the voice; the rest split evenly static / loop.
const VOICE_CHANCE := 0.2
const VOICE_LORE_ID := "radio_voice"

const STATIC_MESSAGE := "You turn the dial slowly through the hiss. Nothing but static, all the way round."
const LOOP_MESSAGE := "One station still plays: the same thin bar of music, over and over, with no one behind it."
## Placeholder copy for Benjamin to rewrite: one repeating sentence.
const VOICE_MESSAGE := "Under the static, faint, a woman's voice: \"...if anyone can hear this, you are not the only one...\" Then the same words again."

func get_actions(_player: Player) -> Array:
	return []

func interact(player: Player) -> void:
	tune(player)

const TUNE_LABEL := "Tuning the radio"

func tune(player: Player) -> bool:
	var runner := player.action_runner
	if not runner.start(TUNE_LABEL, TUNE_HOURS * TimeManager.SECONDS_PER_HOUR,
			_on_tuned.bind(player), true):
		return false
	Audio.play_radio("tuning")
	if not runner.action_cancelled.is_connected(_on_tune_cancelled):
		runner.action_cancelled.connect(_on_tune_cancelled)
	return true

func _on_tune_cancelled(label: String) -> void:
	if label == TUNE_LABEL and Audio.radio_kind == "tuning":
		Audio.stop_radio()

func _on_tuned(player: Player) -> void:
	var hope := player.hope_state
	hope.note_activity("radio")
	var roll := Rng.roll("radio")
	if roll < VOICE_CHANCE:
		Notifier.send(VOICE_MESSAGE)
		Audio.play_radio("voice")
		hope.feel("radio_voice", VOICE_COMFORT, 0.5, 6.0)
		player.discoveries.record(VOICE_LORE_ID)
	elif roll < VOICE_CHANCE + (1.0 - VOICE_CHANCE) * 0.5:
		Notifier.send(STATIC_MESSAGE)
		Audio.play_radio("static")
		hope.feel("radio_noise", NOISE_COMFORT, 0.5, 3.0)
	else:
		Notifier.send(LOOP_MESSAGE)
		Audio.play_radio("music")
		hope.feel("radio_noise", NOISE_COMFORT, 0.5, 3.0)
