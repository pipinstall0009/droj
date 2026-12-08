extends CanvasLayer

## BiomeOverlay -overlay биома для отладки

# Визуальный overlay для отображения типов биомов на сцене
var show_biom_types := true
var opacity := 0.5

func _process(delta):
    # Обновление визуализации биомов...
    pass

func update_biom_visuals():
    print("Updating biome overlay visuals")
    # Logic for drawing biome borders...
    print("Biome overlay updated")

func toggle_biom_visibility():
    show_biom_types = !show_biom_types
    print("Biome overlay ", show_biom_types ? "enabled" : "disabled")