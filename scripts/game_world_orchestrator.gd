  1 | extends Node3D
  2 | ## «ДРОЖЬ» — world.gd: orchestreur de scène. Configure l'ordre d'initialisation
  3 | ## (InputSetup → TargetManager → monde → joueur → ennemis → systèmes 3D), lie
  4 | ## les signaux de combat à l'interface via GameManager. Le construction du monde est externe à
  5 | ## WorldBuilder (scripts/world/world_construction_builder.gd), le spawn d'acteurs — à ActorSpawner
  6 | ## (scripts/spawning/actor_spawner.gd).
  7 | 
  8 | const TOTAL_ENEMIES := 8
  9 | 
 10 | @onready var world_node: Node3D = $World
 11 | @onready var actors_node: Node3D = $Actors
 12 | @onready var ui: UIDirector = $UI
 13 | @onready var world_builder: WorldBuilder = $WorldBuilder
 14 | @onready var actor_spawner: ActorSpawner = $ActorSpawner
 15 | 
 16 | var player: AdvancedPlayerController
 17 | var enemies: Array[Enemy] = []
 18 | var game_over_flag := false
 19 | var _pending_restore: Dictionary = {}
 20 | var target_manager: TargetManager
 21 | var _toast_flags := { "dash": false }
 22 | 
 23 | # Autonome caméra (AdvancedCamera3D): niveau garde une référence directe pour
 24 | # Camera Juicing via public API apply_impulse_shake().
 25 | var camera_ref: AdvancedCamera3D
 26 | 
 27 | # Nouveaux systèmes 3D.
 27 | var audio_manager: Audio3DManager
 28 | var loot_manager: LootSystem
 29 | var minimap: MinimapRadar
 30 | var post_fx: PostProcessingFX
 31 | 
 32 | var _lamp_timer := 0.0
 33 | 
 34 | # Sid procédural de disposition: 0 — nouveau monde à chaque lancement, et sinon —
 35 | ## déterminé pour des tests de stabilité.
 36 | @export var world_seed: int = 0
 37 | 
 38 | # Mode debug — à désactiver avant la sortie.
 39 | @export var debug_mode: bool = true
 40 | var is_world_ready: bool = false
 41 | 
 42 | 
 43 | func _ready() -> void:
 44 | 	add_to_group("main")
 45 | 	InputSetup.ensure_actions()
 46 | 
 47 | 	# Restauration depuis sauvegarde (lancement via "Continuer"): sid du monde
 48 | 	# doit s'appliquer AVANT génération de la disposition.
 49 | 	var load_data: Dictionary = GameFlow.take_pending_load()
 50 | 	if not load_data.is_empty():
 51 | 		world_seed = int(load_data.get("world_seed", world_seed))
 52 | 		_pending_restore = load_data
 53 | 
 54 | 	# Gestionnaire de cibles de niveau (Découplage): seule source de vérité sur le progrès.
 55 | 	# TargetManager — autoload, ne créons pas de nouveau.
 56 | 	target_manager = TargetManager
 57 | 	target_manager.total_targets = TOTAL_ENEMIES
 58 | 
 59 | 	# Transmission des dépendances aux sous-systèmes: monde construit WorldBuilder, acteurs — ActorSpawner.
 60 | 	world_builder.initialize(self, world_node)
 61 | 	actor_spawner.initialize(actors_node, TOTAL_ENEMIES)
 62 | 	# Localisation procédurale: plan déterminé par sid (0 — monde aléatoire).
 63 | 	world_builder.generate_layout(_resolve_world_seed())
 64 | 
 65 | |RenderingServer.set_default_clear_color(Color(0.015, 0.02, 0.045))
 66 | 	_setup_environment()
 67 | 	_setup_lights()
 68 | 	_setup_gpu_particle_collisions()
 69 | 	_build_ground()
 70 | 	_build_village()
 71 | 	_build_terrain()
 72 | 	_spawn_player()
 73 | 	_spawn_enemies()
 74 | 	
 75 | 	# Systèmes 3D — APRÈS spawn du joueur (nécessite référence sur player).
 76 | 	_setup_3d_systems()
 77 | 
 78 | |ui.set_score(0, TOTAL_ENEMIES)
 79 | 	ui.reset_rhythm()
 80 | 	ui.set_hint("Зачисти деревню от роботов. WASD — ходить · ЛКМ — удар · Space/ПКМ — рывок")
 81 | 	_connect_signals()
 82 | 
 83 | 	# Diagnostic auto-test of death (ONLY via --auto-die-test flag):
 84 | 	# headless-launch brings game to GAME_OVER, so BugTracker can take full UI hierarchy dump.
 85 | 	if OS.is_debug_build() and OS.get_cmdline_user_args().has("--auto-die-test"):
 86 | 		BugTracker.step("[AI-DIAGNOSTICS]: auto-die-test armed (player will die in 1.2 s).")
 87 | 		get_tre
...