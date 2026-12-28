extends Node2D
## Main scene: owns the rules, feeds them input once per physics tick and passes
## what happened to the views and sound.

const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")
const InputAdapter = preload("res://src/input/input_adapter.gd")
const ArenaView = preload("res://src/view/arena_view.gd")
const BossView = preload("res://src/view/boss_view.gd")
const PlayerView = preload("res://src/view/player_view.gd")
const FxView = preload("res://src/view/fx_view.gd")
const HudView = preload("res://src/view/hud_view.gd")
const Sfx = preload("res://src/audio/sfx.gd")
const Stage = preload("res://src/core/stage.gd")
const FixedPolicy = preload("res://src/core/fixed_policy.gd")
const History = preload("res://src/save/history.gd")
const ProfileStore = preload("res://src/save/profile_store.gd")
const Settings = preload("res://src/save/settings.gd")
const SettingsView = preload("res://src/view/settings_view.gd")
const Bindings = preload("res://src/input/bindings.gd")
const Navigation = preload("res://src/input/navigation.gd")
const AdaptivePolicy = preload("res://src/core/adaptive_policy.gd")

## Tests change this before adding the scene, so they never touch real saves.
var save_folder: String = "user://profiles"

@onready var world: Node2D = $World
@onready var arena: ArenaView = $World/Arena
@onready var boss: BossView = $World/Boss
@onready var player: PlayerView = $World/Player
@onready var fx: FxView = $World/Fx
@onready var hud: HudView = $Hud
@onready var sfx: Sfx = $Sfx

var state := CombatState.new()
var input_adapter := InputAdapter.new()
var history: History
var settings: Settings
var settings_view := SettingsView.new()
var navigation := Navigation.new()
var paused: bool = false
var reduced_motion: bool = false

## Wall-clock ticks the picture holds on a heavy blow. The rules simply do not
## advance, so no timing inside the fight changes, and keys pressed meanwhile
## are applied on the next tick.
var _hit_stop: int = 0

var _time: int = 0


func _ready() -> void:
	arena.state = state
	boss.state = state
	player.state = state
	fx.state = state
	fx.player = player
	hud.state = state
	history = History.new(ProfileStore.new(save_folder))
	hud.history = history
	settings = Settings.new(save_folder.path_join("settings.json"))
	settings.load_file()
	hud.settings = settings
	settings_view.name = "Settings"
	settings_view.settings = settings
	settings_view.visible = false
	settings_view.changed.connect(_on_settings_changed)
	add_child(settings_view)
	_apply_settings()
	go_to_title()


func is_fighting() -> bool:
	return hud.screen == HudView.Screen.FIGHT


## Every fight starts fresh, with its attack chooser fixed before the first cue.
func start_fight() -> void:
	state.practice = false
	_begin(history.make_policy())


## Practice against one attack at a time. Lanes are drawn at even odds, nothing
## is learned and nothing is recorded.
func start_training() -> void:
	state.practice = true
	_begin(AdaptivePolicy.new(Vector2.ZERO, history.seeds.randi()))


func _begin(policy: FixedPolicy) -> void:
	state.policy = policy
	state.config.warning_scale = settings.warning_scale()
	state.set_stage(history.battle)
	state.restart()
	input_adapter.clear()
	hud.screen = HudView.Screen.FIGHT
	history.dismiss_notice()
	_reset_presentation()
	sfx.intensity = state.stage.number
	sfx.play(&"ui_confirm")


## Leaving an unfinished fight cancels it: nothing is recorded.
func go_to_title() -> void:
	state.practice = false
	state.set_stage(history.battle)
	state.restart()
	hud.screen = HudView.Screen.TITLE
	_reset_presentation()
	sfx.intensity = 1


func set_paused(value: bool) -> void:
	paused = value
	hud.paused = value
	input_adapter.clear()
	sfx.set_paused(value)
	hud.queue_redraw()


func _reset_presentation() -> void:
	set_paused(false)
	sfx.stop_all()
	_hit_stop = 0
	arena.reset()
	boss.reset()
	player.reset()
	fx.reset()
	hud.reset()
	world.position = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		_stick_input(event as InputEventJoypadMotion)
		return
	if event.is_pressed() and (event is InputEventKey or event is InputEventJoypadButton):
		_show_prompts_for(event is InputEventJoypadButton)
	if settings_view.visible:
		settings_view.handle(event)
		return

	# Any other press withdraws a pending "erase history".
	if event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and not event.is_action_pressed(&"erase_history"):
		hud.erase_armed_ticks = 0

	if event.is_action_pressed(&"toggle_sound"):
		settings.muted = not settings.muted
		_on_settings_changed()
	elif event.is_action_pressed(&"toggle_music"):
		settings.music_on = not settings.music_on
		_on_settings_changed()
	elif event.is_action_pressed(&"toggle_motion"):
		settings.reduced_motion = not settings.reduced_motion
		_on_settings_changed()
	elif event.is_action_pressed(&"settings") and (not is_fighting() or paused or state.is_over()):
		settings_view.open(is_fighting() and not state.is_over())
	elif event.is_action_pressed(&"quit") and (not is_fighting() or paused or state.is_over()):
		get_tree().quit()
	elif not is_fighting():
		_title_input(event)
	elif event.is_action_pressed(&"to_title") and (paused or state.is_over()):
		go_to_title()
	elif event.is_action_pressed(&"pause") and not state.is_over():
		set_paused(not paused)
	elif event.is_action_pressed(&"restart") and (paused or state.is_over()):
		if state.practice:
			start_training()
		else:
			start_fight()
	elif event.is_action_pressed(&"confirm") and hud.results_visible() and not paused:
		if state.outcome == CombatState.Outcome.VICTORY and state.stage.number < history.unlocked:
			history.select_battle(state.stage.number + 1)
			start_fight()
	elif not paused and not state.is_over():
		if state.practice and _pick_practice_attack(event):
			return
		input_adapter.handle(event)


## The stick is read as single steps, so holding it moves one lane.
func _stick_input(event: InputEventJoypadMotion) -> void:
	var step: Vector2i = navigation.stick(event)
	if step == Vector2i.ZERO:
		return
	_show_prompts_for(true)
	if settings_view.visible:
		settings_view.navigate(step)
	elif step.x != 0:
		var action := InputEventAction.new()
		action.action = &"move_left" if step.x < 0 else &"move_right"
		action.pressed = true
		_unhandled_input(action)


## Prompts name the keys or the pad buttons, whichever was used last. The pause
## screen is not redrawn by the clock, so ask for it here.
func _show_prompts_for(gamepad: bool) -> void:
	if hud.gamepad != gamepad:
		hud.gamepad = gamepad
		hud.queue_redraw()


## In training, 1 to 4 (or LB and RB) pick the attack that comes next.
func _pick_practice_attack(event: InputEvent) -> bool:
	var count: int = Stage.Kind.size()
	var kind: int = -1
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var code: Key = (event as InputEventKey).physical_keycode
		if code >= KEY_1 and code < KEY_1 + count:
			kind = code - KEY_1
		elif code >= KEY_KP_1 and code < KEY_KP_1 + count:
			kind = code - KEY_KP_1
	elif event is InputEventJoypadButton and event.is_pressed():
		var button: JoyButton = (event as InputEventJoypadButton).button_index
		if button == JOY_BUTTON_LEFT_SHOULDER:
			kind = posmod(state.practice_kind - 1, count)
		elif button == JOY_BUTTON_RIGHT_SHOULDER:
			kind = posmod(state.practice_kind + 1, count)
	if kind < 0:
		return false
	state.practice_kind = kind as Stage.Kind
	sfx.play(&"ui_move")
	return true


func _title_input(event: InputEvent) -> void:
	var direction: int = Navigation.step(event).x
	if event.is_action_pressed(&"move_left"):
		direction = -1
	elif event.is_action_pressed(&"move_right"):
		direction = 1

	if event.is_action_pressed(&"training"):
		start_training()
	elif event.is_action_pressed(&"confirm"):
		start_fight()
	elif event.is_action_pressed(&"slot_1"):
		history.select_slot(1)
	elif event.is_action_pressed(&"slot_2"):
		history.select_slot(2)
	elif event.is_action_pressed(&"slot_3"):
		history.select_slot(3)
	elif event.is_action_pressed(&"cycle_mode"):
		history.cycle_mode()
	elif event.is_action_pressed(&"erase_history"):
		if hud.erase_armed_ticks > 0:
			history.erase()
			hud.erase_armed_ticks = 0
		else:
			hud.erase_armed_ticks = HudView.ERASE_CONFIRM_TICKS
	elif event.is_action_pressed(&"fire"):
		start_fight()
	elif direction != 0:
		history.select_battle(history.battle + direction)
		sfx.play(&"ui_move")
		go_to_title()
	hud.queue_redraw()


func _on_settings_changed() -> void:
	_apply_settings()
	settings.save_file()
	settings_view.queue_redraw()


func _apply_settings() -> void:
	Bindings.apply(settings)
	var master: float = float(settings.master) / Settings.VOLUME_STEPS
	sfx.set_mix(master * settings.music / Settings.VOLUME_STEPS,
		master * settings.effects / Settings.VOLUME_STEPS)
	sfx.muted = settings.muted
	sfx.music_on = settings.music_on
	if sfx.muted:
		sfx.stop_all()
	_set_reduced_motion(settings.reduced_motion)
	input_adapter.clear()


func _set_reduced_motion(value: bool) -> void:
	reduced_motion = value
	arena.reduced_motion = value
	boss.reduced_motion = value
	player.reduced_motion = value
	fx.reduced_motion = value
	hud.reduced_motion = value
	if value:
		fx.shake = 0.0
		world.position = Vector2.ZERO
	hud.queue_redraw()


## Losing window focus pauses, so alt-tabbing never costs health.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		if is_fighting() and not paused and not state.is_over():
			set_paused(true)


func _physics_process(_delta: float) -> void:
	if paused:
		return
	_time += 1
	if _hit_stop > 0:
		_hit_stop -= 1
		world.position = Vector2.ZERO if reduced_motion else Vector2(sin(_hit_stop * 2.6), cos(_hit_stop * 3.4)) * 6.0
		return
	if is_fighting():
		var events: Array[CombatEvent] = state.step(
			input_adapter.take_steps(), input_adapter.take_fire(), input_adapter.take_lance())
		for event: CombatEvent in events:
			boss.on_event(event)
			player.on_event(event)
			fx.on_event(event)
			_play_event_sound(event)
			_hold_for(event)
			if event.kind == CombatEvent.Kind.FIGHT_ENDED and not state.practice:
				history.record_fight(state)

	arena.advance()
	boss.advance()
	player.advance()
	fx.advance()
	hud.advance()

	world.position = Vector2.ZERO
	if fx.shake > 0.0:
		world.position = Vector2(sin(_time * 2.3), cos(_time * 3.1)) * fx.shake


func _hold_for(event: CombatEvent) -> void:
	if reduced_motion:
		return
	match event.kind:
		CombatEvent.Kind.STRIKE:
			if event.hit:
				_hit_stop = maxi(_hit_stop, 7)
		CombatEvent.Kind.SHOT_HIT:
			if event.lance:
				_hit_stop = maxi(_hit_stop, 5)
		CombatEvent.Kind.SHELL_BROKEN:
			_hit_stop = maxi(_hit_stop, 12)
		CombatEvent.Kind.FIGHT_ENDED:
			_hit_stop = maxi(_hit_stop, 20)


func _play_event_sound(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.PHASE_STARTED:
			_play_phase_sound(event.phase)
		CombatEvent.Kind.WARNING:
			sfx.play(_lane_warning(event.lane))
		CombatEvent.Kind.MOVED:
			sfx.play(&"dodge")
		CombatEvent.Kind.STRIKE:
			sfx.play(&"hurt" if event.hit else &"strike")
		CombatEvent.Kind.SHOT_HIT:
			sfx.stop(&"charge")
			sfx.play(&"lance" if event.lance else &"shot")
			sfx.play(&"core_hit")
		CombatEvent.Kind.SHOT_SHIELDED:
			sfx.stop(&"charge")
			sfx.play(&"lance" if event.lance else &"shot")
			sfx.play(&"shield")
		CombatEvent.Kind.CHARGE_STARTED:
			sfx.play(&"charge")
		CombatEvent.Kind.CHARGE_CANCELLED:
			sfx.stop(&"charge")
			sfx.play(&"charge_cancel")
		CombatEvent.Kind.NERVE:
			sfx.play(&"nerve")
		CombatEvent.Kind.BAITED:
			sfx.play(&"baited")
		CombatEvent.Kind.SHELL_CLOSED:
			sfx.play(&"shell_close")
		CombatEvent.Kind.SHELL_BROKEN:
			sfx.play(&"shell_break")
		CombatEvent.Kind.FIGHT_ENDED:
			sfx.stop(&"charge")
			sfx.play(&"victory" if event.hit else &"defeat")


## Left and right cues are panned, so a sweep can be told by ear.
func _lane_warning(lane: int) -> StringName:
	var sounds: Array[StringName] = [&"warn_left", &"warn_pulse", &"warn_right"]
	return sounds[lane + 1]


func _play_phase_sound(phase: int) -> void:
	match phase:
		CombatState.Phase.OPENING:
			sfx.play(&"warn_opening")
		CombatState.Phase.FOLLOW_UP:
			var record: CombatState.ExchangeRecord = state.current_record()
			match record.kind:
				Stage.Kind.DELAYED:
					sfx.play(&"warn_delay")
				Stage.Kind.TWIN:
					sfx.play(&"warn_twin")
				_:
					sfx.play(_lane_warning(record.follow_up_lane))
		CombatState.Phase.VENT:
			sfx.play(&"vent")
