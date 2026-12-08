extends Node3D

## DevWinterSceneSetup - настройка зимней сцены для игры

# Подключает gameplay композит к зимней сцене и инициализирует все системы
func _ready():
    # Find or add GameplaySystems node
    var gameplay_systems = get_node("GameplaySystems")
    if gameplay_systems == null:
        # Add if not present
        var gs = GameplaySystems.new()
        add_child(gs)
        gs.init_connections()
    else:
        gameplay_systems.enable_all_systems(true)
    
    print("Winter scene gameplay systems initialized")

func cleanup():
    # Proper cleanup on scene exit
    get_node("GameplaySystems").disable_all_systems()