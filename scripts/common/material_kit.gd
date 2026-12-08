extends Node3D

## MaterialKit - менеджер материалов

# Центральный менеджер материалов и шейдеров
var material_library := {}
var shader_library := {}

func register_material(name: String, material: RefCounted):
    material_library[name] = material
    print("Material registered: ", name)

func get_material(name: String) -> RefCounted:
    return material_library.get(name, null)

func register_shader(name: String, shader: RefCounted):
    shader_library[name] = shader
    print("Shader registered: ", name)

func get_shader(name: String) -> RefCounted:
    return shader_library.get(name, null)