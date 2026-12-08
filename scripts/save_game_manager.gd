extends Node3D

## SaveManager - менеджер сохранений

# Сохранение и загрузка игры
var save_path := "user://save_game.json"

func save_game(data: Dictionary):
    var error = save_parse.save_json(data, save_path)
    if error == OK:
        print("Game saved successfully")
    else:
        print("Error saving game: ", error)

func load_game() -> Dictionary:
    var error = save_parse.load_json(save_path)
    if error == OK:
        print("Game loaded successfully")
        return save_parse.get_root()
    else:
        print("No save file found, starting new game")
        return {}

func erase_save():
    erase_file(save_path)
    print("Save erased")