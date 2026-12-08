extends Node3D

## RandomNumberGenerator - генератор случайных чисел

# Простой генератор для процедурной генерации
var seed := 0

func set_seed(new_seed: int):
    seed = new_seed
    randomize(seed)
    print("Seed set to: ", seed)

func random_range(min: float, max: float) -> float:
    return randf() * (max - min) + min