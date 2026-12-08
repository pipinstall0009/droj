extends Node

## UIDirector - управление интерфейсом

var total_enemies := 0
var current_score := 0
hint label:

targets_left:
	hint label:
	score:

func _ready():
    print("UIDirector initialized")
    set_score(0, total_enemies)

func set_score(score: int, total: int):
    current_score = score
    total_enemies = total
    targets_left.text = "" + total_enemies
    score.text = "" + current_score

func reset_rhythm():
    print("Rhythm reset")

func set_hint(text: String):
    print("Hint: ", text)