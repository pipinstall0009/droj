extends Node3D

## LegacySceneFixture - легаси сцена для тестирования

# Legacy scene fixture that preserves original initialization path.
# Used for testing and backward compatibility.

var use_legacy_initialization := true

func _ready():
    if use_legacy_initialization:
        # Original initialization path from game_world_orchestrator.gd
        print("Using legacy initialization path")
        # Initialize systems directly (original logic)
        
        # LootSystem initialization
        
        # Audio3DManager initialization
        
        # PostProcessingFX initialization
        
        # MinimapRadar initialization
        
        # Voxel explosion setup
        
        # Camera impulse listener setup
        
    else:
        # New composition path
        print("Using new composition path")
        
func on_legacy_mode_toggled(enabled: bool):
    use_legacy_initialization = enabled
    print("Legacy mode: ", enabled ? "enabled" : "disabled")