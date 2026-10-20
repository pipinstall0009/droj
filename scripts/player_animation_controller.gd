class_name PlayerAnimationController
extends Node3D
## ============================================================================
## E3: скелетная анимация ГГ через AnimationTree + AnimationNodeStateMachine.
##
## Три режима (по убыванию приоритета):
##   1. ANIMATION_TREE — программный StateMachine + BlendSpace1D для локомоции.
##   2. ANIMATION_PLAYER — fallback через AnimationPlayer.play().
##   3. BONES — процедурная анимация (старый код, сохранён как legacy).
##
## Ноль аллокаций в кадре: все ссылки и NodePath закешированы в setup().
## ============================================================================

enum Mode { ANIMATION_TREE, ANIMATION_PLAYER, BONES }

# ---------------------------------------------------------------------------
# Таблица алиасов клипов: logical -> варианты имён в glTF/AnimationPlayer.
# Расширяй здесь, если дампер покажет другие имена.
# ---------------------------------------------------------------------------
const CLIP_ALIASES: Dictionary = {
	"idle":     ["idle", "Idle", "IDLE", "Idle_Loop"],
	"walk":     ["walk", "Walk", "WALK", "Walk_Loop"],
	"run":      ["run", "Run", "RUN", "Run_Loop", "sprint", "Sprint"],
	"attack":   ["attack", "Attack", "attack_1", "Attack_1", "sword_attack", "Sword_Attack"],
	"dash":     ["dash", "Dash", "dash_fwd", "Dash_Forward", "Roll"],
	"jump":     ["jump", "Jump", "jump_start", "Jump_Start"],
	"fall":     ["fall", "Fall", "fall_loop", "Jump_Loop"],
	"land":     ["land", "Land", "landing", "Land_Light"],
	"stun":     ["stun", "Stun", "hit", "Hit", "Hit_Reaction"],
	"death":    ["death", "Death", "die", "Die", "Death_A"],
}

# ---------------------------------------------------------------------------
# Имена состояний StateMachine (StringName — без аллокаций).
# ---------------------------------------------------------------------------
const STATE_IDLE   : StringName = &"Idle"
const STATE_LOCO   : StringName = &"Locomotion"
const STATE_ATTACK : StringName = &"Attack"
const STATE_DASH   : StringName = &"Dash"
const STATE_JUMP   : StringName = &"Jump"
const STATE_FALL   : StringName = &"Fall"
const STATE_LAND   : StringName = &"Land"
const STATE_STUN   : StringName = &"Stun"
const STATE_DEAD   : StringName = &"Dead"

# ---------------------------------------------------------------------------
# Пороги классификации анимации (тюнинг). Реальные скорости движения — в
# player_movement_controller.gd: MOVE_SPEED = 6.5, DASH_SPEED = 14.0.
# ---------------------------------------------------------------------------
const WALK_THRESHOLD      : float = 0.5
const DASH_SPEED_HINT     : float = 10.0   # между MOVE_SPEED 6.5 и DASH_SPEED 14.0
const JUMP_Y_THRESHOLD    : float = 0.5
const FALL_Y_THRESHOLD    : float = -1.0

# ---------------------------------------------------------------------------
# BlendSpace1D: позиции walk/run/sprint по скорости (тюнинг блендинга,
# не привязаны к константам движения).
# ---------------------------------------------------------------------------
const BLEND_MIN_SPEED     : float = 0.0    # walk-клип в позиции 0
const BLEND_RUN_SPEED     : float = 5.0    # позиция бленда run
const BLEND_SPRINT_SPEED  : float = 8.0    # позиция бленда sprint из CONSPECT

# ---------------------------------------------------------------------------
# Кроссфейды.
# ---------------------------------------------------------------------------
const XFADE_LOCO     : float = 0.20
const XFADE_ATTACK   : float = 0.10
const XFADE_DASH     : float = 0.00
const XFADE_STUN     : float = 0.05
const XFADE_DEAD     : float = 0.20
const XFADE_JUMP     : float = 0.08
const XFADE_LAND     : float = 0.10
const XFADE_AIRBORNE : float = 0.15

# ---------------------------------------------------------------------------
# Runtime.
# ---------------------------------------------------------------------------
var _mode: Mode = Mode.BONES
var _mesh_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _anim_tree: AnimationTree
var _playback: AnimationNodeStateMachinePlayback

var _current_state: StringName = STATE_IDLE
var _clip: Dictionary = {}   # logical(String) -> StringName (actual clip)

# Путь к blend-параметру закеширован (NodePath — value-type, не аллоцирует).
var _blend_param_path: NodePath = ^"parameters/Locomotion/blend_position"

# ---------------------------------------------------------------------------
# PUBLIC API
# ---------------------------------------------------------------------------

## Инициализация: ищет AnimationPlayer/Skeleton3D, строит AnimationTree.
## Вызывается один раз из AdvancedPlayerController._ready() или _build_body().
func setup(mesh_root: Node) -> void:
	_mesh_root = mesh_root as Node3D
	if _mesh_root == null:
		push_error("[PlayerAnimationController] setup(): mesh_root must be Node3D")
		_mode = Mode.BONES
		return

	_skeleton = _find_first_of_class(_mesh_root, &"Skeleton3D") as Skeleton3D
	_anim_player = _find_first_of_class(_mesh_root, &"AnimationPlayer") as AnimationPlayer

	if _anim_player == null:
		push_warning("[PlayerAnimationController] AnimationPlayer not found — BONES fallback")
		_mode = Mode.BONES
		return

	_resolve_clips()
	if _clip.is_empty():
		push_warning("[PlayerAnimationController] No known clips matched — BONES fallback. Имена костей: docs/player-rig-requirements.md.")
		_mode = Mode.BONES
		return

	_build_animation_tree()

	if _anim_tree != null and _playback != null:
		_mode = Mode.ANIMATION_TREE
		_playback.start(STATE_IDLE)
		_current_state = STATE_IDLE
	else:
		_mode = Mode.ANIMATION_PLAYER
		_play_fallback(STATE_IDLE, 0.0)
		_current_state = STATE_IDLE

	BugTracker.step(
		"[PlayerAnimationController] mode=%d clips=%d"
		% [_mode, _clip.size()]
	)


## Вызывается каждый _physics_process.
## velocity — текущая скорость игрока, attacking — флаг атаки, aim_yaw — поворот камеры (резерв).
func update_animation(velocity: Vector3, attacking: bool, aim_yaw: float) -> void:
	if _mode == Mode.BONES:
		return

	var speed := velocity.length()
	var want := _classify(speed, velocity.y, attacking)

	if want != _current_state:
		_request_state(want)

	if _mode == Mode.ANIMATION_TREE:
		# Blending по скорости: walk(0) ↔ run(5) ↔ sprint(8).
		_anim_tree.set(StringName(_blend_param_path), clampf(speed, BLEND_MIN_SPEED, BLEND_SPRINT_SPEED))

	# aim_yaw зарезервирован под additive-слой верхней части тела (следующая итерация,
	# нужны имена костей из bone_dumper).


func get_mode() -> Mode:
	return _mode


# ---------------------------------------------------------------------------
# CLASSIFY / TRANSITION
# ---------------------------------------------------------------------------

## Классификация состояния по скорости, вертикальной составляющей и атаке.
func _classify(speed: float, vy: float, attacking: bool) -> StringName:
	if attacking:
		return STATE_ATTACK
	if vy < FALL_Y_THRESHOLD:
		return STATE_FALL
	if vy > JUMP_Y_THRESHOLD:
		return STATE_JUMP
	if speed >= DASH_SPEED_HINT:
		return STATE_DASH
	if speed < WALK_THRESHOLD:
		return STATE_IDLE
	return STATE_LOCO


## Запрос перехода в новое состояние.
func _request_state(state: StringName) -> void:
	if _mode == Mode.ANIMATION_TREE:
		_playback.travel(state)
	elif _mode == Mode.ANIMATION_PLAYER:
		_play_fallback(state, XFADE_LOCO)
	_current_state = state


## Fallback: AnimationPlayer.play() с кроссфейдом.
func _play_fallback(state: StringName, xfade: float) -> void:
	var clip: StringName = _state_to_clip(state)
	if clip == &"" or _anim_player == null:
		return
	if _anim_player.current_animation == clip:
		return
	_anim_player.play(clip, xfade)


## Map logical state -> actual clip name.
func _state_to_clip(state: StringName) -> StringName:
	match state:
		STATE_IDLE:   return _clip.get("idle",   &"")
		STATE_LOCO:   return _clip.get("run",    _clip.get("walk", &""))
		STATE_ATTACK: return _clip.get("attack", &"")
		STATE_DASH:   return _clip.get("dash",   &"")
		STATE_JUMP:   return _clip.get("jump",   &"")
		STATE_FALL:   return _clip.get("fall",   &"")
		STATE_LAND:   return _clip.get("land",   &"")
		STATE_STUN:   return _clip.get("stun",   &"")
		STATE_DEAD:   return _clip.get("death",  &"")
	return &""


# ---------------------------------------------------------------------------
# CLIP RESOLUTION
# ---------------------------------------------------------------------------

## Сопоставление логических клипов с реальными именами из AnimationPlayer.
func _resolve_clips() -> void:
	_clip.clear()
	var lookup: Dictionary = {}   # String -> StringName
	for c in _anim_player.get_animation_list():
		lookup[String(c)] = c
	for logical in CLIP_ALIASES.keys():
		var aliases: Array = CLIP_ALIASES[logical]
		for alias in aliases:
			if lookup.has(alias):
				_clip[logical] = lookup[alias]
				break


# ---------------------------------------------------------------------------
# TREE BUILD — AnimationNodeStateMachine
# ---------------------------------------------------------------------------

func _build_animation_tree() -> void:
	_anim_tree = AnimationTree.new()
	_anim_tree.name = "PlayerAnimationTree"
	add_child(_anim_tree)
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)
	_anim_tree.active = true

	var sm := AnimationNodeStateMachine.new()
	_anim_tree.tree_root = sm

	# --- states ---
	sm.add_node(STATE_IDLE,   _make_anim(_clip.get("idle",   &"")))
	sm.add_node(STATE_LOCO,   _make_locomotion_blend())
	sm.add_node(STATE_ATTACK, _make_anim(_clip.get("attack", &"")))
	sm.add_node(STATE_DASH,   _make_anim(_clip.get("dash",   &"")))
	sm.add_node(STATE_JUMP,   _make_anim(_clip.get("jump",   &"")))
	sm.add_node(STATE_FALL,   _make_anim(_clip.get("fall",   &"")))
	sm.add_node(STATE_LAND,   _make_anim(_clip.get("land",   &"")))
	sm.add_node(STATE_STUN,   _make_anim(_clip.get("stun",   &"")))
	sm.add_node(STATE_DEAD,   _make_anim(_clip.get("death",  &"")))

	# --- transitions: locomotion <-> idle ---
	_link(sm, STATE_IDLE, STATE_LOCO, XFADE_LOCO)
	_link(sm, STATE_LOCO, STATE_IDLE, XFADE_LOCO)

	# --- attack ---
	_link(sm, STATE_IDLE, STATE_ATTACK, XFADE_ATTACK)
	_link(sm, STATE_LOCO, STATE_ATTACK, XFADE_ATTACK)
	_link(sm, STATE_ATTACK, STATE_IDLE, XFADE_ATTACK)
	_link(sm, STATE_ATTACK, STATE_LOCO, XFADE_ATTACK)

	# --- dash: мгновенный переход (не «догонять» клип) ---
	_link(sm, STATE_IDLE,   STATE_DASH, XFADE_DASH, true)
	_link(sm, STATE_LOCO,   STATE_DASH, XFADE_DASH, true)
	_link(sm, STATE_ATTACK, STATE_DASH, XFADE_DASH, true)
	_link(sm, STATE_DASH,   STATE_IDLE, XFADE_LAND)
	_link(sm, STATE_DASH,   STATE_LOCO, XFADE_LAND)

	# --- jump/fall/land ---
	_link(sm, STATE_IDLE, STATE_JUMP, XFADE_JUMP)
	_link(sm, STATE_LOCO, STATE_JUMP, XFADE_JUMP)
	_link(sm, STATE_JUMP, STATE_FALL, XFADE_AIRBORNE)
	_link(sm, STATE_FALL, STATE_LAND, XFADE_LAND)
	_link(sm, STATE_LAND, STATE_IDLE, XFADE_LAND)
	_link(sm, STATE_LAND, STATE_LOCO, XFADE_LAND)

	# --- reactions: любой активный стейт -> Stun / Dead ---
	for s in [STATE_IDLE, STATE_LOCO, STATE_ATTACK, STATE_DASH, STATE_JUMP, STATE_FALL, STATE_LAND]:
		_link(sm, s, STATE_STUN, XFADE_STUN)
		_link(sm, s, STATE_DEAD, XFADE_DEAD)
	_link(sm, STATE_STUN, STATE_IDLE, XFADE_STUN)

	_playback = _anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback


func _make_anim(clip_name: StringName) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = clip_name
	return n


func _make_locomotion_blend() -> AnimationNodeBlendSpace1D:
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = BLEND_MIN_SPEED
	bs.max_space = BLEND_SPRINT_SPEED
	bs.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED

	var walk_clip: StringName   = _clip.get("walk", _clip.get("idle", &""))
	var run_clip: StringName    = _clip.get("run",  walk_clip)
	# Если sprint-клипа нет — переиспользуем run в крайней точке.
	var sprint_clip: StringName = _clip.get("run", run_clip)

	var n_walk := AnimationNodeAnimation.new();   n_walk.animation   = walk_clip
	var n_run := AnimationNodeAnimation.new();    n_run.animation    = run_clip
	var n_sprint := AnimationNodeAnimation.new(); n_sprint.animation = sprint_clip

	bs.add_blend_point(n_walk,   BLEND_MIN_SPEED)
	bs.add_blend_point(n_run,    BLEND_RUN_SPEED)
	bs.add_blend_point(n_sprint, BLEND_SPRINT_SPEED)
	return bs


## Создание перехода между состояниями StateMachine.
func _link(
	sm: AnimationNodeStateMachine,
	from: StringName,
	to: StringName,
	xfade: float,
	immediate: bool = false
) -> void:
	var t := AnimationNodeStateMachineTransition.new()
	t.xfade_time = xfade
	t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	if immediate:
		t.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	sm.add_transition(from, to, t)


# ---------------------------------------------------------------------------
# UTIL
# ---------------------------------------------------------------------------

## Поиск первого узла указанного класса в поддереве.
func _find_first_of_class(root: Node, type_name: StringName) -> Node:
	if root.is_class(type_name):
		return root
	for c in root.get_children():
		var r := _find_first_of_class(c, type_name)
		if r != null:
			return r
	return null
