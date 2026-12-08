extends Node3D

## GameFlow - менеджер состояния игры

# Управление состояниями игры (MainMenu, Playing, GameOver, Pause)
const STATE_MAIN_MENU := 0
const STATE_PLAYING := 1
const STATE_GAME_OVER := 2
const STATE_PAUSE := 3

var current_state := STATE_MAIN_MENU
enum State { MainMenu, Playing, GameOver, Pause }

func change_state(new_state: int):
    current_state = new_state
    print("Game state changed to: ", new_state)
    match new_state:
        STATE_MAIN_MENU:
            print("Returning to main menu")
        STATE_PLAYING:
            print("Starting game")
        STATE_GAME_OVER:
            print("Game over!")
        STATE_PAUSE:
            print("Game paused")

func get_current_state() -> int:
    return current_state