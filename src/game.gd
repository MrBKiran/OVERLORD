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
const History = preload("res://src/save/history.gd")
const ProfileStore = preload("res://src/save/profile_store.gd")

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
var paused: bool = false
var reduced_motion: bool = false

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
	hud.reset()


func is_fighting() -> bool:
	return hud.screen == HudView.Screen.FIGHT


## Every fight starts fresh, with its attack chooser fixed before the first cue.
func start_fight() -> void:
	state.policy = history.make_policy()
	state.restart()
	input_adapter.clear()
	hud.screen = HudView.Screen.FIGHT
	history.dismiss_notice()
	_reset_presentation()
	_play_phase_sound(state.phase)


## Leaving an unfinished fight cancels it: nothing is recorded.
func go_to_title() -> void:
	state.restart()
	hud.screen = HudView.Screen.TITLE
	_reset_presentation()


func set_paused(value: bool) -> void:
	paused = value
	hud.paused = value
	input_adapter.clear()
	sfx.set_paused(value)
	hud.queue_redraw()


func _reset_presentation() -> void:
	set_paused(false)
	sfx.stop_all()
	arena.reset()
	boss.reset()
	player.reset()
	fx.reset()
	hud.reset()
	world.position = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	# Any other key withdraws a pending "erase history".
	if event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and not event.is_action_pressed(&"erase_history"):
		hud.erase_armed_ticks = 0

	if event.is_action_pressed(&"toggle_sound"):
		sfx.muted = not sfx.muted
		hud.muted = sfx.muted
		if sfx.muted:
			sfx.stop_all()
		hud.queue_redraw()
	elif event.is_action_pressed(&"toggle_motion"):
		_set_reduced_motion(not reduced_motion)
	elif event.is_action_pressed(&"quit") and (not is_fighting() or paused or state.is_over()):
		get_tree().quit()
	elif not is_fighting():
		_title_input(event)
	elif event.is_action_pressed(&"to_title") and (paused or state.is_over()):
		go_to_title()
	elif event.is_action_pressed(&"pause") and not state.is_over():
		set_paused(not paused)
	elif event.is_action_pressed(&"restart") and (paused or state.is_over()):
		start_fight()
	elif not paused and not state.is_over():
		input_adapter.handle(event)


func _title_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"confirm") or event.is_action_pressed(&"fire"):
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
	hud.queue_redraw()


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
	if is_fighting():
		for event: CombatEvent in state.step(input_adapter.take_steps(), input_adapter.take_fire()):
			boss.on_event(event)
			player.on_event(event)
			fx.on_event(event)
			_play_event_sound(event)
			if event.kind == CombatEvent.Kind.FIGHT_ENDED:
				history.record_fight(state)

	arena.advance()
	boss.advance()
	player.advance()
	fx.advance()
	hud.advance()

	world.position = Vector2.ZERO
	if fx.shake > 0.0:
		world.position = Vector2(sin(_time * 2.3), cos(_time * 3.1)) * fx.shake


func _play_event_sound(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.PHASE_STARTED:
			_play_phase_sound(event.phase)
		CombatEvent.Kind.MOVED:
			sfx.play(&"dodge")
		CombatEvent.Kind.STRIKE:
			sfx.play(&"hurt" if event.hit else &"strike")
		CombatEvent.Kind.SHOT_HIT:
			sfx.play(&"shot")
			sfx.play(&"core_hit")
		CombatEvent.Kind.SHOT_SHIELDED:
			sfx.play(&"shot")
			sfx.play(&"shield")
		CombatEvent.Kind.FIGHT_ENDED:
			sfx.play(&"victory" if event.hit else &"defeat")


func _play_phase_sound(phase: int) -> void:
	match phase:
		CombatState.Phase.OPENING:
			sfx.play(&"warn_opening")
		CombatState.Phase.FOLLOW_UP:
			var sounds: Array[StringName] = [&"warn_left", &"warn_pulse", &"warn_right"]
			sfx.play(sounds[state.current_record().follow_up_lane + 1])
		CombatState.Phase.VENT:
			sfx.play(&"vent")
