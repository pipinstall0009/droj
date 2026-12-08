extends Node3D

## GameplaySystems - композитный узел инициализации систем игры

# Central composition node that wires all game systems.
# Can be added to any scene to enable full gameplay functionality.

@onready var event_bus: EventBus = $/root/EventBus
@onready var target_manager: TargetManager = $/root/TargetManager
@onready var loot_system: LootSystem = $LootSystem
@onready var audio_3d_manager: Audio3DManager = $Audio3DManager
@onready var post_fx: PostProcessingFX = $PostProcessingFX
@onready var minimap_radar: MinimapRadar = $MinimapRadar
@onready var camera_ref: AdvancedCamera3D = $AdvancedCamera3D

func _ready():
    print("GameplaySystems initialized")
    
    # Subscribe to enemy death events
    event_bus.target_completed.connect(_on_target_completed)
    event_bus.enemy_killed.connect(_on_enemy_killed)
    
    # Initialize loot system connections
    loot_system.init_connections(event_bus, audio_3d_manager)
    
    # Initialize audio manager
    audio_3d_manager.init_connections(event_bus)
    
    # Initialize post-processing effects
    post_fx.init_connections(event_bus)
    
    # Initialize minimap radar
    minimap_radar.init_connections(event_bus, target_manager)
    
    # Setup camera impulse listener
    camera_ref.request_impulse.connect(_on_camera_impulse)
    
    print("GameplaySystems wiring complete")

func _on_target_completed(cleared: int, total: int):
    print("Targets completed: ", cleared, "/", total)
    if cleared >= total:
        loot_system.check_loot_spawn()

func _on_enemy_killed(enemy_pos: Vector3):
    # Trigger loot spawn on enemy death
    loot_system.spawn_loot(enemy_pos)
    audio_3d_manager.play_enemy_death(enemy_pos)
    
func _on_camera_impulse(direction: Vector3, strength: float):
    # Handle camera shake from game events
    post_fx.apply_impulse_shake(direction, strength)

func enable_all_systems(enabled: bool):
    	print("Enabling all systems: ", enabled)
    # Enable/disable all systems
    if has_child("LootSystem"):
        get_child("LootSystem").set_process(enabled)
    if has_child("Audio3DManager"):
        get_child("Audio3DManager").set_process(enabled)
    if has_child("PostProcessingFX"):
        get_child("PostProcessingFX").set_process(enabled)
    if has_child("MinimapRadar"):
        get_child("MinimapRadar").set_process(enabled)

func reset_all_systems():
    	print("Resetting all systems")
    # Reset all systems to initial state
    loot_system.reset()
    audio_3d_manager.reset()
    post_fx.reset()
    minimap_radar.reset()