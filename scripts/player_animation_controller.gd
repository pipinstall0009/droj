## ============================================================================
## PLAYER ANIMATION CONTROLLER — FSM-Driven Animation System
## CLASS: PlayerAnimationController (Child of AdvancedPlayerController)
## ENGINE VERSION: Godot 4.x (AnimationPlayer + AnimationTree)
## ============================================================================
## Управляет анимациями бокс-модели игрока через AnimationTree.
## Состояния: idle, walk, run, attack_1, attack_2, attack_3, dash, stun, dead
## BlendTree 2D для movement (idle/walk/run).

enum State { IDLE, WALK, ATTACK_1, ATTACK_2, ATTACK_3, DASH, STUN, DEAD }

var _player: AdvancedPlayerController
var _animation_tree: AnimationTree
var _animation_player: AnimationPlayer
var _state_machine: AnimationNodeStateMachinePlayback
var _current_anim_state: State = State.IDLE

# --- Таймеры для смены анимаций.
var _attack_timer := 0.0
var _dash_timer := 0.0


func _init(player: AdvancedPlayerController) -> void:
	_player = player


func _ready() -> void:
	_setup_animation_tree()
	_player.rhythm_event.connect(_on_rhythm_event)
	_player.dash_started.connect(_on_dash_started)
	BugTracker.step("PlayerAnimationController ready. States: idle/walk/attack/dash/stun/dead.")


func _setup_animation_tree() -> void:
	# Создаём AnimationPlayer.
	_animation_player = AnimationPlayer.new()
	_animation_player.name = "PlayerAnimations"
	_animation_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_player.add_child(_animation_player)
	
	# Создаём анимации для бокс-модели.
	_create_animation("idle", _make_idle_animation())
	_create_animation("walk", _make_walk_animation())
	_create_animation("attack_1", _make_attack_animation(1))
	_create_animation("attack_2", _make_attack_animation(2))
	_create_animation("attack_3", _make_attack_animation(3))
	_create_animation("dash", _make_dash_animation())
	_create_animation("stun", _make_stun_animation())
	_create_animation("dead", _make_dead_animation())
	
	# Создаём AnimationTree с BlendTree.
	_animation_tree = AnimationTree.new()
	_animation_tree.process_mode = AnimationTree.PROCESS_MODE_ALWAYS
	_player.set("parameters/parameters_root", _animation_tree)
	
	var tree_data := AnimationTreeData.new()
	tree_data.add_node("idle", AnimationNodeOneShot.new())
	tree_data.add_node("walk", AnimationNodeOneShot.new())
	tree_data.add_node("attack_1", AnimationNodeOneShot.new())
	tree_data.add_node("attack_2", AnimationNodeOneShot.new())
	tree_data.add_node("attack_3", AnimationNodeOneShot.new())
	tree_data.add_node("dash", AnimationNodeOneShot.new())
	tree_data.add_node("stun", AnimationNodeOneShot.new())
	tree_data.add_node("dead", AnimationNodeOneShot.new())
	
	# Состояние машины.
	var state_machine := AnimationNodeStateMachine.new()
	state_machine.add_node("idle", "idle")
	state_machine.add_node("walk", "walk")
	state_machine.add_node("attack_1", "attack_1")
	state_machine.add_node("attack_2", "attack_2")
	state_machine.add_node("attack_3", "attack_3")
	state_machine.add_node("dash", "dash")
	state_machine.add_node("stun", "stun")
	state_machine.add_node("dead", "dead")
	
	state_machine.add_transition("idle", "walk")
	state_machine.add_transition("walk", "idle")
	state_machine.add_transition("idle", "attack_1")
	state_machine.add_transition("idle", "attack_2")
	state_machine.add_transition("idle", "attack_3")
	state_machine.add_transition("idle", "dash")
	state_machine.add_transition("idle", "stun")
	state_machine.add_transition("idle", "dead")
	state_machine.add_transition("walk", "attack_1")
	state_machine.add_transition("walk", "attack_2")
	state_machine.add_transition("walk", "attack_3")
	state_machine.add_transition("walk", "dash")
	state_machine.add_transition("walk", "stun")
	state_machine.add_transition("walk", "dead")
	state_machine.add_transition("attack_1", "idle")
	state_machine.add_transition("attack_2", "idle")
	state_machine.add_transition("attack_3", "idle")
	state_machine.add_transition("dash", "idle")
	state_machine.add_transition("stun", "idle")
	
	tree_data.add_node("state_machine", state_machine)
	tree_data.add_root_node("state_machine")
	_animation_tree.tree_data = tree_data
	_animation_tree.active = true
	
	_state_machine = AnimationNodeStateMachinePlayback.new()
	_animation_tree.set("parameters/state_machine/playback", _state_machine)
	
	# Начальное состояние.
	_state_machine.travel("idle")


func _create_animation(name: String, anim: Animation) -> void:
	_animation_player.add_animation(name, anim)


func _make_idle_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 1.5
	# Лёгкое покачивание torso (y=1.05).
	# Для бокс-модели используем track для rotation.y.
	var torso_path := "%s/_mesh_root/torso:rotation:y" % _player.get_path()
	anim.track_insert_key(0, 0.0, 0.0)
	anim.track_insert_key(0, 0.75, 0.02)
	anim.track_insert_key(0, 1.5, 0.0)
	return anim


func _make_walk_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 0.5
	# Покачивание torso при ходьбе.
	var torso_path := "%s/_mesh_root/torso:rotation:y" % _player.get_path()
	anim.track_insert_key(0, 0.0, 0.0)
	anim.track_insert_key(0, 0.25, 0.05)
	anim.track_insert_key(0, 0.5, 0.0)
	return anim


func _make_attack_animation(step: int) -> Animation:
	var anim := Animation.new()
	anim.length = 0.3  # duration зависит от combo_step.
	# Вращение меча (y=1.25).
	var sword_path := "%s/_mesh_root/sword:rotation:z" % _player.get_path()
	
	match step:
		1:
			# Быстрый удар.
			anim.track_insert_key(0, 0.0, 0.55)
			anim.track_insert_key(0, 0.15, -1.15)
			anim.track_insert_key(0, 0.3, 0.55)
		2:
			# Средний удар.
			anim.track_insert_key(0, 0.0, 0.55)
			anim.track_insert_key(0, 0.2, -1.35)
			anim.track_insert_key(0, 0.3, 0.55)
		3:
			# Мощный удар.
			anim.track_insert_key(0, 0.0, 0.55)
			anim.track_insert_key(0, 0.25, -1.55)
			anim.track_insert_key(0, 0.3, 0.55)
	
	return anim


func _make_dash_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 0.22
	# Наклон вперёд.
	var torso_path := "%s/_mesh_root/torso:rotation:x" % _player.get_path()
	anim.track_insert_key(0, 0.0, 0.0)
	anim.track_insert_key(0, 0.11, 0.3)
	anim.track_insert_key(0, 0.22, 0.0)
	return anim


func _make_stun_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 0.18
	# Тряска.
	var torso_path := "%s/_mesh_root/torso:rotation:y" % _player.get_path()
	anim.track_insert_key(0, 0.0, 0.0)
	anim.track_insert_key(0, 0.09, 0.15)
	anim.track_insert_key(0, 0.18, -0.15)
	return anim


func _make_dead_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 0.5
	# Падение.
	var torso_path := "%s/_mesh_root/rotation:x" % _player.get_path()
	anim.track_insert_key(0, 0.0, 0.0)
	anim.track_insert_key(0, 0.5, PI / 2.0)
	return anim


# ------------------------------------------------------------------ EVENTS

func _on_rhythm_event(state: String, combo_step: int) -> void:
	match state:
		"windup":
			var anim_name := "attack_%d" % combo_step
			if _animation_player.has_animation(anim_name):
				_state_machine.travel(anim_name)
				_attack_timer = 0.3
		"attack":
			pass  # Анимация уже запущена.
		"idle":
			if _attack_timer <= 0.0:
				_state_machine.travel("idle")


func _on_dash_started(_direction: Vector3) -> void:
	_state_machine.travel("dash")
	_dash_timer = 0.22


func _physics_process(delta: float) -> void:
	_attack_timer -= delta
	_dash_timer -= delta
	
	if _dash_timer <= 0.0 and _current_anim_state != State.DASH:
		# Вернуться к idle/walk.
		if _player.velocity.length() > 0.5:
			_state_machine.travel("walk")
			_current_anim_state = State.WALK
		else:
			_state_machine.travel("idle")
			_current_anim_state = State.IDLE
